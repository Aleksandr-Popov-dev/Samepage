import Foundation

struct FindBooksUseCase {
    let repository: any FolderRepositoryProtocol

    func execute(in folder: UploadFolder) async throws -> [URL] {
        try await repository.find(in: folder).sorted { $0.path < $1.path }
    }
}
