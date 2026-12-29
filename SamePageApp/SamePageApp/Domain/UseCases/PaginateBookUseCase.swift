struct PaginateBookUseCase {
    let service: any PaginationServiceProtocol

    func execute(
        _ book: Book, style: PageStyle, previous: ReadingPosition?
    ) async throws -> BookPagination? {
        try await execute(book, style: style, progress: previous?.progress ?? 0)
    }

    func execute(_ book: Book, style: PageStyle, progress: Double) async throws -> BookPagination? {
        try Task.checkCancellation()
        let pages = try await service.paginate(book, style: style)
        try Task.checkCancellation()
        return BookPagination(bookID: book.id, pages: pages, progress: progress)
    }
}
