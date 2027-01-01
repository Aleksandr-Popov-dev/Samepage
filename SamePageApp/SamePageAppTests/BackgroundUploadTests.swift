import Foundation
import Testing
@testable import SamePageApp

@MainActor
struct BackgroundUploadTests {
    @Test
    func permittedIdentifier() throws {
        let bundle = Bundle.main
        let identifier = try #require(bundle.bundleIdentifier)
        let allowed = bundle.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String]
        #expect(allowed == [identifier + ".uploads.*"])
        #expect(bundle.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String] == ["processing"])
    }

    @Test
    func systemCancellationAndRelaunch() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        let root = URL.temporaryDirectory.appending(path: suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let book = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: book) }
        try Data().write(to: root.appending(path: "1.epub"))
        try FileManager.default.copyItem(at: book, to: root.appending(path: "2.epub"))
        try FileManager.default.copyItem(at: book, to: root.appending(path: "3.epub"))
        let session = SessionStorageStub.sample()
        let sessions = SessionService(storage: SessionStorageStub(session), refresh: AuthRepository.refresh)
        let service = BackgroundUploadStub(defaults: defaults)
        let folder = FolderRepository(
            service: FolderService(bookmark: root.appending(path: "saved")),
            books: BookRepository(parser: EpubParserService())
        )
        var calls = 0
        let client = APIClient(baseURL: "https://example.com", sessions: sessions) { request in
            if let result = try BookTestStorage.unmatched(request) { return result }
            calls += 1
            if calls == 2 {
                service.stop?()
                try Task.checkCancellation()
            }
            let url = try #require(request.url)
            let http = try #require(HTTPURLResponse(url: url, statusCode: 201, httpVersion: nil, headerFields: nil))
            let json = """
            {"book_id":"\(UUID())","duplicate":false,"status":"postponed","progress":0,"updated_at":"2026-01-01T10:00:00Z"}
            """
            return (Data(json.utf8), http)
        }
        let library = LibraryRepository(
            client: client, sessions: sessions, storage: BookTestStorage.repository().storage
        )
        func model(_ stub: BackgroundUploadStub) -> FolderUploadViewModel {
            FolderUploadViewModel(
                select: SelectFolderUseCase(repository: folder), find: FindBooksUseCase(repository: folder),
                queue: UploadFolderUseCase(repository: folder, upload: UploadLibraryBookUseCase(repository: library)),
                background: ContinueUploadUseCase(service: stub)
            )
        }
        let first = model(service)
        first.resetSession(userID: session.user.id)
        await first.selected(.success([root]))
        await first.start()
        #expect(service.completed == false)
        #expect(first.pause == .file(uploading: false))
        await first.resume(skip: true)
        #expect(first.pause == .interrupted)
        #expect(service.progress.last == 2)
        #expect(first.summary == UploadSummary(found: 3, added: 1, failed: 1))
        let next = BackgroundUploadStub(defaults: defaults)
        let restored = model(next)
        restored.resetSession(userID: UUID())
        #expect(restored.summary == nil)
        restored.resetSession(userID: session.user.id)
        await restored.open()
        #expect(restored.summary == first.summary && restored.summary?.remaining == 1)
        #expect(restored.files.first?.lastPathComponent == "1.epub")
        #expect(restored.states == [.skipped, .added, .waiting])
        await restored.resume()
        #expect(restored.pause == .skipped && calls == 3)
        await restored.resume()
        #expect(restored.pause == .file(uploading: false))
        try FileManager.default.removeItem(at: root.appending(path: "1.epub"))
        try FileManager.default.copyItem(at: book, to: root.appending(path: "1.epub"))
        await restored.resume()
        #expect(next.completed == true && restored.summary?.remaining == 0)
        #expect(calls == 4 && next.load(userID: session.user.id) == nil)
    }
}
