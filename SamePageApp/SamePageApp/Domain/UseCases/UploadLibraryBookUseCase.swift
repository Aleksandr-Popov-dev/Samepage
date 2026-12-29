import Foundation

struct UploadLibraryBookUseCase {
    let repository: any LibraryRepositoryProtocol

    var sessionID: UUID { repository.sessionID }

    func execute(_ book: Book, sessionID: UUID) async throws -> BookUploadResult {
        guard let userID = try await repository.currentUserID() else { throw CancellationError() }
        let date = Date()
        func send(_ id: UUID) async throws -> BookUploadResult {
            try Task.checkCancellation()
            guard sessionID == repository.sessionID else { throw CancellationError() }
            let result = try await repository.upload(
                book, requestID: id, userID: userID, status: .postponed, progress: 0, updatedAt: date
            )
            guard sessionID == repository.sessionID else { throw CancellationError() }
            return result
        }
        do {
            return try await send(book.id)
        } catch APIError.server(409, "book_id_conflict", _) {
            return try await send(UUID())
        }
    }
}
