import Foundation
import SwiftData

@Model
final class CurrentBookRecord {
    @Attribute(.unique) var id: UUID
    var title: String
    var author: String
    var language: String
    var annotation: String?
    var translator: String?
    var publicationYear: Int?
    var contentHash: String?
    var statusRaw: String
    var currentPage: Int
    var totalPages: Int
    var updatedAt: Date
    var libraryUserID: UUID?
    var serverBookID: UUID?
    var isUntouchedImport: Bool

    init(book: Book, position: ReadingPosition, status: BookStatus) {
        id = book.id
        title = book.title
        author = book.author
        language = book.language
        contentHash = book.contentHash
        annotation = book.description
        translator = book.translator
        publicationYear = book.publicationYear
        statusRaw = status.rawValue
        currentPage = position.currentPage
        totalPages = position.totalPages
        updatedAt = .now
        isUntouchedImport = true
    }
}
