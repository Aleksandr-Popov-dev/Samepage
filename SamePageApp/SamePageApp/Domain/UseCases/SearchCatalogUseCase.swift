import Foundation

struct SearchCatalogUseCase {
    let repository: any CatalogRepositoryProtocol

    func execute(user: UUID, query: String, offset: Int) async throws -> (items: [CatalogItem], total: Int) {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return ([], 0) }
        return try await repository.search(user: user, query: term, offset: offset, limit: 20)
    }
}
