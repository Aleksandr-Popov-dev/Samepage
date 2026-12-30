import Foundation

struct LoadInvitationsUseCase {
    let repository: any FriendsRepositoryProtocol

    func execute(owner: UUID) async throws -> (
        incoming: [FriendInvitation], outgoing: [FriendInvitation], friends: [FriendProfile]
    ) {
        let incoming = try await repository.pending(owner: owner, incoming: true)
        let outgoing = try await repository.pending(owner: owner, incoming: false)
        let friends = try await repository.friends(owner: owner)
        let accepted = Set(friends.map(\.id))
        return (
            incoming.filter { accepted.contains($0.sender.id) == false },
            outgoing.filter { accepted.contains($0.receiver.id) == false },
            friends
        )
    }
}
