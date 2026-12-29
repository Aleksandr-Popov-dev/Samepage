import Foundation

struct UploadCurrentBookUseCase {
    let repository: any LibraryRepositoryProtocol

    func execute(
        _ book: Book, position: ReadingPosition, status: BookStatus, updatedAt: Date?,
        onDuplicate: (ReadingProgress?) -> Void
    ) async throws {
        guard let userID = try await repository.currentUserID(),
              let source = try repository.localSource(), source.id == book.id else { return }
        try Task.checkCancellation()
        let sessionID = repository.sessionID
        let date = updatedAt ?? source.updatedAt
        let progress = status == .finished ? 1 : position.progress
        if source.userID == userID, let serverID = source.serverBookID {
            try await repository.updateProgress(
                bookID: serverID, userID: userID, status: status, progress: progress, updatedAt: date
            )
            return
        }

        func send(_ requestID: UUID) async throws -> BookUploadResult {
            try Task.checkCancellation()
            guard repository.sessionID == sessionID else { throw CancellationError() }
            return try await repository.upload(
                book, requestID: requestID, userID: userID, status: status == .reading ? .reading : .finished,
                progress: progress, updatedAt: date
            )
        }

        let result: BookUploadResult
        do {
            result = try await send(book.id)
        } catch APIError.server(409, "book_id_conflict", _) {
            result = try await send(UUID())
        }
        try Task.checkCancellation()
        guard repository.sessionID == sessionID,
              let latest = try repository.localSource(), latest.id == book.id else { return }

        // Листание во время POST меняет решение, даже если пользователь вернулся на первую страницу.
        let applied = result.duplicate && latest.isUntouchedImport
            ? serverProgress(result, importedAt: latest.updatedAt) : nil
        try repository.savePair(
            bookID: book.id, userID: userID, serverBookID: result.bookID, applied: applied
        )
        guard result.duplicate else { return }
        onDuplicate(applied)
        if applied != nil, result.status != .postponed { return }
        let outgoing = applied ?? ReadingProgress(
            status: latest.status, progress: latest.progress, updatedAt: latest.updatedAt
        )
        try await repository.updateProgress(
            bookID: result.bookID, userID: userID, status: outgoing.status,
            progress: outgoing.progress, updatedAt: outgoing.updatedAt
        )
    }

    private func serverProgress(_ result: BookUploadResult, importedAt: Date) -> ReadingProgress {
        let finished = result.status == .finished
        return ReadingProgress(
            status: finished ? .finished : .reading,
            progress: finished ? 1 : result.progress,
            updatedAt: result.status == .postponed ? importedAt : result.updatedAt
        )
    }
}
