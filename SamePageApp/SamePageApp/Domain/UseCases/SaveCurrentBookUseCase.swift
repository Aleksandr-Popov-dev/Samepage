import Foundation

struct SaveCurrentBookUseCase {
    let repository: any CurrentBookRepositoryProtocol

    func execute(_ book: Book, layout: BookPagination, status: BookStatus) async throws -> Date {
        try await repository.replace(book, position: layout.position, status: status)
    }
}
