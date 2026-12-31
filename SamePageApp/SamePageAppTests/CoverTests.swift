import Foundation
import Testing
@testable import SamePageApp

@MainActor
struct CoverTests {
    private let links = BookCover(thumbnailUrl: "small", fullUrl: "large")

    private func png() throws -> Data {
        try #require(Data(base64Encoded: """
        iVBORw0KGgoAAAANSUhEUgAAABAAAAAYCAIAAAB8wupbAAAAGklEQVR4nGP8z0AaYCJR/aiGUQ2jGkY1kAgABYwBL9c9L2YAAAAASUVORK5CYII=
        """))
    }

    private func parse(_ data: Data?, legacy: Bool = false) async throws -> Book {
        var fixture = EpubFixture()
        let marker = legacy ? "" : "properties='other cover-image'"
        let meta = legacy ? "<meta name='cover' content='photo'/>" : ""
        fixture.files["OPS/package.opf"] = fixture.files["OPS/package.opf"]?
            .replacingOccurrences(of: "</metadata>", with: meta + "</metadata>")
            .replacingOccurrences(of: "<manifest>", with: """
            <manifest><item id='photo' href='a%20b.png' media-type='image/png' \(marker)/>
            """)
        fixture.images["OPS/a b.png"] = data
        let url = try fixture.write()
        defer { try? FileManager.default.removeItem(at: url) }
        return try await EpubParserService().parse(url)
    }

    @Test func embeddedAndUnavailable() async throws {
        let data = try png()
        let book = try await parse(data)
        #expect(book.embeddedCover == data)
        #expect(try await parse(data, legacy: true).embeddedCover == data)
        for missing in [nil, Data("invalid".utf8), Data(count: 5 * 1024 * 1024 + 1)] {
            let other = try await parse(missing)
            #expect(other.embeddedCover == nil)
            #expect(other.contentHash == book.contentHash)
        }
    }

    @Test func currentRetainsImageUntilReplacement() async throws {
        let storage = BookTestStorage.repository().storage
        let owner = UUID()
        let id = UUID()
        let data = try png()
        let book = try await parse(data)
        let pos = ReadingPosition(currentPage: 0, totalPages: 1)
        _ = try await storage.replace(book, position: pos, status: .reading)
        try storage.savePair(bookID: book.id, userID: owner, serverBookID: id)
        storage.saveCover(data, localID: book.id, serverID: id)
        #expect(try await storage.load()?.book.embeddedCover == data)
        #expect(storage.cover(userID: owner, serverID: id) == data)
        #expect(storage.cover(userID: UUID(), serverID: id) == nil)
        let other = try await parse(nil)
        _ = try await storage.replace(other, position: pos, status: .reading)
        #expect(try await storage.load()?.book.embeddedCover == nil)
        #expect(storage.cover(userID: owner, serverID: id) == nil)
        try storage.close(bookID: other.id)
    }

    @Test func evictionUsesLastReadAndSeparatesUsers() async throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let cache = CoverCache(directory: root, limit: 4)
        let a = UUID()
        let b = UUID()
        try await cache.write(Data([1, 1]), user: a, key: "one")
        try await cache.write(Data([2, 2]), user: b, key: "one")
        try FileManager.default.setAttributes([.modificationDate: Date.distantPast],
            ofItemAtPath: root.appending(path: b.uuidString + "/one").path)
        #expect(await cache.read(user: a, key: "one") == Data([1, 1]))
        try await cache.write(Data([3, 3]), user: a, key: "two")
        #expect(await cache.read(user: b, key: "one") == nil)
        #expect(await cache.read(user: a, key: "one") != nil)
    }

    @Test func failedCoverUploadDoesNotCancelImportAndRetryUsesServerID() async throws {
        let auth = SessionStorageStub.sample()
        let sessions = SessionService(storage: SessionStorageStub(auth), refresh: AuthRepository.refresh)
        let id = UUID()
        let bytes = try png()
        var attempts = 0
        let client = APIClient(baseURL: "https://example.org/api/v1", sessions: sessions) { request in
            if let unmatched = try BookTestStorage.unmatched(request) { return unmatched }
            let url = try #require(request.url)
            let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
            if request.httpMethod == "PUT" {
                attempts += 1
                #expect(url.path == "/api/v1/books/\(id)/cover")
                #expect(request.httpBody?.range(of: bytes) != nil)
                if attempts == 1 { throw APIError.offline }
                return (Data(), response)
            }
            let body = """
            {"book_id":"\(id)","duplicate":\(attempts > 0),"is_published":false,"cover":null,
             "progress":0,"status":"postponed","updated_at":"2026-01-01T00:00:00Z"}
            """
            return (Data(body.utf8), response)
        }
        let repo = LibraryRepository(client: client, sessions: sessions, storage: BookTestStorage.repository().storage)
        let upload = UploadLibraryBookUseCase(repository: repo)
        let book = try await parse(bytes)
        let first = try await upload.execute(book, sessionID: sessions.sessionID)
        #expect(first.bookID == id)
        let second = try await upload.execute(book, sessionID: sessions.sessionID)
        #expect(second.duplicate && attempts == 2)
    }

    @Test func authenticatedLoadOfflineMissAndLogout() async throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let cache = CoverCache(directory: root)
        let auth = SessionStorageStub.sample()
        let sessions = SessionService(storage: SessionStorageStub(auth), coverCache: cache, refresh: AuthRepository.refresh)
        let id = UUID()
        var requests = 0
        let data = try png()
        let client = APIClient(baseURL: "https://example.org/api/v1", sessions: sessions) { request in
            requests += 1
            guard requests == 1 else { throw APIError.unavailable }
            #expect(request.value(forHTTPHeaderField: "Authorization") != nil)
            let url = try #require(request.url)
            #expect(url.query == "size=thumbnail")
            let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
            return (data, response)
        }
        let repository = CoverRepository(client: client, sessions: sessions, storage: BookTestStorage.repository().storage)
        let loader = LoadCoverUseCase(repository: repository)
        let model = CoverViewModel()
        await model.load(id: id, cover: links, thumbnail: true, using: loader)
        #expect(model.image?.width == 16)
        #expect(await loader.execute(id: id, cover: links, thumbnail: true)?.width == 16)
        await model.load(id: id, cover: nil, thumbnail: true, using: loader)
        #expect(model.image == nil && requests == 1)
        await model.load(id: id, cover: links, thumbnail: false, using: loader)
        #expect(model.image == nil && !model.loading && requests == 2)
        _ = try await sessions.signOut()
        #expect(await cache.read(user: auth.user.id, key: "\(id)-thumbnail") == nil)
    }
}
