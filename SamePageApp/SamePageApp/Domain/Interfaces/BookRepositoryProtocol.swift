import Foundation

protocol BookRepositoryProtocol {
    func importBook(from url: URL) async throws -> Book
}
