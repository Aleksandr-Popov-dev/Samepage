import Foundation

protocol LibraryRepositoryProtocol {
    func currentUserID() async throws -> UUID?
    func upload(
        _ book: Book, requestID: UUID, userID: UUID, status: BookStatus,
        progress: Double, updatedAt: Date
    ) async throws -> UUID?
    func savePair(bookID: UUID, userID: UUID, serverBookID: UUID) throws
}
