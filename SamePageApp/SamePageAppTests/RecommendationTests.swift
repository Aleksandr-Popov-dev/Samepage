import Foundation
import SwiftUI
import Testing
@testable import SamePageApp

@MainActor
struct RecommendationTests {
    private let session = SessionStorageStub.sample()
    private let friend = PublicUser(id: UUID(), username: "test", fullName: "", avatarUrl: nil)

    private func model(
        _ transport: @escaping (URLRequest) async throws -> (Data, URLResponse)
    ) -> RecommendationViewModel {
        let sessions = SessionService(storage: SessionStorageStub(session), refresh: AuthRepository.refresh)
        let client = APIClient(baseURL: "https://example.com", sessions: sessions, transport: transport)
        let result = RecommendationViewModel(
            library: LoadLibraryUseCase(repository: LibraryRepository(
                client: client, sessions: sessions, storage: BookTestStorage.repository().storage
            )),
            friends: LoadRecipientsUseCase(repository: FriendsRepository(client: client)),
            importer: ImportBookUseCase(repository: BookRepository(parser: EpubParserService())),
            send: SendRecommendationUseCase(repository: RecommendationRepository(client: client))
        )
        result.reset(owner: session.user.id)
        return result
    }

    @Test
    func fileRetryAndReset() async throws {
        let url = try EpubFixture().write()
        defer { try? FileManager.default.removeItem(at: url) }
        var ids: [String] = []
        let sender = model { request in
            let endpoint = try #require(request.url)
            var status = 200
            var data = Data(#"{"items":[],"total":0,"limit":100,"offset":0}"#.utf8)
            if request.httpMethod == "POST" {
                #expect(endpoint.path == "/recommendations")
                let body = try #require(request.httpBody)
                let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
                #expect(json["book_id"] == nil)
                let book = try #require(json["book"] as? [String: Any])
                #expect(book["chapters"] != nil && book["progress"] == nil)
                ids.append(try #require(book["id"] as? String))
                status = ids.count <= 2 ? 409 : 201
                data = Data(#"{"error":{"code":"book_id_conflict","message":"Конфликт"}}"#.utf8)
            } else {
                #expect(endpoint.path == "/me/library")
            }
            return (data, try #require(HTTPURLResponse(url: endpoint, statusCode: status, httpVersion: nil, headerFields: nil)))
        }
        await sender.load(.bookFor(friend))
        await sender.selectFile(.success(url))
        #expect(ids.count == 2 && Set(ids).count == 2)
        #expect(sender.error == "Конфликт" && sender.fileTitle != nil)
        await sender.retry()
        #expect(sender.sent && sender.error == nil && ids.count == 3)
        sender.reset(owner: nil)
        #expect(sender.selected == nil && sender.fileTitle == nil && !sender.sent)
    }

    @Test
    func chooseFriendAndRetry() async throws {
        let book = LibraryItem(id: UUID(), title: "Роман", author: "", language: "ru",
                               status: .reading, progress: 0.4, updatedAt: .now)
        var requests = 0
        let sender = model { request in
            let url = try #require(request.url)
            var status = 200
            if request.httpMethod == "POST" {
                requests += 1
                let body = try JSONDecoder().decode([String: UUID].self, from: try #require(request.httpBody))
                #expect(body == ["receiver_id": friend.id, "book_id": book.id])
                if requests == 1 { throw URLError(.notConnectedToInternet) }
                status = 201
            }
            return (Data(#"{"items":[],"total":0}"#.utf8), try #require(HTTPURLResponse(
                url: url, statusCode: status, httpVersion: nil, headerFields: nil
            )))
        }
        await sender.load(.friendFor(book))
        #expect(sender.loaded && sender.recipients.isEmpty)
        await sender.select(friend.id)
        #expect(sender.selected == friend.id && sender.error != nil)
        await sender.retry()
        #expect(sender.sent && requests == 2)
    }

    @Test
    func previews() {
        for view in [
            RecommendationView.preview(), RecommendationView.preview(file: true),
            RecommendationView.preview(empty: true), RecommendationView.preview(file: true, empty: true),
            RecommendationView.preview(loaded: false), RecommendationView.preview(sent: true),
            RecommendationView.preview(error: "Нет подключения к интернету.")
        ] {
            #expect(ImageRenderer(content: view.frame(width: 350, height: 360)).cgImage != nil)
        }
    }
}

extension RecommendationTests {
    @Test(arguments: ["start", "downloadError", "conflict", "postpone", "reject"])
    func incoming(_ scenario: String) async throws {
        let local = BookTestStorage.repository()
        let sessions = SessionService(storage: SessionStorageStub(session), refresh: AuthRepository.refresh)
        let personal = UUID(), id = UUID()
        var downloads = 0
        var reads = 0
        let action = RecommendationAction(rawValue: scenario) ?? .start
        let client = APIClient(baseURL: "https://example.com", sessions: sessions) { request in
            let url = try #require(request.url)
            var status = 200
            var json = #"{"items":[],"total":0}"#
            if url.path == "/recommendations/incoming" {
                reads += 1
                if reads == 1 || scenario == "start" {
                    json = """
                    {"items":[{"id":"\(id)","sender":{"id":"\(friend.id)","username":"friend","full_name":""},
                    "book":{"book_id":"\(UUID())","title":"Роман","author":"Автор"}}],"total":1}
                    """
                }
            } else if request.httpMethod == "POST" {
                #expect(url.path == "/recommendations/\(id)/\(action.rawValue)")
                #expect(request.httpBody == nil)
                if scenario == "conflict" {
                    status = 409
                    json = #"{"error":{"code":"recommendation_already_handled","message":"Обработано"}}"#
                } else {
                    json = """
                    {"library_item":{"book_id":"\(personal)","title":"Роман","author":"Автор","language":"ru",
                    "status":"reading","progress":0.5,"updated_at":"2026-01-01T10:00:00Z"}}
                    """
                }
            } else if url.path.hasSuffix("/content") {
                downloads += 1
                #expect(url.path == "/books/\(personal)/content")
                if scenario == "downloadError" { throw URLError(.notConnectedToInternet) }
                json = """
                {"book_id":"\(personal)","format_version":1,"chapters":[{"id":1,"title":"","text":"Текст"}]}
                """
            }
            let response = try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil))
            return (Data(json.utf8), response)
        }
        let repo = LibraryRepository(client: client, sessions: sessions, storage: local.storage)
        let paginate = PaginateBookUseCase(service: PaginationServiceStub())
        let reader = BookViewModel(
            importBook: ImportBookUseCase(repository: BookRepository(parser: EpubParserService())),
            paginateBook: paginate, restoreBook: RestoreCurrentBookUseCase(repository: local),
            saveBook: SaveCurrentBookUseCase(repository: local),
            savePosition: SaveReadingPositionUseCase(repository: local),
            uploadBook: UploadCurrentBookUseCase(repository: repo)
        )
        let previous = Book(id: UUID(), title: "A", author: "", language: "ru", formatVersion: 1,
                            chapters: [Chapter(id: 1, title: "", text: "B")])
        let size = CGSize(width: 375, height: 720)
        await reader.paginate(for: size)
        let pages = try await PaginationServiceStub().paginate(previous, style: PageStyle(size: size))
        let layout = try #require(BookPagination(bookID: previous.id, pages: pages, progress: 0.1))
        _ = try await local.replace(previous, position: layout.position, status: .reading)
        reader.displayLibraryBook(previous, layout: layout)
        let main = MainViewModel()
        main.select(.friends)
        let library = AppDependencies().makeLibraryViewModel()
        let friends = FriendsRepository(client: client)
        let incoming = RecommendationRepository(client: client)
        let model = FriendsViewModel(
            search: SearchUsersUseCase(repository: friends), load: LoadInvitationsUseCase(repository: friends),
            send: SendInvitationUseCase(repository: friends), respond: RespondToInvitationUseCase(repository: friends),
            recommendations: LoadRecommendationsUseCase(repository: incoming),
            answer: RespondToRecommendationUseCase(repository: incoming),
            open: OpenLibraryBookUseCase(repository: repo, paginate: paginate)
        )
        model.reset(owner: session.user.id)
        await model.refresh()
        #expect(model.hasNotifications && model.incoming.isEmpty)
        let row = try #require(model.recommendations.first)
        await model.answer(row, action: action, reader: reader, main: main, library: library)
        #expect(!model.hasNotifications && model.error == nil)
        if scenario == "start" {
            #expect(main.selected == .book && reader.book?.id == personal)
            main.select(.friends)
            await model.refresh()
            await model.answer(row, action: action, reader: reader, main: main, library: library)
            #expect(main.selected == .book && downloads == 1)
        } else {
            #expect(reader.book?.id == previous.id && main.selected == .friends)
            #expect(reader.pagination?.position.currentPage == layout.position.currentPage)
            #expect(try await local.load()?.book.id == previous.id)
            if scenario == "conflict" { #expect(reads == 2) }
            if scenario == "downloadError" {
                #expect(model.recommendationError == "Не удалось загрузить книгу с сервера")
            } else {
                #expect(downloads == 0 && model.recommendationError == nil)
            }
        }
    }
}
