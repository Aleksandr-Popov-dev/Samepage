import Foundation
import Testing
@testable import SamePageApp

@MainActor
struct APIClientTests {
    private let base = "https://example.com/api/v1"

    private let sessions = SessionService(
        storage: SessionStorageStub(SessionStorageStub.sample()), refresh: AuthRepository.refresh
    )

    @Test
    func buildsEachRequestIndependently() async throws {
        var requests: [URLRequest] = []
        let client = APIClient(baseURL: base, sessions: sessions) { request in
            requests.append(request)
            let url = try #require(request.url)
            let empty = request.httpMethod == "DELETE"
            let response = try #require(HTTPURLResponse(
                url: url, statusCode: empty ? 204 : 200, httpVersion: nil, headerFields: nil
            ))
            return (empty ? Data() : Data("[1,2]".utf8), response)
        }

        let query = [URLQueryItem(name: "q", value: "А & Б"), URLQueryItem(name: "limit", value: "2")]
        let search = APIRequest(method: .get, path: "items", query: query, headers: ["X-Test": "search"])
        let items = try await client.send(search, as: [Int].self)
        #expect(items == [1, 2])
        for method in [HTTPMethod.post, .put, .patch] {
            let update = APIRequest(method: method, path: "items/1", body: ["count": 3])
            _ = try await client.send(update, as: [Int].self)
        }
        try await client.send(APIRequest(method: .delete, path: "items/1", expectedStatuses: [204]))

        #expect(requests.compactMap(\.httpMethod) == ["GET", "POST", "PUT", "PATCH", "DELETE"])
        let first = try #require(requests.first)
        let url = try #require(first.url)
        #expect(url.path == "/api/v1/items")
        #expect(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems == query)
        #expect(first.value(forHTTPHeaderField: "X-Test") == "search")
        #expect(first.httpBody == nil)
        for request in requests.dropFirst() {
            #expect(request.url?.absoluteString == "\(base)/items/1")
            #expect(request.value(forHTTPHeaderField: "X-Test") == nil)
            if request.httpMethod == "DELETE" {
                #expect(request.httpBody == nil)
                #expect(request.value(forHTTPHeaderField: "Content-Type") == nil)
            } else {
                #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
                let body = try #require(request.httpBody)
                #expect(try JSONDecoder().decode([String: Int].self, from: body) == ["count": 3])
            }
        }
    }

    @Test
    func rejectsUnexpectedStatusAndUnreadableResponses() async {
        for status in [200, 201, 503] {
            let client = APIClient(baseURL: base, sessions: sessions) { request in
                let url = try #require(request.url)
                let response = try #require(HTTPURLResponse(
                    url: url, statusCode: status, httpVersion: nil, headerFields: nil
                ))
                return (Data((status == 201 ? "[1]" : "{").utf8), response)
            }
            let expected: APIError = status == 503 ? .unavailable : .invalidResponse
            await #expect(throws: expected) {
                try await client.send(APIRequest(method: .get, path: "items"), as: [Int].self)
            }
        }
    }
}
