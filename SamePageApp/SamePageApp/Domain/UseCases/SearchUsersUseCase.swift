import Foundation

struct SearchUsersUseCase {
    let repository: any FriendsRepositoryProtocol

    static func hasQuery(_ text: String) -> Bool {
        let term = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return term.isEmpty == false && term != "@"
    }

    func execute(owner: UUID, query: String) async throws -> [FriendProfile] {
        guard Self.hasQuery(query) else { return [] }
        return try await repository.search(owner: owner, query: query)
    }
}
