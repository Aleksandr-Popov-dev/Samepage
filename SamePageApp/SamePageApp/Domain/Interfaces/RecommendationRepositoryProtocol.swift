import Foundation

protocol RecommendationRepositoryProtocol {
    func send(owner: UUID, receiver: UUID, id: UUID, file: Book?) async throws
    func incoming(owner: UUID) async throws -> [IncomingRecommendation]
    func answer(owner: UUID, id: UUID, action: RecommendationAction) async throws -> LibraryItem?
}
