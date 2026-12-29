import Foundation

protocol BookDownloadRepositoryProtocol {
    func currentUserID() async throws -> UUID?
    func localSource() throws -> BookSource?
    func currentSource(userID: UUID) async throws -> BookSource?
    func chapters(bookID: UUID, userID: UUID) async throws -> [Chapter]
    func saveDownload(_ stored: StoredBook, source: BookSource) async throws
}
