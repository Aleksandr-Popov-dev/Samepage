import Foundation
import Testing
@testable import SamePageApp

@MainActor
struct LibraryActionTests {
    private let user = SessionStorageStub.sample()
    private let local = BookTestStorage.repository()
    private let id = UUID()

    private func item(_ status: LibraryBookStatus) -> LibraryItem {
        LibraryItem(id: id, title: "Книга", author: "", language: "ru", status: status,
                    progress: status == .finished ? 1 : 0.5, updatedAt: .now)
    }

    private func models(
        transport: @escaping (URLRequest) async throws -> (Data, URLResponse)
    ) async -> (LibraryViewModel, BookViewModel) {
        let sessions = SessionService(storage: SessionStorageStub(user), refresh: AuthRepository.refresh)
        let client = APIClient(baseURL: "https://example.com", sessions: sessions, transport: transport)
        let repo = LibraryRepository(client: client, sessions: sessions, storage: local.storage)
        let paginate = PaginateBookUseCase(service: PaginationServiceStub())
        let reader = BookViewModel(
            importBook: ImportBookUseCase(repository: BookRepository(parser: EpubParserService())),
            paginateBook: paginate, restoreBook: RestoreCurrentBookUseCase(repository: local),
            saveBook: SaveCurrentBookUseCase(repository: local),
            savePosition: SaveReadingPositionUseCase(repository: local),
            uploadBook: UploadCurrentBookUseCase(repository: repo)
        )
        await reader.paginate(for: CGSize(width: 375, height: 720))
        let library = LibraryViewModel(
            load: LoadLibraryUseCase(repository: repo),
            open: OpenLibraryBookUseCase(repository: repo, paginate: paginate),
            change: ChangeLibraryStatusUseCase(repository: repo),
            remove: DeleteLibraryBookUseCase(repository: repo)
        )
        return (library, reader)
    }

    @Test
    func readFinishRestartAndPostpone() async throws {
        let main = MainViewModel()
        var methods: [String] = []
        let (library, reader) = await models { request in
            let url = try #require(request.url)
            let method = try #require(request.httpMethod)
            methods.append(method)
            let http = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
            if method == "GET" {
                let json = """
                {"book_id":"\(id)","format_version":1,"chapters":[{"id":1,"title":"","text":"Текст"}]}
                """
                return (Data(json.utf8), http)
            }
            let data = try #require(request.httpBody)
            let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            if method == "PUT" {
                #expect(json["progress"] as? Double == (methods.count == 2 ? 0.5 : 0))
                throw URLError(.notConnectedToInternet)
            }
            let status = try #require(json["status"] as? String)
            let body = """
            {"book_id":"\(id)","title":"Книга","author":"","language":"ru","status":"\(status)",
            "progress":\(status == "finished" ? 1 : 0),"updated_at":"2026-01-01T10:00:00Z"}
            """
            return (Data(body.utf8), http)
        }
        func act(_ from: LibraryBookStatus, _ to: LibraryBookStatus) async {
            main.select(.profile)
            library.present(item(from))
            await library.perform(.status(to), reader: reader, main: main)
        }
        await act(.postponed, .reading)
        #expect(main.selected == .book && reader.pagination?.position.currentPage == 4)
        await act(.reading, .reading)
        #expect(methods == ["GET", "PUT"])
        await act(.reading, .finished)
        #expect(main.selected == .profile && reader.pagination?.isLastPage == true)
        #expect(try await local.load()?.status == .finished)
        await act(.finished, .reading)
        #expect(reader.pagination?.position.currentPage == 0 && reader.status == .reading)
        await act(.reading, .postponed)
        #expect(try await local.load() == nil)
        #expect(reader.book == nil && reader.pagination == nil)
        #expect(methods == ["GET", "PUT", "PATCH", "PUT", "PATCH"])
    }

