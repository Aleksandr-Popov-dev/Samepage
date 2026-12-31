import SwiftUI
import Testing
@testable import SamePageApp

@MainActor
struct CatalogTests {
    private let session = SessionStorageStub.sample()

    private func repository(
        _ respond: @escaping (URLRequest) async throws -> String
    ) -> CatalogRepository {
        let sessions = SessionService(storage: SessionStorageStub(session), refresh: AuthRepository.refresh)
        return CatalogRepository(client: APIClient(baseURL: "https://example.org/api/v1", sessions: sessions) { request in
            let url = try #require(request.url)
            let json = try await respond(request)
            let response = try #require(HTTPURLResponse(
                url: url, statusCode: 200, httpVersion: nil, headerFields: nil
            ))
            return (Data(json.utf8), response)
        })
    }

    @Test
    func searchAndRefresh() async throws {
        let id = UUID()
        let item = #"{"book_id":"\#(id)","title":"Метель","author":"Пушкин","is_published":true}"#
        var offline = false
        var pages = [Int]()
        let repo = repository { request in
            if offline { throw URLError(.notConnectedToInternet) }
            let url = try #require(request.url)
            if url.path.hasSuffix("/feeds") {
                return #"{"favorite_authors":[\#(item)],"friends_reading":[]}"#
            }
            let query = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
            #expect(query.contains(URLQueryItem(name: "limit", value: "20")))
            let offset = try #require(query.first { $0.name == "offset" }?.value.flatMap(Int.init))
            pages.append(offset)
            if query.contains(URLQueryItem(name: "q", value: "нет")) {
                try? await Task.sleep(for: .milliseconds(100))
                return #"{"items":[],"limit":20,"offset":0,"total":0}"#
            }
            #expect(query.contains(URLQueryItem(name: "q", value: "Пушкин")))
            let row = offset == 0 ? item : item.replacingOccurrences(of: id.uuidString, with: UUID().uuidString)
            return #"{"items":[\#(row)],"limit":20,"offset":\#(offset),"total":2}"#
        }
        let model = CatalogViewModel(load: .init(repository: repo), search: .init(repository: repo))
        model.refresh(user: session.user.id)
        await model.feedTask?.value
        #expect(model.feeds.favoriteAuthors.first?.id == id)
        model.setQuery("нет")
        let old = model.searchTask
        await Task.yield()
        model.setQuery(" Пушкин ")
        #expect(model.searching)
        await model.searchTask?.value
        await old?.value
        #expect(model.matches.first?.id == id && model.hasMore)
        model.nextPage()
        await model.searchTask?.value
        #expect(model.matches.count == 2 && !model.hasMore)
        #expect(pages.suffix(2) == [0, 1])
        offline = true
        model.refresh(user: session.user.id)
        await model.searchTask?.value
        await model.feedTask?.value
        #expect(model.error == "Нет подключения к интернету." && model.matches.count == 2)
        model.setQuery("  ")
        #expect(model.showsFeeds && !model.feeds.isEmpty)
        offline = false
        model.retry()
        await model.feedTask?.value
        #expect(model.error == nil)
        model.setQuery("нет")
        await model.searchTask?.value
        #expect(model.matches.isEmpty && !model.searching && model.error == nil)
        model.reset()
        #expect(model.query.isEmpty && model.feeds.isEmpty)
    }

    #if DEBUG
    @Test
    func rendersCatalog() {
        for query in ["", "А"] {
            for state in 0...3 {
                let view = CatalogView.preview(
                    query: query, empty: state == 1 || state == 2, loading: state == 2,
                    error: state == 3 ? "Нет подключения к интернету." : nil
                ).frame(width: 393, height: 852)
                #expect(ImageRenderer(content: view).cgImage != nil)
            }
        }
    }
    #endif
}
