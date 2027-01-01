import Foundation

struct BookSource {
    var cover: BookCover?
    let id: UUID
    let title: String
    let author: String
    let language: String
    let userID: UUID?
    let serverBookID: UUID?
    let status: BookStatus
    let progress: Double
    let updatedAt: Date
    let isUntouchedImport: Bool
    var description: String?
    var translator: String?
    var publicationYear: Int?
    var contentHash: String?
}
