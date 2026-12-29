struct SaveReadingPositionUseCase {
    let repository: any CurrentBookRepositoryProtocol

    func resize(_ layout: BookPagination) throws {
        try repository.resize(bookID: layout.bookID, position: layout.position)
    }

    func execute(_ layout: BookPagination, status: BookStatus) throws {
        try repository.update(bookID: layout.bookID, position: layout.position, status: status)
    }
}
