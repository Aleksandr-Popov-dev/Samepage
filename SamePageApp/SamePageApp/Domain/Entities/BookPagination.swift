import Foundation

nonisolated struct BookPagination: Sendable {
    let bookID: UUID
    let pages: [BookPage]
    private(set) var position: ReadingPosition

    var currentPage: BookPage { pages[position.currentPage] }
    var isLastPage: Bool { position.currentPage == pages.count - 1 }

    init?(bookID: UUID, pages: [BookPage], progress: Double) {
        guard pages.isEmpty == false else { return nil }
        self.bookID = bookID
        self.pages = pages
        position = ReadingPosition(progress: progress, totalPages: pages.count)
    }

    mutating func turnPage(forward: Bool) {
        let next = position.currentPage + (forward ? 1 : -1)
        guard pages.indices.contains(next) else { return }
        position = ReadingPosition(currentPage: next, totalPages: pages.count)
    }
}
