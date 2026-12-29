import Foundation

protocol FolderRepositoryProtocol {
    func restore() async throws -> UploadFolder?
    func select(_ url: URL) async throws -> UploadFolder
    func find(in folder: UploadFolder) async throws -> [URL]
}
