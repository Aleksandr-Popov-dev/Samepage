import Foundation

struct BookRepository: BookRepositoryProtocol {
    let parser: EpubParserService

    func importBook(from url: URL) async throws -> Book {
        try await parser.parse(url)
    }
}
