import Foundation

nonisolated struct RecommendationUploadDTO: Encodable, Sendable {
    let receiverId: UUID
    let bookId: UUID?
    let book: File?

    nonisolated struct File: Encodable, Sendable {
        let id: UUID
        let title: String
        let author: String
        let language: String
        let formatVersion: Int
        let chapters: [Chapter]
        var description: String?
        let translator: String?
        let publicationYear: Int?
    }
}
