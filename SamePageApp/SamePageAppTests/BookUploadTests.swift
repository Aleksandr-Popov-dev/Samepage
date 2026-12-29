import Foundation
import SwiftData
import Testing
@testable import SamePageApp

@MainActor
struct BookUploadTests {
    private let size = CGSize(width: 402, height: 780)
    private let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private let account = SessionStorageStub.sample()

    private func model(
        sessions: SessionService,
        transport: @escaping (URLRequest) async throws -> (Data, URLResponse)
    ) throws -> BookViewModel {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let storage = CurrentBookStorage(
            directory: root.appending(path: "CurrentBook"),
            configuration: ModelConfiguration(url: root.appending(path: "metadata.store"))
        )
        let local = CurrentBookRepository(storage: storage)
        let client = APIClient(baseURL: "https://example.com/api/v1", sessions: sessions, transport: transport)
        let library = LibraryRepository(client: client, sessions: sessions, storage: storage)
        return BookViewModel(
            importBook: ImportBookUseCase(repository: BookRepository(parser: EpubParserService())),
            paginateBook: PaginateBookUseCase(service: PaginationService()),
            restoreBook: RestoreCurrentBookUseCase(repository: local),
            saveBook: SaveCurrentBookUseCase(repository: local),
            savePosition: SaveReadingPositionUseCase(repository: local),
            uploadBook: UploadCurrentBookUseCase(repository: library)
        )
    }

    private func record() throws -> CurrentBookRecord {
        let config = ModelConfiguration(url: root.appending(path: "metadata.store"))
        let container = try ModelContainer(for: CurrentBookRecord.self, configurations: config)
        return try #require(ModelContext(container).fetch(FetchDescriptor<CurrentBookRecord>()).first)
    }

    private func response(_ request: URLRequest, status: Int, id: UUID) throws -> (Data, URLResponse) {
        let url = try #require(request.url)
        let http = try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil))
        let json = status == 409
            ? #"{"error":{"code":"book_id_conflict","message":"Конфликт"}}"#
            : #"{"book_id":"\#(id)","duplicate":\#(status == 200)}"#
        return (Data(json.utf8), http)
    }

    @Test
    func retryUsesNewRequestIDAndKeepsLocalProgress() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let sessions = SessionService(storage: SessionStorageStub(account), refresh: AuthRepository.refresh)
        let serverID = UUID()
        var bodies: [[String: Any]] = []
        let gate = AsyncStream<Void>.makeStream()
        defer { gate.continuation.finish() }
        let model = try model(sessions: sessions) { request in
            #expect(request.url?.path == "/api/v1/me/library")
            #expect(request.httpMethod == "POST")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer " + account.accessToken)
            let data = try #require(request.httpBody)
            let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            bodies.append(body)
            if bodies.count == 1 { return try response(request, status: 409, id: serverID) }
            for await _ in gate.stream { break }
            return try response(request, status: 201, id: serverID)
        }
        let file = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: file) }
        await model.paginate(for: size)
        await model.handleSelection(.success(file))
        let book = try #require(model.book)
        let importedAt = try record().updatedAt
        #expect(model.status == .reading)
        model.tapPage(at: 401)
        let turnedAt = try record().updatedAt
        #expect(model.status == .finished)
        gate.continuation.finish()
        await model.uploadTask?.value
        try #require(bodies.count == 2)
        #expect(bodies[0]["id"] as? String == book.id.uuidString)
        #expect(bodies[1]["id"] as? String != book.id.uuidString)
        #expect(bodies[0]["updated_at"] as? String == bodies[1]["updated_at"] as? String)
        for body in bodies {
            #expect(body["updated_at"] as? String == importedAt.ISO8601Format(.init(includingFractionalSeconds: true)))
            #expect(body["format_version"] as? Int == 1)
            #expect(body["status"] as? String == "reading")
            #expect(body["progress"] as? Double == 0.5)
            #expect((body["chapters"] as? [[String: Any]])?.count == 2)
        }
        let saved = try record()
        #expect(saved.id == book.id && saved.serverBookID == serverID && saved.libraryUserID == account.user.id)
        #expect(saved.updatedAt == turnedAt && saved.currentPage == 1 && saved.statusRaw == "finished")
        #expect(saved.isUntouchedImport == false)
        await model.paginate(for: CGSize(width: 780, height: 402))
        #expect(bodies.count == 2)
    }

    @Test(arguments: ["guest", "offline", "conflict", "duplicate", "changedAccount"])
    func keepsReadingWithoutPair(_ scenario: String) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = SessionStorageStub(scenario == "guest" ? nil : account)
        let sessions = SessionService(storage: storage, refresh: AuthRepository.refresh)
        var calls = 0
        let model = try model(sessions: sessions) { request in
            calls += 1
            if scenario == "offline" { throw URLError(.notConnectedToInternet) }
            if scenario == "changedAccount" { try await sessions.signIn(SessionStorageStub.sample()) }
            let status = scenario == "conflict" ? 409 : (scenario == "duplicate" ? 200 : 201)
            return try response(request, status: status, id: UUID())
        }
        let file = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: file) }
        await model.paginate(for: size)
        await model.openFile(file)
        await model.uploadTask?.value
        #expect(calls == (scenario == "guest" ? 0 : (scenario == "conflict" ? 2 : 1)))
        let saved = try record()
        #expect(saved.libraryUserID == nil && saved.serverBookID == nil && saved.isUntouchedImport)
        #expect(model.errorMessage == nil)
        model.tapPage(at: 401)
        #expect(model.pagination?.position.currentPage == 1)
    }

    @Test
    func replacedBookIgnoresLateResponse() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let sessions = SessionService(storage: SessionStorageStub(account), refresh: AuthRepository.refresh)
        let started = AsyncStream<Void>.makeStream()
        let gate = AsyncStream<Void>.makeStream()
        defer { gate.continuation.finish() }
        let newID = UUID()
        var calls = 0
        let model = try model(sessions: sessions) { request in
            calls += 1
            if calls == 1 {
                started.continuation.finish()
                for await _ in gate.stream { break }
                return try response(request, status: 201, id: UUID())
            }
            return try response(request, status: 201, id: newID)
        }
        let first = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: first) }
        var other = EpubFixture()
        other.files["OPS/package.opf"] = other.files["OPS/package.opf"]?.replacingOccurrences(of: "Книга", with: "Роман")
        let second = try other.write()
        defer { try? FileManager.default.removeItem(at: second) }
        await model.paginate(for: size)
        await model.openFile(first)
        let oldTask = try #require(model.uploadTask)
        for await _ in started.stream { break }
        await model.openFile(second)
        await model.uploadTask?.value
        gate.continuation.finish()
        await oldTask.value
        let saved = try record()
        #expect(oldTask.isCancelled && calls == 2)
        #expect(saved.id == model.book?.id && saved.serverBookID == newID)
        #expect(saved.isUntouchedImport)
    }
}
