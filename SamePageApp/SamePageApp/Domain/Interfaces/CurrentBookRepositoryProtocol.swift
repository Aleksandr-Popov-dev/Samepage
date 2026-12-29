import Foundation

protocol CurrentBookRepositoryProtocol {
    func load() async throws -> StoredBook?

    func resize(bookID: UUID, position: ReadingPosition) throws

    func replace(_ book: Book, position: ReadingPosition, status: BookStatus) async throws -> Date
    func update(bookID: UUID, position: ReadingPosition, status: BookStatus) throws
}
