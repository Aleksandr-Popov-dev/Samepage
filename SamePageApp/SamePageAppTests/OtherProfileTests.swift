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
        let client = APIClient(baseURL: "https://example.com", sessions: sessions) { request in
            if offline { throw URLError(.notConnectedToInternet) }
            let url = try #require(request.url)
            let json: String
            if url.path == "/users/\(target)" {
                json = """
                {"user":{"id":"\(target)","username":"reader","full_name":"Иван","avatar_url":null},
                 "relationship":"friend","current_book":{"title":"Книга","author":"","progress":0.43}}
                """
            } else {
                #expect(url.path == "/users/\(target)/library")
                let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
                let status = try #require(query?.first { $0.name == "status" }?.value)
                json = """
                {"items":[{"book_id":"\(UUID())","title":"Книга","author":"","language":"ru",
                "status":"\(status)","progress":0.43,"updated_at":"2026-01-01T10:00:00Z"}],"total":1,"limit":100,"offset":0}
                """
            }
            return (Data(json.utf8), try #require(HTTPURLResponse(
                url: url, statusCode: 200, httpVersion: nil, headerFields: nil
            )))
        }
        let model = OtherProfileViewModel(load: LoadOtherProfileUseCase(repository: FriendsRepository(client: client)))
        await model.refresh(viewer: session.user.id, target: target)
        #expect(model.error != nil && model.profile == nil)
        offline = false
        await model.refresh(viewer: session.user.id, target: target)
        #expect(model.error == nil && model.sections.count == 3)
        #expect(model.profile?.currentBook?.percent == 43)
        #expect(model.sections[.reading]?.first?.percent == model.profile?.currentBook?.percent)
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
