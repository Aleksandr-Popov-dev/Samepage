import Foundation
import SwiftUI
import Testing
@testable import SamePageApp

@MainActor
struct FriendsTests {
    @Test
    func requestsAndAccountChange() async throws {
        let session = SessionStorageStub.sample()
        let owner = session.user.id
        let sessions = SessionService(storage: SessionStorageStub(session), refresh: AuthRepository.refresh)
        let first = UUID(), second = UUID(), invitation = UUID()
        let peer = #"{"id":"\#(first)","username":"peer","full_name":"Иван","avatar_url":null}"#
        let me = #"{"id":"\#(owner)","username":"me","full_name":"","avatar_url":null}"#
        let row = #"{"id":"\#(invitation)","sender":\#(peer),"receiver":\#(me),"status":"pending"}"#
        var waiting = true
        var outgoing = false
        var accepted = false
        var fail = false
        var reads = 0
        var pages = 0
        let client = APIClient(baseURL: "http://127.0.0.1:8000/api/v1", sessions: sessions) { request in
            reads += 1
            if fail { throw URLError(.notConnectedToInternet) }
            let url = try #require(request.url)
            var status = 200
            let json: String
            if url.path == "/api/v1/friends" {
                json = accepted ? #"{"items":[{"user":\#(peer)}],"total":1}"# : #"{"items":[],"total":0}"#
            } else if url.path.hasSuffix("/reject") {
                waiting = false
                status = 409
                json = #"{"error":{"code":"friend_request_already_handled","message":"Запрос уже обработан"}}"#
            } else if request.httpMethod == "POST" {
                #expect(url.path == "/api/v1/friends/requests")
                waiting = false
                accepted = true
                json = row.replacingOccurrences(of: "pending", with: "accepted")
            } else if url.query?.contains("direction=incoming") == true && waiting {
                pages += 1
                let item = url.query?.contains("offset=1") == true
                    ? row.replacingOccurrences(of: invitation.uuidString, with: second.uuidString) : row
                json = #"{"items":[\#(item)],"total":2}"#
            } else if outgoing && url.query?.contains("direction=outgoing") == true {
                json = #"{"items":[{"id":"\#(invitation)","sender":\#(me),"receiver":\#(peer),"status":"pending"}],"total":1}"#
            } else {
                json = #"{"items":[],"total":0}"#
            }
            let response = try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil))
            return (Data(json.utf8), response)
        }
        let repo = FriendsRepository(client: client)
        let model = FriendsViewModel(
            search: SearchUsersUseCase(repository: repo),
            load: LoadInvitationsUseCase(repository: repo),
            send: SendInvitationUseCase(repository: repo),
            respond: RespondToInvitationUseCase(repository: repo),
            recommendations: LoadRecommendationsUseCase(repository: RecommendationRepository(client: client)),
            answer: RespondToRecommendationUseCase(repository: RecommendationRepository(client: client)),
            open: OpenLibraryBookUseCase(
                repository: LibraryRepository(client: client, sessions: sessions, storage: BookTestStorage.repository().storage),
                paginate: PaginateBookUseCase(service: PaginationService())
            )
        )
        model.reset(owner: owner)
        await model.refresh()
        #expect(model.users.isEmpty)
        #expect(model.hasNotifications && model.incoming.count == 2 && pages == 2)
        let request = try #require(model.incoming.first)
        await model.answer(request, accept: false)
        #expect(model.incoming.isEmpty && model.error == nil)
        outgoing = true
        await model.refresh()
        let user = request.sender
        #expect(model.sent(to: user) && model.hasNotifications == false)
        outgoing = false
        waiting = true
        await model.refresh()
        await model.invite(user)
        #expect(model.friends.contains(first) && model.hasNotifications == false)
        fail = true
        await model.refresh()
        #expect(model.error != nil && model.friends.contains(first))
        fail = false
        accepted = false
        outgoing = true
        let observation = Task { await model.observe(interval: .milliseconds(15)) }
        try await waitUntil { model.sent(to: user) && model.friends.isEmpty }
        outgoing = false
        try await waitUntil { model.outgoing.isEmpty }
        #expect(model.friends.isEmpty)
        waiting = true
        try await waitUntil { model.hasNotifications }
        accepted = true
        try await waitUntil { model.friends.contains(first) && model.incoming.isEmpty }
        observation.cancel()
        await observation.value
        let count = reads
        try await Task.sleep(for: .milliseconds(40))
        #expect(reads == count)
        model.reset(owner: UUID())
        #expect(model.users.isEmpty && model.friends.isEmpty && model.loaded == false)
        await #expect(throws: CancellationError.self) {
            try await repo.pending(owner: UUID(), incoming: true)
        }
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<100 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }

    @Test
    func previews() {
        for empty in [true, false] {
            let view = FriendsView.previewContent(false, empty: empty, query: "а")
            #expect(ImageRenderer(content: view.frame(width: 350, height: 360)).cgImage != nil)
        }
        for notifications in [true, false] {
            for view in [
                FriendsView.previewContent(notifications), FriendsView.previewContent(notifications, loading: true),
                FriendsView.previewContent(notifications, empty: true),
                FriendsView.previewContent(notifications, error: "Нет подключения к интернету.")
            ] {
                #expect(ImageRenderer(content: view.frame(width: 350, height: 360)).cgImage != nil)
            }
        }
    }
}

