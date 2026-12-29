import Foundation

struct SelectFolderUseCase {
    let repository: any FolderRepositoryProtocol

    func execute(_ url: URL? = nil) async throws -> UploadFolder? {
        if let url { return try await repository.select(url) }
        return try await repository.restore()
    }
}
