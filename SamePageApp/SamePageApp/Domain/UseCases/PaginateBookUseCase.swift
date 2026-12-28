struct PaginateBookUseCase {
    let service: any PaginationServiceProtocol

    func execute(
        _ book: Book, style: PageStyle, previous: ReadingPosition?
    ) async throws -> BookPagination? {
        try Task.checkCancellation()
        let pages = try await service.paginate(book, style: style)
        try Task.checkCancellation()
        return BookPagination(bookID: book.id, pages: pages, progress: previous?.progress ?? 0)
    }
}
