import Foundation

struct OpenLibraryBookUseCase {
    let repository: any LibraryActionRepositoryProtocol
    let paginate: PaginateBookUseCase

    func execute(
        _ item: LibraryItem, style: PageStyle, local: Book?, layout: BookPagination?
    ) async throws -> (book: Book, layout: BookPagination, item: LibraryItem)? {
        let session = repository.sessionID
        guard let user = try await repository.currentUserID() else { throw CancellationError() }
        let source = try repository.localSource()
        let paired = source?.userID == user && source?.serverBookID == item.id
        let book: Book
        if paired, let local, source?.id == local.id {
            if source?.status == .reading, item.status == .reading, layout?.bookID == local.id {
                return nil
            }
            book = local
        } else {
            let chapters = try await repository.chapters(bookID: item.id, userID: user)
            book = await Book.assemble(id: item.id, title: item.title, author: item.author,
                        language: item.language, chapters: chapters,
                        description: item.description, translator: item.translator, publicationYear: item.publicationYear)
        }
        let progress = item.status == .finished || (paired && source?.status == .finished) ? 0 : item.progress
        guard let pages = try await paginate.execute(book, style: style, progress: progress) else {
            throw BookImportError.noText
        }
        guard session == repository.sessionID else { throw CancellationError() }
        let date = Date()
        let next = BookSource(
            cover: item.cover, id: book.id, title: book.title, author: book.author, language: book.language,
            userID: user, serverBookID: item.id, status: .reading, progress: progress,
            updatedAt: date, isUntouchedImport: false
        )
        let stored = StoredBook(book: book, position: pages.position, status: .reading)
        try await repository.saveDownload(stored, source: next)
        do {
            try await repository.updateProgress(
                bookID: item.id, userID: user, status: .reading, progress: progress, updatedAt: date
            )
        } catch {
            // После сохранения на устройстве сбой PUT исправит следующая сверка.
        }
        let reading = LibraryItem(
            cover: item.cover, id: item.id, title: item.title, author: item.author, language: item.language,
            status: .reading, progress: progress, updatedAt: date,
            description: item.description, translator: item.translator, publicationYear: item.publicationYear, createdAt: item.createdAt,
            source: item.source, attribution: item.attribution
        )
        return (book, pages, reading)
    }
}
