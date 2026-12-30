import Foundation

struct FriendsRepository: FriendsRepositoryProtocol {
    let client: APIClient
    private let path = "friends/requests"

    func removeFriend(owner: UUID, target: UUID) async throws {
        try await client.send(APIRequest(
            method: .delete, path: "friends/\(target)", expectedStatuses: [204], userID: owner
        ))
    }

    func profile(owner: UUID, target: UUID) async throws -> FriendProfile {
        let request = APIRequest(method: .get, path: "users/\(target)", userID: owner)
        let item = try await client.send(request, as: FriendPageDTO.Item.self)
        guard item.user.id == target, let relationship = item.relationship else { throw APIError.invalidResponse }
        return FriendProfile(
            user: item.user, relationship: relationship,
            currentBook: relationship == .friend ? item.currentBook : nil
        )
    }

    func shelf(
        owner: UUID, target: UUID, status: LibraryBookStatus, offset: Int
    ) async throws -> (items: [LibraryItem], total: Int) {
        try await LibraryRepository.page(
            client: client, userID: owner, path: "users/\(target)/library",
            status: status, offset: offset, limit: 100
        )
    }

    func search(owner: UUID, query: String) async throws -> [FriendProfile] {
        try await profiles(owner: owner, query: query)
    }

    func friends(owner: UUID) async throws -> [FriendProfile] {
        try await profiles(owner: owner, query: nil)
    }

    private func profiles(owner: UUID, query: String?) async throws -> [FriendProfile] {
        var users: [FriendProfile] = []
        var seen = Set<UUID>()
        var offset = 0
        while true {
            var parameters = [
                URLQueryItem(name: "limit", value: "100"),
                URLQueryItem(name: "offset", value: String(offset))
            ]
            if let query { parameters.append(URLQueryItem(name: "q", value: query)) }
            let request = APIRequest(
                method: .get, path: query == nil ? "friends" : "users/search",
                query: parameters, userID: owner
            )
            let page = try await client.send(request, as: FriendPageDTO.self)
            for item in page.items where item.user.id != owner && seen.insert(item.user.id).inserted {
                let relation: FriendProfile.Relationship
                if query == nil { relation = .friend }
                else if let value = item.relationship { relation = value }
                else { throw APIError.invalidResponse }
                if let book = item.currentBook, (0...1).contains(book.progress) == false {
                    throw APIError.invalidResponse
                }
                users.append(FriendProfile(
                    user: item.user, relationship: relation,
                    currentBook: relation == .friend ? item.currentBook : nil
                ))
            }
            offset += page.items.count
            if page.items.isEmpty || offset >= page.total { return users }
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
