import Foundation

struct FolderRepository: FolderRepositoryProtocol {
    let service: FolderService

    let books: any BookRepositoryProtocol

    func prepare(_ url: URL, in folder: UploadFolder) async throws -> Book {
        let scoped = folder.url.startAccessingSecurityScopedResource()
        defer { if scoped { folder.url.stopAccessingSecurityScopedResource() } }
        try await service.downloadIfNeeded(url)
        return try await books.importBook(from: url)
    }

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
