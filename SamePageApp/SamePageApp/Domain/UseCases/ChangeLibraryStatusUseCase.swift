import Foundation

struct ChangeLibraryStatusUseCase {
    let repository: any LibraryActionRepositoryProtocol

    func execute(_ item: LibraryItem, status: LibraryBookStatus) async throws -> (LibraryItem, UUID?) {
        guard status != .reading else { throw APIError.invalidResponse }
        let session = repository.sessionID
        guard let user = try await repository.currentUserID() else { throw CancellationError() }
        let updated = try await repository.changeStatus(item.id, userID: user, status: status)
        guard session == repository.sessionID else { throw CancellationError() }
        guard let local = try repository.localSource(), local.userID == user, local.serverBookID == item.id else {
            return (updated, nil)
        }
        if status == .finished {
            try repository.finishLocal(local, at: updated.updatedAt)
        } else {
            try repository.closeLocal(local)
        }
        return (updated, local.id)
    }
}
