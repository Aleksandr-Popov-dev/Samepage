import Foundation

struct CatalogRepository: CatalogRepositoryProtocol {
    let client: APIClient

    func feeds(user: UUID) async throws -> CatalogFeeds {
        let request = APIRequest(method: .get, path: "catalog/feeds", userID: user)
        let dto = try await client.send(request, as: CatalogFeedsDTO.self)
        return try CatalogFeeds(
            favoriteAuthors: dto.favoriteAuthors.map(item),
            friendsReading: dto.friendsReading.map(item)
        )
    }

    func search(user: UUID, query: String, offset: Int, limit: Int) async throws -> (items: [CatalogItem], total: Int) {
        let request = APIRequest(method: .get, path: "catalog/books", query: [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "offset", value: String(offset)),
            URLQueryItem(name: "limit", value: String(limit))
        ], userID: user)
        let dto = try await client.send(request, as: CatalogPageDTO.self)
        guard dto.offset == offset, dto.limit == limit, dto.items.count <= limit, dto.total >= 0 else {
            throw APIError.invalidResponse
        }
        return (try dto.items.map(item), dto.total)
    }

    func add(user: UUID, id: UUID, read: Bool) async throws -> LibraryItem {
        let request = APIRequest(
            method: .post, path: "catalog/books/\(id)/library",
            body: ["status": read ? "reading" : "postponed"],
            expectedStatuses: [200, 201], userID: user
        )
        let item = try personal(await client.send(request, as: CurrentLibraryItemDTO.self))
        guard !read || item.status == .reading else { throw APIError.invalidResponse }
        return item
    }

    // MARK: - Mapping

    private func item(_ dto: CatalogItemDTO) throws -> CatalogItem {
        guard dto.isPublished else { throw APIError.invalidResponse }
        return try CatalogItem(
            id: dto.bookId, title: dto.title, author: dto.author, description: dto.description, translator: dto.translator,
            publicationYear: dto.publicationYear, cover: dto.cover,
            source: dto.sourceUrl.flatMap { URL(string: $0) }, attribution: dto.attribution,
            libraryItem: dto.libraryItem.map(personal)
        )
    }

    private func personal(_ dto: CurrentLibraryItemDTO) throws -> LibraryItem {
        guard let status = LibraryBookStatus(rawValue: dto.status), (0...1).contains(dto.progress),
              let date = try? Date(dto.updatedAt, strategy: .iso8601) else { throw APIError.invalidResponse }
        return LibraryItem(
            cover: dto.cover, id: dto.bookId, title: dto.title, author: dto.author,
            language: dto.language, status: status, progress: dto.progress, updatedAt: date,
            description: dto.description, translator: dto.translator, publicationYear: dto.publicationYear,
            createdAt: dto.createdAt.flatMap { try? Date($0, strategy: .iso8601) },
            source: dto.sourceUrl.flatMap { URL(string: $0) }, attribution: dto.attribution
        )
    }
}
