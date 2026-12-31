import Foundation

protocol CatalogRepositoryProtocol {
    func feeds(user: UUID) async throws -> CatalogFeeds
    func search(user: UUID, query: String, offset: Int, limit: Int) async throws -> (items: [CatalogItem], total: Int)
}
