import Foundation

protocol LibraryActionRepositoryProtocol: LibraryRepositoryProtocol, BookDownloadRepositoryProtocol {
    func deleteBook(_ id: UUID, userID: UUID) async throws
    func changeStatus(_ id: UUID, userID: UUID, status: LibraryBookStatus) async throws -> LibraryItem
    func finishLocal(_ source: BookSource, at date: Date) throws
    func closeLocal(_ source: BookSource) throws
}
