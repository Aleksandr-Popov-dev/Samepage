import Foundation

protocol CatalogRepositoryProtocol {
    func add(user: UUID, id: UUID, read: Bool) async throws -> LibraryItem
    func feeds(user: UUID) async throws -> CatalogFeeds
    func search(user: UUID, query: String, offset: Int, limit: Int) async throws -> (items: [CatalogItem], total: Int)
}
