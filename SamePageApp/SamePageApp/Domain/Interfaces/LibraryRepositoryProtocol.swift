import Foundation

protocol LibraryRepositoryProtocol {
    var sessionID: UUID { get }
    func currentUserID() async throws -> UUID?
    func localSource() throws -> BookSource?
    func updateProgress(
        bookID: UUID, userID: UUID, status: BookStatus, progress: Double, updatedAt: Date
    ) async throws
    func upload(
        _ book: Book, requestID: UUID, userID: UUID, status: LibraryBookStatus,
        progress: Double, updatedAt: Date
    ) async throws -> BookUploadResult
    func savePair(
        bookID: UUID, userID: UUID, serverBookID: UUID, applied: ReadingProgress?
    ) throws
}
