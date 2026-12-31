import Foundation
import SwiftData
import Testing
@testable import SamePageApp

@MainActor
struct BookDownloadTests {
    private let size = CGSize(width: 375, height: 720)
    private let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private let account = SessionStorageStub.sample()
    private let serverID = UUID()

    private func model(
        _ sessions: SessionService,
        transport: @escaping (URLRequest) async throws -> (Data, URLResponse)
    ) throws -> (BookViewModel, CurrentBookStorage) {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let storage = CurrentBookStorage(
            directory: root, configuration: ModelConfiguration(url: root.appending(path: "metadata.store"))
        )
        let local = CurrentBookRepository(storage: storage)
        let client = APIClient(baseURL: "https://example.com/api/v1", sessions: sessions, transport: transport)
        let library = LibraryRepository(client: client, sessions: sessions, storage: storage)
        let model = BookViewModel(
            importBook: ImportBookUseCase(repository: BookRepository(parser: EpubParserService())),
            paginateBook: PaginateBookUseCase(service: PaginationServiceStub()),
            restoreBook: RestoreCurrentBookUseCase(repository: local, library: library),
            saveBook: SaveCurrentBookUseCase(repository: local),
            savePosition: SaveReadingPositionUseCase(repository: local),
            uploadBook: UploadCurrentBookUseCase(repository: library)
        )
        return (model, storage)
    }

    private func reply(_ request: URLRequest, _ json: String, status: Int = 200) throws -> (Data, URLResponse) {
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer " + account.accessToken)
        let url = try #require(request.url)
        let response = try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil))
        return (Data(json.utf8), response)
    }

    private var item: String {
        """
        {"book_id":"\(serverID)","title":"Книга","author":"","language":"ru",
         "status":"reading","progress":0.55,"updated_at":"2026-02-01T10:20:30.123456Z"}
        """
    }

    private func content(version: Int = 1, id: UUID? = nil) -> String {
        """
        {"book_id":"\(id ?? serverID)","format_version":\(version),
         "chapters":[{"id":1,"title":"Глава","text":"Текст"}]}
        """
    }

    @Test
    func guestThenLoginAndOfflineRestart() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let sessions = SessionService(storage: SessionStorageStub(), refresh: AuthRepository.refresh)
        var paths: [String] = []
        let (reader, storage) = try model(sessions) { request in
            paths.append(try #require(request.url?.path))
            return try reply(request, paths.count == 1 ? item : content())
        }
        await reader.paginate(for: size)
        #expect(paths.isEmpty)
        try await sessions.signIn(account)
        await reader.didSignIn()
        #expect(paths == ["/api/v1/me/library/current", "/api/v1/books/\(serverID)/content"])
        #expect(reader.pagination?.position.currentPage == 5)
        #expect(reader.uploadTask == nil)
        let loaded = try storage.localSource()
        let source = try #require(loaded)
        #expect(source.id == serverID && source.serverBookID == serverID)
        #expect(source.userID == account.user.id && source.isUntouchedImport == false)
        let guest = SessionService(storage: SessionStorageStub(), refresh: AuthRepository.refresh)
        let (offline, _) = try model(guest) { _ in
            Issue.record("Локальная книга не требует запроса")
            throw APIError.offline
        }
        await offline.paginate(for: size)
        await offline.uploadTask?.value
        #expect(offline.book?.id == serverID)
        #expect(offline.pagination?.position.currentPage == 5)
    }

    @Test(arguments: [BookStatus.reading, .finished], [false, true])
    func repairOnlyForOwner(status: BookStatus, differentText: Bool) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let sessions = SessionService(storage: SessionStorageStub(SessionStorageStub.sample()), refresh: AuthRepository.refresh)
        var paths: [String] = []
        let (reader, storage) = try model(sessions) { request in
            paths.append(try #require(request.url?.path))
            return try reply(request, content())
        }
        let local = Book(id: UUID(), title: "Книга", author: "", language: "ru", formatVersion: 1,
                         chapters: [Chapter(id: 1, title: "Глава", text: differentText ? "Иной" : "Текст")])
        let position = ReadingPosition(currentPage: 3, totalPages: 10)
        let date = try await storage.replace(local, position: position, status: status)
        try storage.savePair(bookID: local.id, userID: account.user.id, serverBookID: serverID)
        try FileManager.default.removeItem(at: root.appending(path: "content.json"))
        await reader.paginate(for: size)
        #expect(paths.isEmpty && reader.book == nil)
        try await sessions.signIn(account)
        await reader.didSignIn()
        #expect(paths == ["/api/v1/books/\(serverID)/content"])
        if differentText {
            #expect(reader.book == nil)
            #expect(try await storage.load() == nil)
            return
        }
        #expect(reader.status == status)
        #expect(reader.pagination?.position.currentPage == (status == .finished ? 9 : 3))
        let restored = try await storage.load()
        #expect(restored?.book.id == local.id)
        #expect(try storage.localSource()?.updatedAt == date)
    }

    @Test(arguments: ["empty", "version", "id", "offline", "missing"])
    func failuresKeepPicker(reason: String) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let sessions = SessionService(storage: SessionStorageStub(account), refresh: AuthRepository.refresh)
        let (reader, storage) = try model(sessions) { request in
            if reason == "empty" {
                return try reply(request, #"{"error":{"code":"no_current_book","message":"Нет книги"}}"#, status: 404)
            }
            if reason == "offline" { throw URLError(.notConnectedToInternet) }
            if request.url?.lastPathComponent == "current" { return try reply(request, item) }
            if reason == "missing" {
                return try reply(request, #"{"error":{"code":"book_not_found","message":"Нет книги"}}"#, status: 404)
            }
            return try reply(request, reason == "version" ? content(version: 2) : content(id: UUID()))
        }
        await reader.paginate(for: size)
        #expect(reader.state.allowsSelection)
        #expect(reader.downloadFailed == (reason != "empty"))
        #expect(try storage.localSource() == nil)
    }

    @Test(arguments: [true, false])
    func lateContentIsDiscarded(changeAccount: Bool) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let sessions = SessionService(storage: SessionStorageStub(account), refresh: AuthRepository.refresh)
        let started = AsyncStream<Void>.makeStream()
        let gate = AsyncStream<Void>.makeStream()
        let (reader, storage) = try model(sessions) { request in
            if request.url?.lastPathComponent == "current" { return try reply(request, item) }
            if request.httpMethod == "POST" { throw APIError.offline }
            started.continuation.finish()
            for await _ in gate.stream { break }
            return try reply(request, content())
        }
        let launch = Task {
            defer { started.continuation.finish() }
            await reader.paginate(for: size)
        }
        for await _ in started.stream { break }
        #expect(reader.isDownloading && reader.state.allowsSelection == false)
        if changeAccount {
            try await sessions.signIn(SessionStorageStub.sample())
        } else {
            let file = try EpubFixture().write()
            defer { try? FileManager.default.removeItem(at: file) }
            await reader.openFile(file)
        }
        gate.continuation.finish()
        await launch.value
        await reader.uploadTask?.value
        #expect(reader.book?.id != serverID)
        #expect((reader.book == nil) == changeAccount)
        #expect(try storage.localSource()?.id == reader.book?.id)
        #expect(reader.downloadFailed == false)
    }
}
