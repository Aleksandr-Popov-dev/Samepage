import Foundation

struct FolderRepository: FolderRepositoryProtocol {
    let service: FolderService

    func restore() async throws -> UploadFolder? {
        try await service.restore()
    }

    func select(_ url: URL) async throws -> UploadFolder {
        try await service.select(url)
    }

    func find(in folder: UploadFolder) async throws -> [URL] {
        try await service.files(in: folder.url).filter {
            FileExtensionValidator(allowed: ["epub"]).accepts($0)
        }
    }
}
