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
        events: [Bool] = [],
        service: any PaginationServiceProtocol = PaginationService(),
        transport: @escaping (URLRequest) async throws -> (Data, URLResponse)
    ) throws -> BookViewModel {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let storage = CurrentBookStorage(
            directory: root.appending(path: "CurrentBook"),
            configuration: ModelConfiguration(url: root.appending(path: "metadata.store"))
        )
        let local = CurrentBookRepository(storage: storage)
        let client = APIClient(baseURL: "https://example.com/api/v1", sessions: sessions) { request in
            if let result = try BookTestStorage.unmatched(request) { return result }
            return try await transport(request)
        }
        let library = LibraryRepository(client: client, sessions: sessions, storage: storage)
        return BookViewModel(
            importBook: ImportBookUseCase(repository: BookRepository(parser: EpubParserService())),
            paginateBook: PaginateBookUseCase(service: service),
            restoreBook: RestoreCurrentBookUseCase(repository: local),
            saveBook: SaveCurrentBookUseCase(repository: local),
            savePosition: SaveReadingPositionUseCase(repository: local),
            uploadBook: UploadCurrentBookUseCase(repository: library),
            connectivity: ObserveConnectivityUseCase(service: NetworkMonitorStub(events: events))
        )
    }

    private func record() throws -> CurrentBookRecord {
        let config = ModelConfiguration(url: root.appending(path: "metadata.store"))
        let container = try ModelContainer(for: CurrentBookRecord.self, configurations: config)
        return try #require(ModelContext(container).fetch(FetchDescriptor<CurrentBookRecord>()).first)
    }

    private func response(
        _ request: URLRequest, status: Int, id: UUID, serverStatus: String = "reading"
    ) throws -> (Data, URLResponse) {
        let url = try #require(request.url)
        let http = try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil))
        let json = status == 409
            ? #"{"error":{"code":"book_id_conflict","message":"Конфликт"}}"#
            : """
            {"book_id":"\(id)","duplicate":\(status == 200),"status":"\(serverStatus)",
             "progress":\(serverStatus == "finished" ? 1.0 : 0.63),"updated_at":"2026-01-01T10:00:00Z"}
            """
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

    @Test(arguments: ["guest", "offline", "conflict", "newSession", "changedAccount"])
    func keepsReadingWithoutPair(_ scenario: String) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = SessionStorageStub(scenario == "guest" ? nil : account)
        let sessions = SessionService(storage: storage, refresh: AuthRepository.refresh)
        var calls = 0
        let model = try model(sessions: sessions) { request in
            calls += 1
            if scenario == "offline" { throw URLError(.notConnectedToInternet) }
            if scenario == "changedAccount" { try await sessions.signIn(SessionStorageStub.sample()) }
            if scenario == "newSession" { try await sessions.signIn(account) }
            let status = scenario == "conflict" ? 409 : (scenario == "newSession" ? 200 : 201)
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
                return try response(request, status: 200, id: UUID(), serverStatus: "finished")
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

    @Test
    func delayedPositionWaitsForUploadAndUsesLatestPage() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let sessions = SessionService(storage: SessionStorageStub(account), refresh: AuthRepository.refresh)
        let serverID = UUID()
        let gate = AsyncStream<Void>.makeStream()
        defer { gate.continuation.finish() }
        var requests: [URLRequest] = []
        let reader = try model(sessions: sessions, events: [true, true]) { request in
            requests.append(request)
            if request.httpMethod == "POST" {
                for await _ in gate.stream { break }
            }
            return try response(request, status: request.httpMethod == "PUT" ? 200 : 201, id: serverID)
        }
        let file = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: file) }
        await reader.paginate(for: size)
        await reader.openFile(file)
        await reader.observeConnectivity()
        #expect(reader.delayTask == nil)
        reader.tapPage(at: 401)
        try await Task.sleep(for: .milliseconds(150))
        reader.tapPage(at: 0)
        let start = ContinuousClock.now
        await reader.delayTask?.value
        #expect(start.duration(to: .now) >= .milliseconds(1950))
        #expect(requests.map(\.httpMethod) == ["POST"])
        gate.continuation.finish()
        await reader.uploadTask?.value
        await reader.uploadTask?.value
        try #require(requests.count == 2)
        let put = requests[1]
        #expect(put.httpMethod == "PUT" && put.url?.path == "/api/v1/me/library/\(serverID)/progress")
        let data = try #require(put.httpBody)
        let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(body.count == 3 && body["status"] as? String == "finished")
        #expect(body["progress"] as? Double == 1)
        let date = try record().updatedAt.ISO8601Format(.init(includingFractionalSeconds: true))
        #expect(body["updated_at"] as? String == date)
    }

    @Test
    func loginRestartReconnectAndMissingEntry() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let sessions = SessionService(storage: SessionStorageStub(), refresh: AuthRepository.refresh)
        var calls: [String] = []
        let serverID = UUID()
        func send(_ request: URLRequest) throws -> (Data, URLResponse) {
            calls.append(try #require(request.httpMethod))
            if request.httpMethod == "POST" { return try response(request, status: 201, id: serverID) }
            if calls.count == 2 { throw URLError(.notConnectedToInternet) }
            let (_, http) = try response(request, status: 404, id: serverID)
            return (Data(#"{"error":{"code":"book_not_found","message":"Нет книги"}}"#.utf8), http)
        }
        let guest = try model(sessions: sessions, transport: send)
        let file = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: file) }
        await guest.paginate(for: size)
        await guest.openFile(file)
        await guest.uploadTask?.value
        #expect(calls.isEmpty)
        try await sessions.signIn(account)
        await guest.didSignIn()
        await guest.uploadTask?.value
        let reader = try model(sessions: sessions, events: [false, false, true, true], transport: send)
        await reader.paginate(for: size)
        await reader.uploadTask?.value
        await reader.paginate(for: CGSize(width: 780, height: 402))
        try await Task.sleep(for: .milliseconds(2100))
        #expect(calls == ["POST", "PUT"])
        await reader.observeConnectivity()
        #expect(calls.count == 2)
        await reader.delayTask?.value
        await reader.uploadTask?.value
        #expect(calls == ["POST", "PUT", "PUT"])
        #expect(reader.errorMessage == nil && reader.book != nil)
        #expect(try record().serverBookID == serverID)
        await reader.didSignIn()
        await reader.uploadTask?.value
        #expect(calls.last == "PUT")
        let other = SessionStorageStub.sample()
        try await sessions.signIn(other)
        await reader.didSignIn()
        await reader.uploadTask?.value
        #expect(calls.last == "POST")
        #expect(try record().libraryUserID == other.user.id)
    }

    @Test(arguments: ["reading", "finished", "postponed"], [true, false])
    func duplicateMatrix(serverStatus: String, turned: Bool) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let sessions = SessionService(storage: SessionStorageStub(account), refresh: AuthRepository.refresh)
        let serverID = UUID()
        let started = AsyncStream<Void>.makeStream()
        let gate = AsyncStream<Void>.makeStream()
        defer { gate.continuation.finish() }
        var requests: [URLRequest] = []
        let reader = try model(sessions: sessions, service: PaginationServiceStub()) { request in
            requests.append(request)
            if request.httpMethod == "POST" {
                started.continuation.finish()
                for await _ in gate.stream { break }
            }
            return try response(request, status: 200, id: serverID, serverStatus: serverStatus)
        }
        let file = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: file) }
        await reader.paginate(for: CGSize(width: 375, height: 720))
        await reader.openFile(file)
        let task = try #require(reader.uploadTask)
        for await _ in started.stream { break }
        if turned {
            reader.tapPage(at: 374)
            reader.tapPage(at: 374)
        }
        gate.continuation.finish()
        await task.value
        let saved = try record()
        let finished = serverStatus == "finished" && turned == false
        let expectedPage = turned ? 2 : (finished ? 9 : 5)
        #expect(saved.id == reader.book?.id && saved.id != serverID)
        #expect(saved.libraryUserID == account.user.id && saved.serverBookID == serverID)
        #expect(saved.isUntouchedImport == false)
        #expect(saved.currentPage == expectedPage && saved.totalPages == 10)
        #expect(saved.statusRaw == (finished ? "finished" : "reading"))
        #expect(reader.status?.rawValue == saved.statusRaw)
        #expect(reader.pagination?.position.currentPage == saved.currentPage)
        #expect(reader.delayTask == nil && reader.uploadTask == nil)
        if turned || serverStatus == "postponed" {
            try #require(requests.count == 2)
            let put = requests[1]
            #expect(put.httpMethod == "PUT" && put.url?.path == "/api/v1/me/library/\(serverID)/progress")
            let data = try #require(put.httpBody)
            let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            #expect(body["status"] as? String == "reading")
            #expect(body["progress"] as? Double == (turned ? 0.3 : 0.63))
        } else {
            #expect(requests.count == 1)
        }
        let guest = SessionService(storage: SessionStorageStub(), refresh: AuthRepository.refresh)
        let restart = try model(sessions: guest, service: PaginationServiceStub()) { _ in
            Issue.record("Гость не отправляет прогресс")
            throw APIError.offline
        }
        await restart.paginate(for: CGSize(width: 375, height: 720))
        await restart.uploadTask?.value
        #expect(restart.pagination?.position.currentPage == expectedPage)
        #expect(restart.status == reader.status)
    }

    @Test
    func duplicateAfterRotationUsesCurrentPageCount() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let sessions = SessionService(storage: SessionStorageStub(account), refresh: AuthRepository.refresh)
        let gate = AsyncStream<Void>.makeStream()
        defer { gate.continuation.finish() }
        let reader = try model(sessions: sessions, service: PaginationServiceStub()) { request in
            for await _ in gate.stream { break }
            return try response(request, status: 200, id: UUID())
        }
        let file = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: file) }
        await reader.paginate(for: CGSize(width: 375, height: 720))
        await reader.openFile(file)
        await reader.paginate(for: CGSize(width: 720, height: 375))
        gate.continuation.finish()
        await reader.uploadTask?.value
        #expect(reader.pagination?.position == ReadingPosition(progress: 0.63, totalPages: 4))
        let saved = try record()
        #expect(saved.totalPages == 4 && saved.currentPage == 2)
    }
}
