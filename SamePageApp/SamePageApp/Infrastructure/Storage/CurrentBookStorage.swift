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

    func load() async throws -> StoredBook? {
        let context = try modelContext()
        guard let record = try context.fetch(FetchDescriptor<CurrentBookRecord>()).first,
              let status = BookStatus(rawValue: record.statusRaw),
              record.currentPage >= 0, record.currentPage < record.totalPages else { return nil }
        let id = record.id
        guard let file = try await BookContentFile.read(from: directory, bookID: id),
              record.modelContext != nil else { return nil }
        var book = await Book.assemble(
            id: id, title: record.title, author: record.author, language: record.language,
            chapters: file.chapters, description: record.annotation, translator: record.translator, publicationYear: record.publicationYear
        )
        guard record.modelContext != nil else { return nil }
        book.embeddedCover = try? Data(contentsOf: directory.appending(path: "embedded-\(id)"))
        if let hash = record.contentHash {
            guard hash == book.contentHash else { return nil }
        } else {
            record.contentHash = book.contentHash
            try save(context)
        }
        let position = ReadingPosition(currentPage: record.currentPage, totalPages: record.totalPages)
        return StoredBook(book: book, position: position, status: status)
    }

    func localSource() throws -> BookSource? {
        guard let record = try modelContext().fetch(FetchDescriptor<CurrentBookRecord>()).first else {
            return nil
        }
        guard let status = BookStatus(rawValue: record.statusRaw),
              (0..<max(0, record.totalPages)).contains(record.currentPage) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let position = ReadingPosition(currentPage: record.currentPage, totalPages: record.totalPages)
        return BookSource(
            id: record.id, title: record.title, author: record.author, language: record.language,
            userID: record.libraryUserID, serverBookID: record.serverBookID, status: status,
            progress: status == .finished ? 1 : position.progress, updatedAt: record.updatedAt,
            isUntouchedImport: record.isUntouchedImport, description: record.annotation, translator: record.translator,
            publicationYear: record.publicationYear, contentHash: record.contentHash
        )
    }

    func replace(
        _ book: Book, position: ReadingPosition, status: BookStatus,
        source: BookSource? = nil, validate: () throws -> Void = {}
    ) async throws -> Date {
        let file = BookContentFile(formatVersion: book.formatVersion, bookID: book.id, chapters: book.chapters)
        let staged = try await file.stage(in: directory)
        let files = FileManager.default
        defer { try? files.removeItem(at: staged) }
        try Task.checkCancellation()
        let context = try modelContext()
        try validate()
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
        let oldIDs = records.map(\.id)
        for record in records { context.delete(record) }
        let imported = CurrentBookRecord(book: book, position: position, status: status)
        if let source {
            imported.libraryUserID = source.userID
            imported.serverBookID = source.serverBookID
            imported.updatedAt = source.updatedAt
            imported.isUntouchedImport = source.isUntouchedImport
        }
        context.insert(imported)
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
        for id in oldIDs where id != book.id { removeCovers(id) }
        if let data = book.embeddedCover {
            try? data.write(to: directory.appending(path: "embedded-\(book.id)"), options: .atomic)
        }
        return imported.updatedAt
    }

    func savePair(
        bookID: UUID, userID: UUID, serverBookID: UUID, applied: ReadingProgress? = nil
    ) throws {
        let context = try modelContext()
        let book = try record(bookID: bookID, in: context)
        book.libraryUserID = userID
        book.serverBookID = serverBookID
        if let applied {
            let position = ReadingPosition(progress: applied.progress, totalPages: book.totalPages)
            book.currentPage = position.currentPage
            book.statusRaw = applied.status.rawValue
            book.updatedAt = applied.updatedAt
            book.isUntouchedImport = false
        }
        try save(context)
    }

    func update(bookID: UUID, position: ReadingPosition, status: BookStatus) throws {
        try updatePosition(bookID: bookID, position: position, turnedPageStatus: status)
    }

    func resize(bookID: UUID, position: ReadingPosition) throws {
        try updatePosition(bookID: bookID, position: position, turnedPageStatus: nil)
    }

    private func updatePosition(bookID: UUID, position: ReadingPosition, turnedPageStatus: BookStatus?) throws {
        let context = try modelContext()
        let record = try record(bookID: bookID, in: context)
        record.currentPage = position.currentPage
        record.totalPages = position.totalPages
        if let turnedPageStatus {
            record.statusRaw = turnedPageStatus.rawValue
            record.updatedAt = .now
            record.isUntouchedImport = false
        }
        try save(context)
    }

    private func record(bookID: UUID, in context: ModelContext) throws -> CurrentBookRecord {
        let query = FetchDescriptor<CurrentBookRecord>(predicate: #Predicate { $0.id == bookID })
        guard let record = try context.fetch(query).first else { throw CocoaError(.fileNoSuchFile) }
        return record
    }

    private func save(_ context: ModelContext) throws {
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

extension CurrentBookStorage {
    func close(bookID: UUID) throws {
        let context = try modelContext()
        let current = try record(bookID: bookID, in: context)
        let content = directory.appending(path: "content.json")
        let backup = directory.appending(path: UUID().uuidString)
        let files = FileManager.default
        let exists = files.fileExists(atPath: content.path)
        if exists { try files.moveItem(at: content, to: backup) }
        context.delete(current)
        do {
            try save(context)
        } catch {
            if exists { try files.moveItem(at: backup, to: content) }
            throw error
        }
        if exists { try? files.removeItem(at: backup) }
        removeCovers(bookID)
    }
}

extension CurrentBookStorage {
    private func removeCovers(_ id: UUID) {
        for prefix in ["embedded", "cover"] {
            try? FileManager.default.removeItem(at: directory.appending(path: "\(prefix)-\(id)"))
        }
    }

    func saveCover(_ data: Data?, localID: UUID, serverID: UUID) {
        guard let data, (try? localSource()?.id) == localID else { return }
        let payload = Data(serverID.uuidString.utf8) + data
        try? payload.write(to: directory.appending(path: "cover-\(localID)"), options: .atomic)
    }

    func cover(userID: UUID, serverID: UUID) -> Data? {
        guard let source = try? localSource(), source.userID == userID,
              source.serverBookID == serverID else { return nil }
        let prefix = Data(serverID.uuidString.utf8)
        guard let bytes = try? Data(contentsOf: directory.appending(path: "cover-\(source.id)")),
              bytes.starts(with: prefix) else { return nil }
        return Data(bytes.dropFirst(prefix.count))
    }
}
