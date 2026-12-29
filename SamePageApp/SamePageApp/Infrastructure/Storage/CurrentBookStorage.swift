import Foundation
import SwiftData

@MainActor
final class CurrentBookStorage {
    private let directory: URL
    private let configuration: ModelConfiguration
    private var context: ModelContext?

    init(directory: URL, configuration: ModelConfiguration) {
        self.directory = directory
        self.configuration = configuration
    }

    func replace(_ book: Book, position: ReadingPosition, status: BookStatus) async throws {
        let file = BookContentFile(formatVersion: book.formatVersion, bookID: book.id, chapters: book.chapters)
        let staged = try await file.stage(in: directory)
        let files = FileManager.default
        defer { try? files.removeItem(at: staged) }
        try Task.checkCancellation()
        let context = try modelContext()
        let records = try context.fetch(FetchDescriptor<CurrentBookRecord>())
        let content = directory.appending(path: "content.json")
        let backup = directory.appending(path: UUID().uuidString)
        let replacing = files.fileExists(atPath: content.path)
        if replacing {
            try files.linkItem(at: content, to: backup)
            do {
                _ = try files.replaceItemAt(content, withItemAt: staged)
            } catch {
                try? files.removeItem(at: backup)
                throw error
            }
        } else {
            try files.moveItem(at: staged, to: content)
        }
        for record in records { context.delete(record) }
        context.insert(CurrentBookRecord(book: book, position: position, status: status))
        do {
            try context.save()
        } catch {
            context.rollback()
            if replacing {
                _ = try files.replaceItemAt(content, withItemAt: backup)
            } else {
                try files.removeItem(at: content)
            }
            throw error
        }
        if replacing { try? files.removeItem(at: backup) }
    }

    func update(bookID: UUID, position: ReadingPosition, status: BookStatus) throws {
        let context = try modelContext()
        let query = FetchDescriptor<CurrentBookRecord>(predicate: #Predicate { $0.id == bookID })
        guard let record = try context.fetch(query).first else { throw CocoaError(.fileNoSuchFile) }
        record.currentPage = position.currentPage
        record.totalPages = position.totalPages
        record.statusRaw = status.rawValue
        record.updatedAt = .now
        record.isUntouchedImport = false
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    private func modelContext() throws -> ModelContext {
        if let context { return context }
        let container = try ModelContainer(for: CurrentBookRecord.self, configurations: configuration)
        let newContext = ModelContext(container)
        newContext.autosaveEnabled = false
        context = newContext
        return newContext
    }
}
