import Foundation

struct LoadRecommendationsUseCase {
    let repository: any RecommendationRepositoryProtocol

    func execute(owner: UUID) async throws -> [IncomingRecommendation] {
        try await repository.incoming(owner: owner)
    }
}
