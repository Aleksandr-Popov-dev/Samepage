import Foundation

struct AddCatalogBookUseCase {
    let repository: any CatalogRepositoryProtocol

    func execute(user: UUID, item: CatalogItem, read: Bool) async throws -> LibraryItem {
        if !read, let saved = item.libraryItem { return saved }
        return try await repository.add(user: user, id: item.id, read: read)
    }
}
