import Foundation

struct RespondToRecommendationUseCase {
    let repository: any RecommendationRepositoryProtocol

    func execute(owner: UUID, id: UUID, action: RecommendationAction) async throws -> LibraryItem? {
        try await repository.answer(owner: owner, id: id, action: action)
    }
}
