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
            change: ChangeLibraryStatusUseCase(repository: repo)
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
            await library.perform(to, reader: reader, main: main)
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
        let task = Task { await library.perform(.reading, reader: reader, main: main) }
        for _ in 0..<100 {
            if calls == 1 { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        library.present(item(.postponed))
        await library.perform(.finished, reader: reader, main: main)
        gate.continuation.finish()
        await task.value
        #expect(main.selected == .profile && calls == 1 && library.actionError != nil)
        #expect(try await local.load()?.book == old)
        #expect(try await local.load()?.position == pos)
    }
}
