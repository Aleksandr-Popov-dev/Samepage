import Foundation

struct BookSource {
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
    var translator: String?
    var publicationYear: Int?
    var contentHash: String?
}
