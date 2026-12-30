import Foundation

protocol FriendsRepositoryProtocol {
    func friends(owner: UUID) async throws -> [PublicUser]
    func users(owner: UUID) async throws -> [PublicUser]
    func pending(owner: UUID, incoming: Bool) async throws -> [FriendInvitation]
    func send(owner: UUID, username: String) async throws -> FriendInvitation
    func respond(owner: UUID, id: UUID, accept: Bool) async throws -> FriendInvitation
}
