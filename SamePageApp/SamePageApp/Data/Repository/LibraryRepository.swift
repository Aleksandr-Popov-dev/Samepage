import Foundation

struct LibraryRepository: LibraryRepositoryProtocol {
    let client: APIClient
    let sessions: SessionService
    let storage: CurrentBookStorage

    var sessionID: UUID { sessions.sessionID }

    func currentUserID() async throws -> UUID? {
        try await sessions.currentUserID()
    }

    func upload(
        _ book: Book, requestID: UUID, userID: UUID, status: LibraryBookStatus,
        progress: Double, updatedAt: Date
    ) async throws -> BookUploadResult {
        let session = sessionID
        let date = updatedAt.ISO8601Format(.init(includingFractionalSeconds: true))
        var match = BookMatchDTO(title: book.title, author: book.author, contentHash: book.contentHash)
        let lookup = APIRequest(method: .post, path: "me/library/match", body: match, userID: userID)
        let found = try await client.send(lookup, as: BookMatchResponseDTO.self)

        func send(_ body: any Encodable & Sendable) async throws -> BookUploadResult {
            try Task.checkCancellation()
            guard session == sessionID else { throw CancellationError() }
            let request = APIRequest(
                method: .post, path: "me/library", body: body,
                expectedStatuses: [200, 201], userID: userID
            )
            let response = try await client.send(request, as: BookUploadResponseDTO.self)
            let result = try uploadResult(response)
            let id = response.bookId
            guard session == sessionID else { throw CancellationError() }
            if response.cover == nil, response.isPublished == false, let data = book.embeddedCover {
                if (try? await CoverRepository.upload(data, id: id, user: userID, client: client)) != nil {
                    storage.saveCover(data, localID: book.id, serverID: id)
                }
            } else if response.cover != nil, (try? storage.localSource()?.id) == book.id {
                let covers = CoverRepository(client: client, sessions: sessions, storage: storage)
                let data = await covers.load(id: id, thumbnail: false)
                storage.saveCover(data, localID: book.id, serverID: id)
            }
            return result
        }

        if let id = found.bookId {
            match.matchedBookId = id
            match.status = status.rawValue
            match.progress = progress
            match.updatedAt = date
            do {
                return try await send(match)
            } catch APIError.server(404, "book_not_found", _) {
                // Publication or personal link disappeared after the lookup.
            }
        }
        return try await send(BookUploadDTO(
            id: requestID, title: book.title, author: book.author, language: book.language,
            formatVersion: book.formatVersion, chapters: book.chapters,
            description: book.description, translator: book.translator, publicationYear: book.publicationYear,
            status: status.rawValue, progress: progress, updatedAt: date
        ))
    }

    private func uploadResult(_ response: BookUploadResponseDTO) throws -> BookUploadResult {
        guard (0...1).contains(response.progress),
              let date = try? Date(response.updatedAt, strategy: .iso8601) else {
            throw APIError.invalidResponse
        }
        return BookUploadResult(
            bookID: response.bookId, duplicate: response.duplicate, status: response.status,
            progress: response.progress, updatedAt: date
        )
    }

    func updateProgress(
        bookID: UUID, userID: UUID, status: BookStatus, progress: Double, updatedAt: Date
    ) async throws {
        let body = ProgressUpdateDTO(
            status: status.rawValue, progress: progress,
            updatedAt: updatedAt.ISO8601Format(.init(includingFractionalSeconds: true))
        )
        let request = APIRequest(
            method: .put, path: "me/library/\(bookID)/progress", body: body, userID: userID
        )
        try await client.send(request)
    }

    func savePair(
        bookID: UUID, userID: UUID, serverBookID: UUID, applied: ReadingProgress?
    ) throws {
        try storage.savePair(bookID: bookID, userID: userID, serverBookID: serverBookID, applied: applied)
    }
}

// MARK: - Download

extension LibraryRepository: BookDownloadRepositoryProtocol {
    func localSource() throws -> BookSource? {
        try storage.localSource()
    }

    func currentSource(userID: UUID) async throws -> BookSource? {
        let request = APIRequest(method: .get, path: "me/library/current", userID: userID)
        let item: CurrentLibraryItemDTO
        do {
            item = try await client.send(request, as: CurrentLibraryItemDTO.self)
        } catch APIError.server(404, "no_current_book", _) {
            return nil
        }
        guard item.status == "reading", (0...1).contains(item.progress),
              let date = try? Date(item.updatedAt, strategy: .iso8601) else {
            throw APIError.invalidResponse
        }
        return BookSource(
            cover: item.cover, id: item.bookId, title: item.title, author: item.author, language: item.language,
            userID: userID, serverBookID: item.bookId, status: .reading, progress: item.progress,
            updatedAt: date, isUntouchedImport: false,
            description: item.description, translator: item.translator, publicationYear: item.publicationYear
        )
    }

    func chapters(bookID: UUID, userID: UUID) async throws -> [Chapter] {
        let request = APIRequest(method: .get, path: "books/\(bookID)/content", userID: userID)
        let content = try await client.send(request, as: BookContentDTO.self)
        let file = BookContentFile(
            formatVersion: content.formatVersion, bookID: content.bookId, chapters: content.chapters
        )
        guard content.bookId == bookID, try file.isSupported() else { throw APIError.invalidResponse }
        return content.chapters
    }

