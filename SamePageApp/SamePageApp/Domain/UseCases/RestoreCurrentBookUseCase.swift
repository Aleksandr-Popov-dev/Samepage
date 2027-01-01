import Foundation

struct RestoreCurrentBookUseCase {
    let repository: any CurrentBookRepositoryProtocol
    var library: (any BookDownloadRepositoryProtocol)?

    func execute() async throws -> StoredBook? {
        try await repository.load()
    }

    func download(
        style: PageStyle, paginate: PaginateBookUseCase, onStart: () -> Void
    ) async throws -> (StoredBook, BookPagination)? {
        guard let library, let userID = try await library.currentUserID() else { return nil }
        try Task.checkCancellation()
        let local = try library.localSource()
        let source: BookSource
        if let local {
            guard local.userID == userID, local.serverBookID != nil else { return nil }
            onStart()
            source = local
        } else {
            onStart()
            guard let current = try await library.currentSource(userID: userID) else { return nil }
            source = current
        }
        try Task.checkCancellation()
        guard let serverID = source.serverBookID else { return nil }
        let chapters = try await library.chapters(bookID: serverID, userID: userID)
        let book = await Book.assemble(
            id: source.id, title: source.title, author: source.author, language: source.language,
            chapters: chapters, description: source.description, translator: source.translator, publicationYear: source.publicationYear
        )
        if let hash = source.contentHash, hash != book.contentHash { throw APIError.invalidResponse }
        guard let layout = try await paginate.execute(book, style: style, progress: source.progress) else {
            throw BookImportError.noText
        }
        let status: BookStatus = local == nil && layout.isLastPage ? .finished : source.status
        let stored = StoredBook(book: book, position: layout.position, status: status)
        try await library.saveDownload(stored, source: source)
        return (stored, layout)
    }
}
