import Foundation

struct RemoveFriendUseCase {
    let repository: any FriendsRepositoryProtocol

    func execute(viewer: UUID, target: UUID) async throws {
        do {
            try await repository.removeFriend(owner: viewer, target: target)
        } catch APIError.server(404, "not_friends", _) {
            // На другом устройстве дружбу уже удалили.
        }
    }
}
