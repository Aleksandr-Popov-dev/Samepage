struct StoredBook {
    let book: Book
    let position: ReadingPosition
    let status: BookStatus

    var openingPosition: ReadingPosition {
        guard status == .finished else { return position }
        return ReadingPosition(currentPage: position.totalPages - 1, totalPages: position.totalPages)
    }
}
