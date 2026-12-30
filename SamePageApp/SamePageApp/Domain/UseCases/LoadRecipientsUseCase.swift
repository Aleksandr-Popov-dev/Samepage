import Foundation

struct LoadRecipientsUseCase {
    let repository: any FriendsRepositoryProtocol

    func execute(owner: UUID) async throws -> [PublicUser] {
        try await repository.friends(owner: owner).map(\.user)
    }
}
