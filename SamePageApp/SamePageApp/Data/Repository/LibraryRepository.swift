import Foundation

struct LibraryRepository: LibraryRepositoryProtocol {
    let client: APIClient
    let sessions: SessionService
    let storage: CurrentBookStorage

    func currentUserID() async throws -> UUID? {
        try await sessions.currentUserID()
    }

    func upload(
        _ book: Book, requestID: UUID, userID: UUID, status: BookStatus,
        progress: Double, updatedAt: Date
    ) async throws -> UUID? {
        let body = BookUploadDTO(
            id: requestID, title: book.title, author: book.author, language: book.language,
            formatVersion: book.formatVersion, chapters: book.chapters, status: status.rawValue,
            progress: progress, updatedAt: updatedAt.ISO8601Format(.init(includingFractionalSeconds: true))
        )
        let request = APIRequest(
            method: .post, path: "me/library", body: body,
            expectedStatuses: [200, 201], userID: userID
        )
        let response = try await client.send(request, as: BookUploadResponseDTO.self)
        return response.duplicate ? nil : response.bookId
    }

    func savePair(bookID: UUID, userID: UUID, serverBookID: UUID) throws {
        try storage.savePair(bookID: bookID, userID: userID, serverBookID: serverBookID)
    }
}
