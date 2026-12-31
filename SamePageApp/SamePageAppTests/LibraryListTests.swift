import Foundation
import SwiftUI
import Testing
@testable import SamePageApp

@MainActor
struct LibraryListTests {
    @Test
    func sectionsAndRefresh() async throws {
        let sessions = SessionService(storage: SessionStorageStub(SessionStorageStub.sample()), refresh: AuthRepository.refresh)
        var requests: [String] = []
        var fail = false
        let client = APIClient(baseURL: "https://example.com", sessions: sessions) { request in
            let url = try #require(request.url)
            let query = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
            let values = Dictionary(uniqueKeysWithValues: query.map { ($0.name, $0.value ?? "") })
            #expect(request.httpMethod == "GET" && url.path == "/me/library")
            #expect(values["limit"] == "100")
            let status = try #require(values["status"])
            let offset = try #require(Int(values["offset"] ?? ""))
            requests.append("\(status)-\(offset)")
            if fail { throw URLError(.notConnectedToInternet) }
            let total = status == "reading" ? 101 : 0
            let items = (offset..<min(offset + 100, total)).map { i in
                """
                {"book_id":"\(UUID())","title":"\(i)","author":"","language":"ru",
                "status":"reading","progress":0.426,"source_url":"https://example.org/book","attribution":"Источник","updated_at":"2026-01-01T10:00:00Z"}
                """
            }.joined(separator: ",")
            let json = #"{"items":[\#(items)],"offset":\#(offset),"limit":100,"total":\#(total)}"#
            let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
            return (Data(json.utf8), response)
        }
        let repo = LibraryRepository(client: client, sessions: sessions, storage: BookTestStorage.repository().storage)
        let model = LibraryViewModel(
            load: LoadLibraryUseCase(repository: repo),
            open: OpenLibraryBookUseCase(repository: repo, paginate: PaginateBookUseCase(service: PaginationService())),
            change: ChangeLibraryStatusUseCase(repository: repo),
            remove: DeleteLibraryBookUseCase(repository: repo)
        )
        model.setVisible(true)
        await model.task?.value
        #expect(requests == ["reading-0", "reading-100", "finished-0", "postponed-0"])
        let original = model.items
        #expect(original.first?.source?.absoluteString == "https://example.org/book")
        #expect(original.first?.attribution == "Источник")
        #expect(original.count == 101 && original.last?.percent == 43)
        model.select(.postponed)
        #expect(model.items.isEmpty && requests.count == 4)
        model.select(.reading)
        model.setVisible(false)
        model.invalidate()
        #expect(requests.count == 4)
        fail = true
        model.setVisible(true)
        await model.task?.value
        #expect(model.error != nil && model.items == original)
        fail = false
        model.invalidate()
        await model.task?.value
        #expect(model.error == nil && requests.count == 9)
        model.setVisible(false)
        model.reset()
        #expect(model.hasLoaded == false)
    }

    @Test
    func previews() {
        for view in [
            LibraryView.preview(loading: true), LibraryView.preview(loaded: true, empty: true),
            LibraryView.preview(loaded: true), LibraryView.preview(loaded: true, loading: true),
            LibraryView.preview(error: "Нет подключения к интернету.")
        ] {
            #expect(ImageRenderer(content: view.frame(width: 350, height: 320)).cgImage != nil)
        }
    }
}
