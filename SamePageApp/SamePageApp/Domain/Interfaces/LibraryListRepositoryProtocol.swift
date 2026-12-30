import Foundation

protocol LibraryListRepositoryProtocol {
    var sessionID: UUID { get }
    func page(status: LibraryBookStatus, offset: Int, limit: Int) async throws -> (items: [LibraryItem], total: Int)
}
