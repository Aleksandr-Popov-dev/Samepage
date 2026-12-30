import Foundation

struct DeleteLibraryBookUseCase {
    let repository: any LibraryActionRepositoryProtocol

    func execute(_ item: LibraryItem) async throws -> UUID? {
        let session = repository.sessionID
        guard let user = try await repository.currentUserID() else { throw CancellationError() }
        try await repository.deleteBook(item.id, userID: user)
        guard session == repository.sessionID else { throw CancellationError() }
        guard let local = try repository.localSource(),
              local.userID == user, local.serverBookID == item.id else { return nil }
        try repository.closeLocal(local)
        return local.id
    }
}