    func saveDownload(_ stored: StoredBook, source: BookSource) async throws {
        var data: Data?
        if source.cover != nil, let id = source.serverBookID {
            let covers = CoverRepository(client: client, sessions: sessions, storage: storage)
            data = await covers.load(id: id, thumbnail: false)
        }
        _ = try await storage.replace(
            stored.book, position: stored.position, status: stored.status, source: source
        ) {
            guard sessions.activeUserID == source.userID else { throw CancellationError() }
        }
        if let id = source.serverBookID {
            storage.saveCover(data, localID: stored.book.id, serverID: id)
        }
    }
}

// MARK: - Library

extension LibraryRepository: LibraryListRepositoryProtocol {
    func page(status: LibraryBookStatus, offset: Int, limit: Int) async throws -> (items: [LibraryItem], total: Int) {
        guard let userID = try await currentUserID() else { throw CancellationError() }
        return try await Self.page(
            client: client, userID: userID, path: "me/library", status: status, offset: offset, limit: limit
        )
    }

    static func page(
        client: APIClient, userID: UUID, path: String, status: LibraryBookStatus, offset: Int, limit: Int
    ) async throws -> (items: [LibraryItem], total: Int) {
        let request = APIRequest(method: .get, path: path, query: [
            URLQueryItem(name: "status", value: status.rawValue),
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "offset", value: String(offset))
        ], userID: userID)
        let page = try await client.send(request, as: LibraryPageDTO.self)
        guard page.offset == offset, page.limit == limit, page.total >= 0,
              page.items.count <= limit else { throw APIError.invalidResponse }
        let items = try page.items.map { dto in
            guard dto.status == status.rawValue, (0...1).contains(dto.progress),
                  let date = try? Date(dto.updatedAt, strategy: .iso8601) else { throw APIError.invalidResponse }
            return LibraryItem(
                cover: dto.cover, id: dto.bookId, title: dto.title, author: dto.author, language: dto.language,
                status: status, progress: dto.progress, updatedAt: date,
                description: dto.description, translator: dto.translator, publicationYear: dto.publicationYear,
                createdAt: dto.createdAt.flatMap { try? Date($0, strategy: .iso8601) },
                isPublished: dto.isPublished == true, ownBookID: dto.ownBookId,
                source: dto.sourceUrl.flatMap { URL(string: $0) }, attribution: dto.attribution
            )
        }
        return (items, page.total)
    }
}

extension LibraryRepository: LibraryActionRepositoryProtocol {
    func addSharedBook(
        owner: UUID, book: UUID, userID: UUID, status: LibraryBookStatus
    ) async throws -> LibraryItem {
        let request = APIRequest(
            method: .post, path: "users/\(owner)/library/\(book)", body: ["status": status.rawValue],
            expectedStatuses: [200, 201], userID: userID
        )
        let dto = try await client.send(request, as: CurrentLibraryItemDTO.self)
        guard dto.status == status.rawValue, (0...1).contains(dto.progress),
              let date = try? Date(dto.updatedAt, strategy: .iso8601) else { throw APIError.invalidResponse }
        return LibraryItem(
            cover: dto.cover, id: dto.bookId, title: dto.title, author: dto.author, language: dto.language,
            status: status, progress: dto.progress, updatedAt: date,
            description: dto.description, translator: dto.translator, publicationYear: dto.publicationYear,
            createdAt: dto.createdAt.flatMap { try? Date($0, strategy: .iso8601) },
            source: dto.sourceUrl.flatMap { URL(string: $0) }, attribution: dto.attribution
        )
    }

    func deleteBook(_ id: UUID, userID: UUID) async throws {
        let request = APIRequest(
            method: .delete, path: "me/library/\(id)", expectedStatuses: [204, 404], userID: userID
        )
        try await client.send(request)
    }

    func changeStatus(_ id: UUID, userID: UUID, status: LibraryBookStatus) async throws -> LibraryItem {
        let request = APIRequest(
            method: .patch, path: "me/library/\(id)", body: ["status": status.rawValue], userID: userID
        )
        let dto = try await client.send(request, as: CurrentLibraryItemDTO.self)
        guard dto.bookId == id, dto.status == status.rawValue, (0...1).contains(dto.progress),
              let date = try? Date(dto.updatedAt, strategy: .iso8601) else { throw APIError.invalidResponse }
        return LibraryItem(
            cover: dto.cover, id: id, title: dto.title, author: dto.author, language: dto.language,
            status: status, progress: dto.progress, updatedAt: date,
            description: dto.description, translator: dto.translator, publicationYear: dto.publicationYear,
            createdAt: dto.createdAt.flatMap { try? Date($0, strategy: .iso8601) },
            source: dto.sourceUrl.flatMap { URL(string: $0) }, attribution: dto.attribution
        )
    }

    func finishLocal(_ source: BookSource, at date: Date) throws {
        guard let user = source.userID, let server = source.serverBookID else { throw APIError.invalidResponse }
        try storage.savePair(
            bookID: source.id, userID: user, serverBookID: server,
            applied: ReadingProgress(status: .finished, progress: 1, updatedAt: date)
        )
    }

    func closeLocal(_ source: BookSource) throws {
        try storage.close(bookID: source.id)
    }
}
