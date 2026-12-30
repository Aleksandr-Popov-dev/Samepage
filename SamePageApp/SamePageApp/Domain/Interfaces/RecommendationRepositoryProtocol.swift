import Foundation

protocol RecommendationRepositoryProtocol {
    func send(owner: UUID, receiver: UUID, id: UUID, file: Book?) async throws
}
