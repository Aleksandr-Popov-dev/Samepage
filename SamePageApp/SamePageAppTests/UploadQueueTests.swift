import Foundation
import SwiftUI
import Testing
@testable import SamePageApp

@MainActor
struct UploadQueueTests {
    private let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private let sessions = SessionService(
        storage: SessionStorageStub(SessionStorageStub.sample()), refresh: AuthRepository.refresh
    )
    private let local = BookTestStorage.repository()

    private func setup(
        _ transport: @escaping (URLRequest) async throws -> (Data, URLResponse)
    ) async throws -> FolderUploadViewModel {
        let client = APIClient(baseURL: "https://example.com", sessions: sessions) { request in
            if let result = try BookTestStorage.unmatched(request) { return result }
            return try await transport(request)
        }
        let repo = FolderRepository(
            service: FolderService(bookmark: root.appending(path: "saved")),
            books: BookRepository(parser: EpubParserService())
        )
        let library = LibraryRepository(client: client, sessions: sessions, storage: local.storage)
        let model = FolderUploadViewModel(
            select: SelectFolderUseCase(repository: repo), find: FindBooksUseCase(repository: repo),
            queue: UploadFolderUseCase(repository: repo, upload: UploadLibraryBookUseCase(repository: library))
        )
        try FileManager.default.createDirectory(at: root.appending(path: "sub"), withIntermediateDirectories: true)
        let file = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: file) }
        for name in ["1.epub", "2.epub", "sub/4.epub", "sub/5.epub"] {
            try FileManager.default.copyItem(at: file, to: root.appending(path: name))
        }
        try Data().write(to: root.appending(path: "3.epub"))
        await model.selected(.success([root]))
        return model
    }

    private func response(_ request: URLRequest, _ status: Int) throws -> (Data, URLResponse) {
        let url = try #require(request.url)
        let http = try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil))
        let json = status == 413 ? #"{"error":{"code":"book_too_large","message":"Книга слишком большая"}}"# : """
        {"book_id":"\(UUID())","duplicate":\(status == 200),"status":"postponed",
        "progress":0,"updated_at":"2026-01-01T10:00:00Z"}
        """
        return (Data(json.utf8), http)
    }

    @Test
    func recoveryPreviews() {
        let cases: [UploadPause?] = [nil, .stopped, .interrupted, .skipped, .file(uploading: true), .file(uploading: false)]
        for pause in cases {
            let view = FolderUploadView.preview(pause: pause).frame(width: 390, height: 844)
            #expect(ImageRenderer(content: view).cgImage != nil)
        }
    }

    @Test
    func pipelineAndRepeat() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var sent = 0
        let gate = AsyncStream<Void>.makeStream()
        let model = try await setup { request in
            sent += 1
            if sent == 1 { for await _ in gate.stream { break } }
            let data = try #require(request.httpBody)
            let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            #expect(json["status"] as? String == "postponed")
            #expect(json["progress"] as? Double == 0)
            if sent == 4 { throw URLError(.notConnectedToInternet) }
            return try response(request, sent == 1 ? 201 : sent == 3 ? 413 : 200)
        }
        let run = Task { await model.start() }
        for _ in 0..<200 {
            if sent == 1 && model.states.contains(.unpacking) { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(model.states == [.uploading, .unpacking, .waiting, .waiting, .waiting])
        await model.start()
        await model.open()
        model.choose(true)
        #expect(sent == 1 && model.choosing == false)
        gate.continuation.finish()
        await run.value
        #expect(model.pause == .file(uploading: false) && sent == 2)
        #expect(model.failureText.contains("3.epub"))
        await model.open()
        await model.resume(skip: true)
        #expect(model.pause == .file(uploading: true) && model.failureText.contains("20 МБ"))
        await model.resume(skip: true)
        #expect(model.pause == .file(uploading: true) && sent == 4)
        await model.resume(skip: true)
        #expect(model.pause == .skipped && model.skippedNames.count == 3)
        #expect(model.successID == nil)
        #expect(model.summary == UploadSummary(found: 5, added: 1, duplicates: 1, failed: 3))
        try FileManager.default.removeItem(at: root.appending(path: "3.epub"))
        try FileManager.default.copyItem(at: root.appending(path: "1.epub"), to: root.appending(path: "3.epub"))
        await model.resume()
        #expect(model.summary == UploadSummary(found: 3, duplicates: 3))
        #expect(model.pause == nil && sent == 7)
        let success = try #require(model.successID)
        let timer = Task { await model.shouldClose(after: success) }
        await Task.yield()
        model.closed()
        await model.open()
        #expect(await timer.value == false)
        #expect(model.successID == nil)
        #expect(try local.storage.localSource() == nil)
        let summary = try #require(model.summary)
        do {
            let view = UploadQueueView(summary: summary, files: model.files, states: model.states)
            #expect(ImageRenderer(content: view.frame(width: 350, height: 650)).cgImage != nil)
        }
    }

    @Test
    func missingFilePausesQueue() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try await setup { request in try response(request, 201) }
        let repo = FolderRepository(
            service: FolderService(bookmark: root.appending(path: "saved")),
            books: BookRepository(parser: EpubParserService())
        )
        let folder = try #require(model.folder)
        let files = try await FindBooksUseCase(repository: repo).execute(in: folder)
        try FileManager.default.removeItem(at: files[0])
        let client = APIClient(baseURL: "https://example.com", sessions: sessions) { request in
            if let result = try BookTestStorage.unmatched(request) { return result }
            return try response(request, 201)
        }
        let library = LibraryRepository(client: client, sessions: sessions, storage: local.storage)
        let queue = UploadFolderUseCase(repository: repo, upload: UploadLibraryBookUseCase(repository: library))
        var states = Array(repeating: UploadFileState.waiting, count: files.count)
        try await queue.execute(files: files, folder: folder, session: sessions.sessionID) { states[$0] = $1 }
        #expect(states.first == .failed("Файл недоступен. Проверьте подключение к iCloud."))
        #expect(states.last == .waiting)
    }

    @Test
    func allDuplicates() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try await setup { request in try response(request, 200) }
        try FileManager.default.removeItem(at: root.appending(path: "3.epub"))
        await model.open()
        await model.start()
        let id = try #require(model.successID)
        let start = ContinuousClock.now
        #expect(await model.shouldClose(after: id))
        #expect(start.duration(to: .now) >= .milliseconds(1400))
        model.closed()
        await model.start()
        #expect(model.successID == nil && model.summary?.duplicates == 4)
        await model.open()
        #expect(model.successID == nil)
        for reduced in [true, false] {
            let view = UploadSuccessView(reduced: reduced)
            #expect(ImageRenderer(content: view.frame(width: 390, height: 844)).cgImage != nil)
        }
    }

    @Test
    func cancelsInFlight() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var calls = 0
        let model = try await setup { request in
            calls += 1
            if calls == 2 { try await Task.sleep(for: .seconds(5)) }
            return try response(request, 201)
        }
        let run = Task { await model.start() }
        for _ in 0..<200 {
            if calls == 2 { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        model.cancel()
        await run.value
        #expect(calls == 2 && model.running == false)
        #expect(model.summary?.added == 1)
        #expect(model.summary?.remaining == 4 && model.pause == .stopped)
        await model.resume()
        #expect(calls == 3 && model.summary?.added == 2)
        #expect(model.pause == .file(uploading: false))
    }

    @Test
    func expiredSessionStopsUploads() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var calls = 0
        let model = try await setup { request in
            calls += 1
            let url = try #require(request.url)
            let http = try #require(HTTPURLResponse(url: url, statusCode: 401, httpVersion: nil, headerFields: nil))
            return (Data(#"{"error":{"code":"invalid_refresh_token","message":"Сессия истекла"}}"#.utf8), http)
        }
        await model.start()
        #expect(calls == 2 && sessions.activeUserID == nil)
        #expect(model.running == false && model.summary?.added == 0)
    }
}
