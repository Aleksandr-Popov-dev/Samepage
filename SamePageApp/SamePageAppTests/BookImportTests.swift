import Foundation
import Testing
@testable import SamePageApp

@MainActor
final class BookImportTests: BookRepositoryProtocol {
    private var calls = 0
    private var onImport: (() async -> Void)?

    func importBook(from url: URL) async throws -> Book {
        calls += 1
        await onImport?()
        throw CancellationError()
    }

    @Test
    func validatesExtensionBeforeReading() async {
        let useCase = ImportBookUseCase(repository: self)
        let url = URL.temporaryDirectory.appending(path: "file.pdf")
        await #expect(throws: BookImportError.unsupportedFormat) { try await useCase.execute(from: url) }
        #expect(calls == 0)
    }

    @Test
    func repositoryReadsLocalFileAndReportsAccessFailure() async throws {
        let repository = BookRepository(parser: EpubParserService())
        let file = try EpubFixture().write(extension: "EPUB")
        defer { try? FileManager.default.removeItem(at: file) }
        let bytes = try Data(contentsOf: file)
        let book = try await ImportBookUseCase(repository: repository).execute(from: file)
        #expect(book.chapters.count == 2)
        #expect(try Data(contentsOf: file) == bytes)
        await #expect(throws: BookImportError.accessDenied) {
            try await repository.importBook(from: file.appendingPathExtension("missing"))
        }
        let remote = try #require(URL(string: "https://example.com/file.epub"))
        await #expect(throws: BookImportError.accessDenied) { try await repository.importBook(from: remote) }
    }

    @Test
    func cancellationAndRepeatedTapDoNotPublishAnError() async {
        let storage = BookTestStorage.repository()
        let model = BookViewModel(
            importBook: ImportBookUseCase(repository: self),
            paginateBook: PaginateBookUseCase(service: PaginationService()),
            restoreBook: RestoreCurrentBookUseCase(repository: storage),
            saveBook: SaveCurrentBookUseCase(repository: storage),
            savePosition: SaveReadingPositionUseCase(repository: storage),
            uploadBook: BookTestStorage.guestUpload(storage)
        )
        let file = URL.temporaryDirectory.appending(path: "file.epub")
        onImport = { [weak model] in
            #expect(model?.isImporting == true)
            await model?.openFile(file.appendingPathExtension("pdf"))
        }
        await model.openFile(file)
        #expect(calls == 1)
        #expect(model.isImporting == false)
        #expect(model.book == nil)
        #expect(model.errorMessage == nil)
    }

    @Test
    func viewModelKeepsPreviousBookUntilSuccessfulRetry() async throws {
        let model = BookTestStorage.dependencies().makeBookViewModel()
        let url = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: url) }
        await model.openFile(url)
        let original = try #require(model.book)
        await model.openFile(url.appendingPathExtension("txt"))
        #expect(model.book == original)
        #expect(model.errorMessage == "Не удалось распознать формат книги.")
        #expect(model.isImporting == false)
        let broken = try EpubFixture().write(Data([80, 75, 3, 4]))
        defer { try? FileManager.default.removeItem(at: broken) }
        await model.openFile(broken)
        let message = try #require(model.errorMessage)
        #expect(message.contains(broken.lastPathComponent))
        await model.handleSelection(.failure(CocoaError(.userCancelled)))
        #expect(model.errorMessage == message && model.book == original)
        let cancelled = Task { await model.openFile(url) }
        cancelled.cancel()
        await cancelled.value
        #expect(model.book == original)
        await model.openFile(url)
        #expect(model.book?.id != original.id)
        #expect(model.errorMessage == nil)
    }
}
