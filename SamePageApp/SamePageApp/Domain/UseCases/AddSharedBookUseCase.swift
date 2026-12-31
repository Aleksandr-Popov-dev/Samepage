import Foundation

struct AddSharedBookUseCase {
    let repository: any LibraryActionRepositoryProtocol

    func execute(
        owner: UUID, book: LibraryItem, status: LibraryBookStatus
    ) async throws -> (LibraryItem, UUID?) {
        guard book.canTakeFromProfile, status != .finished else { throw APIError.invalidResponse }
        let session = repository.sessionID
        guard let user = try await repository.currentUserID() else { throw CancellationError() }
        let item = try await repository.addSharedBook(owner: owner, book: book.id, userID: user, status: status)
        guard session == repository.sessionID else { throw CancellationError() }
        if status == .postponed, let local = try repository.localSource(),
           local.userID == user, local.serverBookID == item.id {
            try repository.closeLocal(local)
            return (item, local.id)
        }
        return (item, nil)
    }
}
