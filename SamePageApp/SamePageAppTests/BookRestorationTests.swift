import Foundation
import SwiftData
import Testing
@testable import SamePageApp

@MainActor
struct BookRestorationTests {
    private let portrait = CGSize(width: 375, height: 720)
    private let landscape = CGSize(width: 720, height: 375)

    private func model(directory: URL, config: ModelConfiguration) -> BookViewModel {
        let repository = CurrentBookRepository(storage: CurrentBookStorage(directory: directory, configuration: config))
        return BookViewModel(
            importBook: ImportBookUseCase(repository: BookRepository(parser: EpubParserService())),
            paginateBook: PaginateBookUseCase(service: PaginationServiceStub()),
            restoreBook: RestoreCurrentBookUseCase(repository: repository),
            saveBook: SaveCurrentBookUseCase(repository: repository),
            savePosition: SaveReadingPositionUseCase(repository: repository),
            uploadBook: BookTestStorage.guestUpload(repository)
        )
    }

    @Test
    func restartDuplicateRotationAndFinished() async throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let directory = root.appending(path: "CurrentBook")
        let config = ModelConfiguration(url: root.appending(path: "metadata.store"))
        let source = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: source) }
        let first = model(directory: directory, config: config)
        await first.paginate(for: portrait)
        await first.handleSelection(.success(source))
        let book = try #require(first.book)
        for _ in 0..<4 { first.tapPage(at: 374) }
        let container = try ModelContainer(for: CurrentBookRecord.self, configurations: config)
        func record() throws -> CurrentBookRecord {
            try #require(ModelContext(container).fetch(FetchDescriptor<CurrentBookRecord>()).first)
        }
        let updatedAt = try record().updatedAt
        let restored = model(directory: directory, config: config)
        await restored.paginate(for: portrait)
        #expect(restored.book == book)
        #expect(restored.status == .reading)
        #expect(restored.pagination?.position == ReadingPosition(currentPage: 4, totalPages: 10))
        var duplicate = EpubFixture()
        duplicate.files["OPS/package.opf"] = duplicate.files["OPS/package.opf"]?
            .replacingOccurrences(of: "Книга", with: "   КНИГА")
            .replacingOccurrences(of: "А. Автор", with: "а. автор")
        let url = try duplicate.write()
        defer { try? FileManager.default.removeItem(at: url) }
        await restored.openFile(url)
        #expect(restored.book == book)
        #expect(restored.pagination?.position.currentPage == 4)
        await restored.paginate(for: landscape)
        #expect(restored.pagination?.position == ReadingPosition(currentPage: 1, totalPages: 4))
        #expect(try record().currentPage == 1 && record().totalPages == 4)
        #expect(try record().updatedAt == updatedAt)
        #expect(try record().statusRaw == "reading")
        restored.tapPage(at: 719)
        restored.tapPage(at: 719)
        restored.tapPage(at: 0)
        #expect(restored.status == .finished && restored.pagination?.position.currentPage == 2)
        let reopened = model(directory: directory, config: config)
        await reopened.paginate(for: portrait)
        #expect(reopened.status == .finished && reopened.pagination?.position.currentPage == 9)
        duplicate.files["OPS/b.xhtml"] = "<html><body>Другой текст</body></html>"
        let translation = try duplicate.write()
        defer { try? FileManager.default.removeItem(at: translation) }
        await reopened.openFile(translation)
        #expect(reopened.book?.id != book.id)
        #expect(reopened.book?.chapters.last?.text == "Другой текст")
        #expect(reopened.pagination?.position.currentPage == 0)
        #expect(try record().contentHash == reopened.book?.contentHash)
    }

    @Test
    func damagedContentShowsPickerAndPreservesMetadata() async throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let directory = root.appending(path: "CurrentBook")
        let config = ModelConfiguration(url: root.appending(path: "metadata.store"))
        let source = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: source) }
        let first = model(directory: directory, config: config)
        await first.paginate(for: portrait)
        await first.openFile(source)
        let book = try #require(first.book)
        let file = directory.appending(path: "content.json")
        let variants = [
            BookContentFile(formatVersion: 2, bookID: book.id, chapters: book.chapters),
            BookContentFile(formatVersion: 1, bookID: UUID(), chapters: book.chapters),
            BookContentFile(formatVersion: 1, bookID: book.id, chapters: []),
            BookContentFile(formatVersion: 1, bookID: book.id, chapters: [.init(id: 1, title: "Глава", text: " ")]),
            BookContentFile(formatVersion: 1, bookID: book.id, chapters: book.chapters + book.chapters)
        ]
        let encoded = try variants.map { try JSONEncoder().encode($0) }
        for data in [nil, Data("{".utf8)] + encoded.map(Optional.some) {
            if let data { try data.write(to: file) } else { try FileManager.default.removeItem(at: file) }
            let launched = model(directory: directory, config: config)
            await launched.paginate(for: portrait)
            guard case .empty = launched.state else {
                Issue.record("Повреждённая или отсутствующая книга должна открывать выбор EPUB")
                return
            }
        }
        let container = try ModelContainer(for: CurrentBookRecord.self, configurations: config)
        #expect(try ModelContext(container).fetch(FetchDescriptor<CurrentBookRecord>()).first?.id == book.id)
    }
}
