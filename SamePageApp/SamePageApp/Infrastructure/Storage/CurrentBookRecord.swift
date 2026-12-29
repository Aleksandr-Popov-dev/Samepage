import Foundation
import SwiftData

@Model
final class CurrentBookRecord {
    @Attribute(.unique) var id: UUID
    var title: String
    var author: String
    var language: String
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
        statusRaw = status.rawValue
        currentPage = position.currentPage
        totalPages = position.totalPages
        updatedAt = .now
        isUntouchedImport = true
    }
}
