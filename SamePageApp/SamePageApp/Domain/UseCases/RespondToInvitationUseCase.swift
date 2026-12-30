import Foundation

struct RespondToInvitationUseCase {
    let repository: any FriendsRepositoryProtocol

    func execute(owner: UUID, id: UUID, accept: Bool) async throws -> FriendInvitation {
        try await repository.respond(owner: owner, id: id, accept: accept)
    }
}
