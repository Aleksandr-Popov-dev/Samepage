import Foundation
import Testing
@testable import SamePageApp

@MainActor
struct FolderUploadTests {
    private let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private var bookmark: URL { root.appending(path: "saved") }

    private func model() -> FolderUploadViewModel {
        let repo = FolderRepository(
            service: FolderService(bookmark: bookmark), books: BookRepository(parser: EpubParserService())
        )
        let upload = UploadLibraryBookUseCase(repository: BookTestStorage.guestUpload(BookTestStorage.repository()).repository)
        return FolderUploadViewModel(
            select: SelectFolderUseCase(repository: repo), find: FindBooksUseCase(repository: repo),
            queue: UploadFolderUseCase(repository: repo, upload: upload)
        )
    }

    @Test
    func providerLocation() {
        #expect(FolderService.location(cloud: true, volume: "Data") == "iCloud Drive")
        #expect(FolderService.location(cloud: false, volume: nil) == "На iPhone")
    }

    @Test
    func restoreChangeAndScan() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.appending(path: "First", directoryHint: .isDirectory)
        let empty = root.appending(path: "Empty", directoryHint: .isDirectory)
        for dir in [folder.appending(path: "a"), folder.appending(path: ".hidden"), empty] {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        for file in ["b.epub", "a/z.EPUB", "a/a.epub", ".hidden/x.epub", ".book.epub", "x.pdf"] {
            try Data().write(to: folder.appending(path: file))
        }
        let first = model()
        await first.open()
        #expect(first.choosing)
        await first.selected(.success([folder]))
        #expect(first.files.isEmpty && first.folder != nil)
        let restored = model()
        await restored.open()
        #expect(restored.folder?.url.lastPathComponent == "First" && restored.files.isEmpty)
        restored.choose(true)
        await restored.selected(.failure(CocoaError(.userCancelled)))
        #expect(restored.folder?.url.lastPathComponent == "First")
        await restored.start()
        #expect(restored.files.map(\.lastPathComponent) == ["a.epub", "z.EPUB", "b.epub"])
        await restored.selected(.success([empty]))
        #expect(restored.summary?.found == 3)
        await restored.start()
        #expect(restored.message == "В папке нет книг EPUB")
        try FileManager.default.removeItem(at: empty)
        await restored.open()
        #expect(restored.choosing && restored.folder == nil)
        try Data([1]).write(to: bookmark)
        await restored.open()
        #expect(restored.choosing)
    }
}
