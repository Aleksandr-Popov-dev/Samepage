import Foundation

struct SendRecommendationUseCase {
    let repository: any RecommendationRepositoryProtocol

    func execute(owner: UUID, receiver: UUID, id: UUID, file: Book?) async throws {
        do {
            try await repository.send(owner: owner, receiver: receiver, id: id, file: file)
        } catch APIError.server(409, "book_id_conflict", _) where file != nil {
            try Task.checkCancellation()
            try await repository.send(owner: owner, receiver: receiver, id: UUID(), file: file)
        }
    }
}
