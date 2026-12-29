import Foundation
import SwiftData
import Testing
@testable import SamePageApp

@MainActor
struct CurrentBookStorageTests {
    @Test
    func importAndTurnsPersistInSeparateStores() async throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let directory = root.appending(path: "CurrentBook")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let configuration = ModelConfiguration(url: root.appending(path: "metadata.store"))
        let model = AppDependencies(
            sessionStorage: SessionStorageStub(), bookDirectory: directory, bookConfiguration: configuration
        ).makeBookViewModel()
        let url = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: url) }
        await model.paginate(for: CGSize(width: 402, height: 780))
        await model.handleSelection(.success(url))
        let book = try #require(model.book)
        let file = directory.appending(path: "content.json")
        let bytes = try Data(contentsOf: file)
        let content = try JSONDecoder().decode(BookContentFile.self, from: bytes)
        #expect(content.formatVersion == 1)
        #expect(content.bookID == book.id)
        #expect(content.chapters == book.chapters)
        let reader = try ModelContainer(for: CurrentBookRecord.self, configurations: configuration)
        func record() throws -> CurrentBookRecord {
            let context = ModelContext(reader)
            let rows = try context.fetch(FetchDescriptor<CurrentBookRecord>())
            try #require(rows.count == 1)
            return try #require(rows.first)
        }
        let initial = try record()
        #expect(initial.id == book.id)
        #expect(initial.title == book.title && initial.author == book.author && initial.language == book.language)
        #expect(initial.statusRaw == "reading" && initial.currentPage == 0 && initial.totalPages == 2)
        #expect(initial.isUntouchedImport)
        #expect(initial.libraryUserID == nil && initial.serverBookID == nil)
        let importedAt = initial.updatedAt
        model.tapPage(at: 0)
        model.tapPage(at: 200)
        #expect(try record().updatedAt == importedAt)
        let marker = Date(timeIntervalSince1970: 12345)
        try FileManager.default.setAttributes([.modificationDate: marker], ofItemAtPath: file.path)
        model.tapPage(at: 400)
        let finished = try record()
        #expect(finished.statusRaw == "finished" && finished.currentPage == 1 && finished.totalPages == 2)
        #expect(finished.updatedAt > importedAt && finished.isUntouchedImport == false)
        model.tapPage(at: 0)
        #expect(try record().currentPage == 0)
        #expect(try record().statusRaw == "finished")
        #expect(try file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate == marker)
        #expect(try Data(contentsOf: file) == bytes)

        var fixture = EpubFixture()
        fixture.files["OPS/package.opf"] = fixture.files["OPS/package.opf"]?.replacingOccurrences(of: "Книга", with: "Новая книга")
        fixture.files["OPS/b.xhtml"] = "<html><body/></html>"
        let replacement = try fixture.write()
        defer { try? FileManager.default.removeItem(at: replacement) }
        let saved = root.appending(path: "saved")
        try FileManager.default.moveItem(at: directory, to: saved)
        try Data().write(to: directory)
        await model.openFile(replacement)
        #expect(model.errorMessage != nil)
        #expect(model.book == book)
        #expect(model.pagination?.position.currentPage == 0)
        #expect(try record().id == book.id)
        try FileManager.default.removeItem(at: directory)
        try FileManager.default.moveItem(at: saved, to: directory)
        await model.handleSelection(.success(replacement))
        let last = try record()
        #expect(last.id != book.id && last.id == model.book?.id)
        #expect(last.isUntouchedImport && last.statusRaw == "finished" && last.totalPages == 1)
        #expect(try JSONDecoder().decode(BookContentFile.self, from: Data(contentsOf: file)).bookID == last.id)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["content.json"])
    }

    @Test
    func fileWriteFailureLeavesMetadataEmpty() async throws {
        let file = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: file) }
        let config = ModelConfiguration(url: URL.temporaryDirectory.appending(path: UUID().uuidString + ".store"))
        let repository = CurrentBookRepository(storage: CurrentBookStorage(directory: file, configuration: config))
        let book = try await EpubParserService().parse(file)
        await #expect(throws: (any Error).self) {
            _ = try await repository.replace(book, position: ReadingPosition(currentPage: 0, totalPages: 4), status: .reading)
        }
        let container = try ModelContainer(for: CurrentBookRecord.self, configurations: config)
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<CurrentBookRecord>()) == 0)
    }
}
