import Foundation

nonisolated struct BookPagination: Sendable {
    let bookID: UUID
    let pages: [BookPage]
    let position: ReadingPosition

    init?(bookID: UUID, pages: [BookPage], progress: Double) {
        guard pages.isEmpty == false else { return nil }
        self.bookID = bookID
        self.pages = pages
        position = ReadingPosition(progress: progress, totalPages: pages.count)
    }
}
