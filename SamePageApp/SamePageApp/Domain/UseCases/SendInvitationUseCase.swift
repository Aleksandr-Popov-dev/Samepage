import Foundation

struct SendInvitationUseCase {
    let repository: any FriendsRepositoryProtocol

    func execute(owner: UUID, user: PublicUser) async throws -> FriendInvitation {
        try await repository.send(owner: owner, username: user.username)
    }
}