extension FriendsTests {
    @Test
    func searchAndRetry() async throws {
        let session = SessionStorageStub.sample()
        let sessions = SessionService(storage: SessionStorageStub(session), refresh: AuthRepository.refresh)
        let id = UUID()
        var terms: [String] = []
        var delayed: CheckedContinuation<Void, Never>?
        var offline = true
        let client = APIClient(baseURL: "https://example.com", sessions: sessions) { request in
            let url = try #require(request.url)
            let parts = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
            let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
            let empty = Data(#"{"items":[],"total":0}"#.utf8)
            guard url.path == "/users/search" else { return (empty, response) }
            let term = try #require(parts.queryItems?.first(where: { $0.name == "q" })?.value)
            terms.append(term)
            if term == "ab" {
                await withCheckedContinuation { delayed = $0 }
                return (empty, response)
            }
            if term == "absent" { return (empty, response) }
            if term == "retry" && offline { throw URLError(.notConnectedToInternet) }
            let json = """
            {"items":[{"user":{"id":"\(id)","username":"abc","full_name":"Иван","avatar_url":null},
            "relationship":"friend","current_book":{"title":"Книга","author":"Автор","progress":0.426}}],"total":1}
            """
            return (Data(json.utf8), response)
        }
        let repo = FriendsRepository(client: client)
        let model = FriendsViewModel(
            search: SearchUsersUseCase(repository: repo), load: LoadInvitationsUseCase(repository: repo),
            send: SendInvitationUseCase(repository: repo), respond: RespondToInvitationUseCase(repository: repo),
            recommendations: LoadRecommendationsUseCase(repository: RecommendationRepository(client: client)),
            answer: RespondToRecommendationUseCase(repository: RecommendationRepository(client: client)),
            open: OpenLibraryBookUseCase(
                repository: LibraryRepository(client: client, sessions: sessions, storage: BookTestStorage.repository().storage),
                paginate: PaginateBookUseCase(service: PaginationService())
            )
        )
        model.reset(owner: session.user.id)
        model.setQuery(" @ ")
        #expect(!model.hasQuery && terms.isEmpty)
        model.setQuery("ab")
        let old = model.searchTask
        try await waitUntil { delayed != nil }
        model.setQuery("a")
        await model.searchTask?.value
        delayed?.resume()
        await old?.value
        #expect(terms == ["ab", "a"])
        #expect(model.users.first?.currentBook?.percent == 43)
        model.setQuery("absent")
        await model.searchTask?.value
        #expect(model.users.isEmpty && model.searchError == nil)
        model.setQuery("retry")
        await model.searchTask?.value
        #expect(model.searchError != nil)
        offline = false
        await model.refresh()
        #expect(model.users.first?.id == id && model.searchError == nil)
        model.setQuery("")
        #expect(!model.hasQuery && model.users.isEmpty && model.matches.isEmpty)
    }
}
