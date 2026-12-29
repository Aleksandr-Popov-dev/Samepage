import Foundation

struct UploadCurrentBookUseCase {
    let repository: any LibraryRepositoryProtocol

    func execute(_ book: Book, position: ReadingPosition, status: BookStatus, updatedAt: Date) async throws {
        guard let userID = try await repository.currentUserID() else { return }

        func send(_ requestID: UUID) async throws -> UUID? {
            try Task.checkCancellation()
            return try await repository.upload(
                book, requestID: requestID, userID: userID, status: status,
                progress: status == .finished ? 1 : position.progress, updatedAt: updatedAt
            )
        }

        let serverBookID: UUID?
        do {
            serverBookID = try await send(book.id)
        } catch APIError.server(409, "book_id_conflict", _) {
            serverBookID = try await send(UUID())
        }
        // Для дубликата пару нужно записывать вместе с согласованным прогрессом.
        guard let serverBookID, try await repository.currentUserID() == userID else { return }
        try Task.checkCancellation()
        try repository.savePair(bookID: book.id, userID: userID, serverBookID: serverBookID)
    }
}
