import Foundation

protocol FriendsRepositoryProtocol {
    func removeFriend(owner: UUID, target: UUID) async throws
    func profile(owner: UUID, target: UUID) async throws -> FriendProfile
    func shelf(
        owner: UUID, target: UUID, status: LibraryBookStatus, offset: Int
    ) async throws -> (items: [LibraryItem], total: Int)
    func friends(owner: UUID) async throws -> [FriendProfile]
    func search(owner: UUID, query: String) async throws -> [FriendProfile]
    func pending(owner: UUID, incoming: Bool) async throws -> [FriendInvitation]
    func send(owner: UUID, username: String) async throws -> FriendInvitation
    func respond(owner: UUID, id: UUID, accept: Bool) async throws -> FriendInvitation
}
