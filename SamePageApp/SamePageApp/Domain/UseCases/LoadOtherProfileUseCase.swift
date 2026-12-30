import Foundation

struct LoadOtherProfileUseCase {
    let repository: any FriendsRepositoryProtocol

    func execute(viewer: UUID, target: UUID) async throws -> (FriendProfile, [LibraryBookStatus: [LibraryItem]]) {
        let profile = try await repository.profile(owner: viewer, target: target)
        let sections = try await LoadLibraryUseCase.sections { status, offset in
            try await repository.shelf(owner: viewer, target: target, status: status, offset: offset)
        }
        return (profile, sections)
    }
}
