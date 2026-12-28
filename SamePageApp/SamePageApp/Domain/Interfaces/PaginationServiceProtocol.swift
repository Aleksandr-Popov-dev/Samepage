nonisolated protocol PaginationServiceProtocol: Sendable {
    func paginate(_ book: Book, style: PageStyle) async throws -> [BookPage]
}
