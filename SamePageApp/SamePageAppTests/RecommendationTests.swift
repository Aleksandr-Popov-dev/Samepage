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
            RecommendationView.preview(loaded: false), RecommendationView.preview(sent: true),
            RecommendationView.preview(error: "Нет подключения к интернету.")
        ] {
            #expect(ImageRenderer(content: view.frame(width: 350, height: 360)).cgImage != nil)
        }
    }
}
