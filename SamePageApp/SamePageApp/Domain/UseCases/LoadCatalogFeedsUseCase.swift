import Foundation

struct LoadCatalogFeedsUseCase {
    let repository: any CatalogRepositoryProtocol

    func execute(user: UUID) async throws -> CatalogFeeds {
        try await repository.feeds(user: user)
    }
}
