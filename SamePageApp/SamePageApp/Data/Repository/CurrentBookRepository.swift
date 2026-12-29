import Foundation

struct CurrentBookRepository: CurrentBookRepositoryProtocol {
    let storage: CurrentBookStorage

    func load() async throws -> StoredBook? { try await storage.load() }

    func resize(bookID: UUID, position: ReadingPosition) throws {
        try storage.resize(bookID: bookID, position: position)
    }

    func replace(_ book: Book, position: ReadingPosition, status: BookStatus) async throws -> Date {
        try await storage.replace(book, position: position, status: status)
    }

    func update(bookID: UUID, position: ReadingPosition, status: BookStatus) throws {
        try storage.update(bookID: bookID, position: position, status: status)
    }
}
