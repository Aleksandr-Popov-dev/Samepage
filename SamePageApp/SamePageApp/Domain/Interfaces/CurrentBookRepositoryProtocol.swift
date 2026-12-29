import Foundation

protocol CurrentBookRepositoryProtocol {
    func replace(_ book: Book, position: ReadingPosition, status: BookStatus) async throws
    func update(bookID: UUID, position: ReadingPosition, status: BookStatus) throws
}
