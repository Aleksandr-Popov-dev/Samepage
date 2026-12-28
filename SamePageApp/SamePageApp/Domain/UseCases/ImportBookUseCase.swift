import Foundation

struct ImportBookUseCase {
    let repository: any BookRepositoryProtocol

    func execute(from url: URL) async throws -> Book {
        guard FileExtensionValidator(allowed: ["epub"]).accepts(url) else {
            throw BookImportError.unsupportedFormat
        }
        return try await repository.importBook(from: url)
    }
}
