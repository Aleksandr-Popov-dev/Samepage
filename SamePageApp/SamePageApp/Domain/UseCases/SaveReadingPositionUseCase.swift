struct SaveReadingPositionUseCase {
    let repository: any CurrentBookRepositoryProtocol

    func execute(_ layout: BookPagination, status: BookStatus) throws {
        try repository.update(bookID: layout.bookID, position: layout.position, status: status)
    }
}