    @Test
    func failedDownloadPreservesBookAndRejectsSecondAction() async throws {
        let main = MainViewModel()
        main.select(.profile)
        var calls = 0
        let gate = AsyncStream<Void>.makeStream()
        let (library, reader) = await models { _ in
            calls += 1
            for await _ in gate.stream { break }
            throw URLError(.notConnectedToInternet)
        }
        let old = Book(id: UUID(), title: "A", author: "", language: "ru", formatVersion: 1,
                       chapters: [Chapter(id: 1, title: "", text: "B")])
        let pos = ReadingPosition(currentPage: 2, totalPages: 10)
        _ = try await local.replace(old, position: pos, status: .reading)
        library.present(item(.reading))
        let task = Task { await library.perform(.status(.reading), reader: reader, main: main) }
        for _ in 0..<100 {
            if calls == 1 { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        library.present(item(.postponed))
        await library.perform(.status(.finished), reader: reader, main: main)
        gate.continuation.finish()
        await task.value
        #expect(main.selected == .profile && calls == 1 && library.actionError != nil)
        #expect(try await local.load()?.book == old)
        #expect(try await local.load()?.position == pos)
    }
}

extension LibraryActionTests {
    @Test(arguments: [204, 404, 500])
    func deletionResponses(_ status: Int) async throws {
        let main = MainViewModel()
        let (library, reader) = await models { request in
            let url = try #require(request.url)
            #expect(request.httpMethod == "DELETE")
            #expect(url.path == "/me/library/" + id.uuidString)
            let http = try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil))
            return (Data(), http)
        }
        let book = Book(id: UUID(), title: "Книга", author: "", language: "ru", formatVersion: 1,
                        chapters: [Chapter(id: 1, title: "", text: "Текст")])
        let style = PageStyle(size: CGSize(width: 375, height: 720))
        let pages = try await PaginationServiceStub().paginate(book, style: style)
        let layout = try #require(BookPagination(bookID: book.id, pages: pages, progress: 0.5))
        _ = try await local.replace(book, position: layout.position, status: .reading)
        try local.storage.savePair(bookID: book.id, userID: user.user.id, serverBookID: id)
        reader.displayLibraryBook(book, layout: layout)
        library.configurePreview(items: [item(.reading)], loading: false, error: nil)
        library.present(item(.reading))
        await library.perform(.delete, reader: reader, main: main)
        if status == 500 {
            #expect(library.items.count == 1 && library.actionError != nil)
            #expect(reader.book == book && reader.pagination?.position == layout.position)
            #expect(try await local.load()?.book == book)
        } else {
            #expect(library.items.isEmpty && library.actionError == nil)
            #expect(reader.book == nil && reader.pagination == nil)
            #expect(try await local.load() == nil)
        }
    }

    @Test(arguments: [true, false])
    func ignoresUnrelatedPair(_ sameUser: Bool) async throws {
        let (library, reader) = await models { request in
            let url = try #require(request.url)
            let http = try #require(HTTPURLResponse(url: url, statusCode: 204, httpVersion: nil, headerFields: nil))
            return (Data(), http)
        }
        let book = Book(id: id, title: "Книга", author: "", language: "ru", formatVersion: 1,
                        chapters: [Chapter(id: 1, title: "", text: "Текст")])
        _ = try await local.replace(book, position: ReadingPosition(currentPage: 0, totalPages: 4), status: .reading)
        try local.storage.savePair(bookID: id, userID: sameUser ? user.user.id : UUID(), serverBookID: sameUser ? UUID() : id)
        library.present(item(.reading))
        await library.perform(.delete, reader: reader, main: MainViewModel())
        #expect(try await local.load()?.book == book)
    }
}

#if DEBUG
extension LibraryActionTests {
    @Test
    func returnsToNearestRemainingBook() async throws {
        let (library, reader) = await models { request in
            let url = try #require(request.url)
            let response = try #require(HTTPURLResponse(
                url: url, statusCode: 204, httpVersion: nil, headerFields: nil
            ))
            return (Data(), response)
        }
        let main = MainViewModel()
        main.select(.profile)
        let rows = ["А", "Б", "В"].map {
            LibraryItem(id: UUID(), title: $0, author: "", language: "ru",
                        status: .reading, progress: 0.1, updatedAt: .now)
        }
        library.configurePreview(items: rows, loading: false, error: nil)
        for (index, next) in [(1, rows[2].id), (2, rows[0].id), (0, nil)] {
            library.present(rows[index])
            await library.perform(.delete, reader: reader, main: main)
            #expect(library.returnTo == next)
            #expect(library.menu == nil && library.actionError == nil)
        }
        #expect(library.items.isEmpty && library.section == .reading)
    }
}
#endif
