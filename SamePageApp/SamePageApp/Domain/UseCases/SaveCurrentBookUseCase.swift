struct SaveCurrentBookUseCase {
    let repository: any CurrentBookRepositoryProtocol

    func execute(_ book: Book, layout: BookPagination, status: BookStatus) async throws {
        try await repository.replace(book, position: layout.position, status: status)
    }
}
