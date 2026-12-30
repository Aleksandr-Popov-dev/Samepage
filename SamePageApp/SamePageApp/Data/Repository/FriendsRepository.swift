import Foundation

struct FriendsRepository: FriendsRepositoryProtocol {
    let client: APIClient
    private let path = "friends/requests"

    func users(owner: UUID) async throws -> [PublicUser] {
        #if DEBUG
        let request = APIRequest(method: .get, path: "local/users", userID: owner, localDirectory: true)
        return try await client.send(request, as: [PublicUser].self)
        #else
        return []
        #endif
    }

    func friends(owner: UUID) async throws -> [PublicUser] {
        var users: [PublicUser] = []
        while true {
            let request = APIRequest(method: .get, path: "friends", query: [
                URLQueryItem(name: "limit", value: "100"),
                URLQueryItem(name: "offset", value: String(users.count))
            ], userID: owner)
            let page = try await client.send(request, as: FriendPageDTO.self)
            users += page.items.map(\.user)
            if page.items.isEmpty || users.count >= page.total { return users }
        }
    }

    func pending(owner: UUID, incoming: Bool) async throws -> [FriendInvitation] {
        var items: [FriendInvitation] = []
        while true {
            let request = APIRequest(method: .get, path: path, query: [
                URLQueryItem(name: "direction", value: incoming ? "incoming" : "outgoing"),
                URLQueryItem(name: "limit", value: "100"),
                URLQueryItem(name: "offset", value: String(items.count))
            ], userID: owner)
            let page = try await client.send(request, as: InvitationPageDTO.self)
            items += page.items
            if page.items.isEmpty || items.count >= page.total { break }
        }
        var seen = Set<UUID>()
        return items.filter { seen.insert($0.id).inserted }
    }

    func send(owner: UUID, username: String) async throws -> FriendInvitation {
        let request = APIRequest(
            method: .post, path: path, body: ["username": username],
            expectedStatuses: [200, 201], userID: owner
        )
        return try await client.send(request, as: FriendInvitation.self)
    }

    func respond(owner: UUID, id: UUID, accept: Bool) async throws -> FriendInvitation {
        let action = accept ? "accept" : "reject"
        let request = APIRequest(method: .post, path: "\(path)/\(id)/\(action)", userID: owner)
        return try await client.send(request, as: FriendInvitation.self)
    }
}
