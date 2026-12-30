import Foundation

struct RecommendationRepository: RecommendationRepositoryProtocol {
    let client: APIClient

    func send(owner: UUID, receiver: UUID, id: UUID, file: Book?) async throws {
        let body = RecommendationUploadDTO(
            receiverId: receiver, bookId: file == nil ? id : nil,
            book: file.map {
                .init(id: id, title: $0.title, author: $0.author, language: $0.language,
                      formatVersion: $0.formatVersion, chapters: $0.chapters)
            }
        )
        try await client.send(APIRequest(
            method: .post, path: "recommendations", body: body, expectedStatuses: [201], userID: owner
        ))
    }
}
