import Foundation
import SwiftUI
import Testing
@testable import SamePageApp

@MainActor
struct OtherProfileTests {
    @Test
    func publicLibraryAndRetry() async throws {
        let session = SessionStorageStub.sample()
        let sessions = SessionService(storage: SessionStorageStub(session), refresh: AuthRepository.refresh)
        let target = UUID()
        var offline = true
        var removed = false
        let bookID = UUID()
        var granted = false
        let client = APIClient(baseURL: "https://example.com", sessions: sessions) { request in
            if offline { throw URLError(.notConnectedToInternet) }
            let url = try #require(request.url)
            let json: String
            if request.httpMethod == "POST" {
                removed = true
                return (Data(#"{"error":{"code":"book_not_found","message":"Книга не найдена"}}"#.utf8),
                        try #require(HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil)))
            }
            if url.path == "/users/\(target)" {
                json = """
                {"user":{"id":"\(target)","username":"reader","full_name":"Иван","avatar_url":null},
                 "relationship":"friend","current_book":{"title":"Книга","author":"","progress":0.43}}
                """
            } else {
                #expect(url.path == "/users/\(target)/library")
                let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
                let status = try #require(query?.first { $0.name == "status" }?.value)
                let own = granted ? "\"\(bookID)\"" : "null"
                json = removed ? #"{"items":[],"total":0,"limit":100,"offset":0}"# : """
                {"items":[{"book_id":"\(bookID)","title":"Книга","author":"","language":"ru",
                "own_book_id":\(own),"is_published":false,
                "status":"\(status)","progress":0.43,"updated_at":"2026-01-01T10:00:00Z"}],"total":1,"limit":100,"offset":0}
                """
            }
            return (Data(json.utf8), try #require(HTTPURLResponse(
                url: url, statusCode: 200, httpVersion: nil, headerFields: nil
            )))
        }
        let repo = LibraryRepository(client: client, sessions: sessions, storage: BookTestStorage.repository().storage)
        let model = OtherProfileViewModel(
            remove: RemoveFriendUseCase(repository: FriendsRepository(client: client)),
            load: LoadOtherProfileUseCase(repository: FriendsRepository(client: client)),
            add: AddSharedBookUseCase(repository: repo),
            open: OpenLibraryBookUseCase(repository: repo, paginate: PaginateBookUseCase(service: PaginationServiceStub()))
        )
        await model.refresh(viewer: session.user.id, target: target)
        #expect(model.error != nil && model.profile == nil)
        offline = false
        await model.refresh(viewer: session.user.id, target: target)
        #expect(model.error == nil && model.sections.count == 3)
        #expect(model.profile?.currentBook?.percent == 43)
        #expect(model.sections[.reading]?.first?.percent == model.profile?.currentBook?.percent)
        let restricted = try #require(model.sections[.reading]?.first)
        #expect(!restricted.canTakeFromProfile)
        let dependencies = AppDependencies()
        let main = MainViewModel()
        let reader = dependencies.makeBookViewModel()
        let library = dependencies.makeLibraryViewModel()
        model.present(restricted)
        await model.take(.postponed, reader: reader, main: main, library: library)
        #expect(!removed)
        model.present(nil)
        granted = true
        await model.refresh(viewer: session.user.id, target: target)
        let available = try #require(model.sections[.reading]?.first)
        #expect(available.canTakeFromProfile)
        model.present(available)
        await model.take(.postponed, reader: reader, main: main, library: library)
        #expect(removed && model.sections[.reading]?.isEmpty == true)
        #expect(model.actionError == "Книга больше недоступна")
        model.reset()
        #expect(model.profile == nil && model.sections.isEmpty)
    }

    @Test
    func previews() {
        for view in [
            OtherProfileView.preview(nil), OtherProfileView.preview(nil, error: "Нет подключения к интернету."),
            OtherProfileView.preview(.friend), OtherProfileView.preview(.outgoing),
            OtherProfileView.preview(.incoming), OtherProfileView.preview(FriendProfile.Relationship.none)
        ] {
            #expect(ImageRenderer(content: view.frame(width: 350, height: 520)).cgImage != nil)
        }
    }
}

extension OtherProfileTests {
    @Test(arguments: [true, false])
    func takeSharedBook(_ fails: Bool) async throws {
        let session = SessionStorageStub.sample()
        let sessions = SessionService(storage: SessionStorageStub(session), refresh: AuthRepository.refresh)
        let local = BookTestStorage.repository()
        let owner = UUID(), personal = UUID()
        let user = PublicUser(id: owner, username: "test", fullName: "", avatarUrl: nil)
        let profile = FriendProfile(user: user, relationship: .friend, currentBook: .init(
            title: "Роман", author: "Автор", progress: 0.43
        ))
        var calls: [String] = []
        let client = APIClient(baseURL: "https://example.com", sessions: sessions) { request in
            let url = try #require(request.url)
            let method = try #require(request.httpMethod)
            calls.append(method)
            let http = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
            if method == "POST" {
                #expect(url.path.hasPrefix("/users/\(owner)/library/"))
                let body = try JSONDecoder().decode([String: String].self, from: try #require(request.httpBody))
                let status = try #require(body["status"])
                let json = """
                {"book_id":"\(personal)","title":"Роман","author":"","language":"ru","status":"\(status)",
                 "progress":0.5,"updated_at":"2026-01-01T10:00:00Z"}
                """
                return (Data(json.utf8), http)
            }
            if method == "GET" {
                #expect(url.path == "/books/\(personal)/content")
                if fails { throw URLError(.notConnectedToInternet) }
                let json = """
                {"book_id":"\(personal)","format_version":1,"chapters":[{"id":1,"title":"","text":"Текст"}]}
                """
                return (Data(json.utf8), http)
            }
            return (Data(), http)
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
        let model = OtherProfileViewModel(
            remove: RemoveFriendUseCase(repository: FriendsRepository(client: client)),
            load: LoadOtherProfileUseCase(repository: FriendsRepository(client: client)),
            add: AddSharedBookUseCase(repository: repo),
            open: OpenLibraryBookUseCase(repository: repo, paginate: paginate)
        )
        model.preview(profile, error: nil)
        let item = try #require(model.sections[.reading]?.first)
        model.present(item)
        model.present(nil)
        #expect(calls.isEmpty)
        model.present(item)
        await model.take(.reading, reader: reader, main: main, library: library)
        if fails {
            #expect(reader.book?.id == previous.id && main.selected == .friends)
            #expect(model.actionError == "Не удалось загрузить книгу с сервера")
            #expect(try await local.load()?.book.id == previous.id)
        } else {
            #expect(reader.book?.id == personal && main.selected == .book)
            #expect(reader.pagination?.position.currentPage == 4)
            main.select(.friends)
            model.present(item)
            await model.take(.postponed, reader: reader, main: main, library: library)
            #expect(model.feedback == "„Роман“ в разделе „Отложенное“")
            #expect(reader.book == nil && main.selected == .friends)
        }
    }
}

extension OtherProfileTests {
    @Test(arguments: [204, 404, 500])
    func removal(_ status: Int) async throws {
        let session = SessionStorageStub.sample()
        let sessions = SessionService(storage: SessionStorageStub(session), refresh: AuthRepository.refresh)
        let target = UUID()
        var deletes = 0
        var notifications = 0
        let client = APIClient(baseURL: "https://example.com", sessions: sessions) { request in
            let url = try #require(request.url)
            let json: String
            var code = 200
            if request.httpMethod == "DELETE" {
                #expect(url.path == "/friends/\(target)")
                deletes += 1
                code = status
                json = code == 404 ? #"{"error":{"code":"not_friends","message":"Пользователь не в друзьях"}}"# : ""
            } else if url.path == "/users/\(target)" {
                json = """
                {"user":{"id":"\(target)","username":"peer","full_name":"","avatar_url":null},
                 "relationship":"none","current_book":null}
                """
            } else {
                if url.path == "/friends/requests" { notifications += 1 }
                json = #"{"items":[],"total":0,"limit":100,"offset":0}"#
            }
            return (Data(json.utf8), try #require(HTTPURLResponse(
                url: url, statusCode: code, httpVersion: nil, headerFields: nil
            )))
        }
        let repo = FriendsRepository(client: client)
        let library = LibraryRepository(client: client, sessions: sessions, storage: BookTestStorage.repository().storage)
        let model = OtherProfileViewModel(
            remove: RemoveFriendUseCase(repository: repo), load: LoadOtherProfileUseCase(repository: repo),
            add: AddSharedBookUseCase(repository: library),
            open: OpenLibraryBookUseCase(repository: library, paginate: PaginateBookUseCase(service: PaginationServiceStub()))
        )
        let friends = FriendsViewModel(
            search: SearchUsersUseCase(repository: repo), load: LoadInvitationsUseCase(repository: repo),
            send: SendInvitationUseCase(repository: repo), respond: RespondToInvitationUseCase(repository: repo),
            recommendations: LoadRecommendationsUseCase(repository: RecommendationRepository(client: client)),
            answer: RespondToRecommendationUseCase(repository: RecommendationRepository(client: client)),
            open: OpenLibraryBookUseCase(
                repository: LibraryRepository(client: client, sessions: sessions, storage: BookTestStorage.repository().storage),
                paginate: PaginateBookUseCase(service: PaginationService())
            )
        )
        friends.reset(owner: session.user.id)
        let peer = PublicUser(id: target, username: "peer", fullName: "", avatarUrl: nil)
        model.preview(FriendProfile(user: peer, relationship: .friend, currentBook: nil), error: nil)
        await model.removeFriend(viewer: session.user.id, target: UUID(), friends: friends)
        #expect(deletes == 0)
        await model.removeFriend(viewer: session.user.id, target: target, friends: friends)
        #expect(deletes == 1 && !model.loading)
        if status == 500 {
            #expect(model.profile?.relationship == .friend && model.error != nil)
        } else {
            #expect(model.profile?.relationship == FriendProfile.Relationship.none && model.error == nil)
            #expect(notifications == 2 && friends.loaded && friends.accepted.isEmpty)
        }
    }
}
