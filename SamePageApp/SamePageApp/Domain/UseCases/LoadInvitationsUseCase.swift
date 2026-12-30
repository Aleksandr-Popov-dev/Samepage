import Foundation

struct LoadInvitationsUseCase {
    let repository: any FriendsRepositoryProtocol

    func execute(owner: UUID) async throws -> (incoming: [FriendInvitation], outgoing: [FriendInvitation]) {
        let incoming = try await repository.pending(owner: owner, incoming: true)
        let outgoing = try await repository.pending(owner: owner, incoming: false)
        return (incoming, outgoing)
    }

    func users(owner: UUID) async throws -> [PublicUser] {
        try await repository.users(owner: owner).filter { $0.id != owner }
    }
}
