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
            if url.path == "/local/users" {
                json = "[\(me),\(peer)]"
            } else if url.path == "/api/v1/friends" {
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
            load: LoadInvitationsUseCase(repository: repo),
            send: SendInvitationUseCase(repository: repo),
            respond: RespondToInvitationUseCase(repository: repo)
        )
        model.reset(owner: owner)
        await model.refresh()
        #expect(model.users.map(\.id) == [first])
        #expect(model.hasNotifications && model.incoming.count == 2 && pages == 2)
        let request = try #require(model.incoming.first)
        await model.answer(request, accept: false)
        #expect(model.incoming.isEmpty && model.error == nil)
        outgoing = true
        await model.refresh()
        let user = try #require(model.users.first)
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
        for notifications in [true, false] {
            for view in [
                FriendsView.preview(notifications), FriendsView.preview(notifications, loading: true),
                FriendsView.preview(notifications, empty: true),
                FriendsView.preview(notifications, error: "Нет подключения к интернету.")
            ] {
                #expect(ImageRenderer(content: view.frame(width: 350, height: 360)).cgImage != nil)
            }
        }
    }
}
