import Foundation
import Testing
@testable import SamePageApp

@MainActor
struct SessionTests {
    private let base = "https://example.com/api/v1"
    private let resource = APIRequest(method: .get, path: "protected")
    private let refresh = "/api/v1/auth/refresh"

    private func response(_ request: URLRequest, status: Int = 200, json: String = "{}") throws -> (Data, URLResponse) {
        let url = try #require(request.url)
        let http = try #require(HTTPURLResponse(
            url: url, statusCode: status, httpVersion: nil, headerFields: nil
        ))
        return (Data(json.utf8), http)
    }

    private func rotated(_ request: URLRequest, old: AuthSession, access: String) throws -> (Data, URLResponse) {
        #expect(request.url?.path == refresh)
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        let body = try #require(request.httpBody)
        let sent = try JSONDecoder().decode([String: String].self, from: body)
        #expect(sent == ["refresh_token": old.refreshToken])
        return try response(request, json: """
        {"access_token":"\(access)","refresh_token":"\(UUID())","token_type":"bearer","expires_in":900,
         "user":{"id":"\(old.user.id)","username":"reader","email":"reader@example.com","full_name":"Иван","avatar_url":null}}
        """)
    }

    @Test
    func parallelRequestsRefreshBeforeSending() async throws {
        let original = SessionStorageStub.sample(expired: true)
        let storage = SessionStorageStub(original)
        let sessions = SessionService(storage: storage, refresh: AuthRepository.refresh)
        let access = UUID().uuidString
        var refreshCount = 0
        var authorized = 0
        let client = APIClient(baseURL: base, sessions: sessions) { request in
            if request.url?.path == refresh {
                refreshCount += 1
                await Task.yield()
                return try rotated(request, old: original, access: access)
            }
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer " + access)
            authorized += 1
            return try response(request)
        }
        let requests = (0..<12).map { _ in Task { try await client.send(resource) } }
        for request in requests { try await request.value }
        #expect(authorized == 12)
        #expect(refreshCount == 1)
        let saved = try #require(await storage.load())
        #expect(saved.accessToken == access)
        #expect(saved.refreshToken != original.refreshToken)
        #expect(saved.expiresAt > .now)
        #expect(saved.user.id == original.user.id)
    }

    @Test
    func retriesOnlyOnceFor401AndIgnoresLateRejection() async throws {
        let original = SessionStorageStub.sample()
        let storage = SessionStorageStub(original)
        let sessions = SessionService(storage: storage, refresh: AuthRepository.refresh)
        let access = UUID().uuidString
        var requests: [URLRequest] = []
        let client = APIClient(baseURL: base, sessions: sessions) { request in
            requests.append(request)
            if request.url?.path == refresh {
                return try rotated(request, old: original, access: access)
            }
            return try response(request, status: 401, json: """
            {"error":{"code":"invalid_token","message":"Недействительный токен"}}
            """)
        }
        let expected = APIError.server(status: 401, code: "invalid_token", message: "Недействительный токен")
        await #expect(throws: expected) {
            try await client.send(APIRequest(method: .put, path: "protected", body: ["page": 42]))
        }
        let current = try await sessions.authorize(using: client, rejected: original)
        #expect(current.accessToken == access)
        #expect(requests.count == 3)
        let first = try #require(requests.first)
        let last = try #require(requests.last)
        #expect(first.value(forHTTPHeaderField: "Authorization") == "Bearer " + original.accessToken)
        #expect(last.value(forHTTPHeaderField: "Authorization") == "Bearer " + access)
        #expect(first.httpBody == last.httpBody)
        #expect(first.url == last.url)
        #expect(first.httpMethod == last.httpMethod)
        #expect(await storage.load() == current)
    }

    @Test
    func transientFailuresDoNotDeleteSessionOrBlockRetry() async throws {
        let original = SessionStorageStub.sample(expired: true)
        let storage = SessionStorageStub(original)
        let sessions = SessionService(storage: storage, refresh: AuthRepository.refresh)
        var attempt = 0
        let client = APIClient(baseURL: base, sessions: sessions) { request in
            guard request.url?.path == refresh else { return try response(request) }
            attempt += 1
            switch attempt {
            case 1: throw URLError(.notConnectedToInternet)
            case 2: throw URLError(.timedOut)
            case 3: return try response(request, status: 503)
            case 4: return try response(request, status: 401, json: """
                {"error":{"code":"invalid_token","message":"Недействительный токен"}}
                """)
            default: return try rotated(request, old: original, access: UUID().uuidString)
            }
        }
        for _ in 1...4 {
            await #expect(throws: APIError.self) { try await client.send(resource) }
            #expect(await storage.load() == original)
        }
        try await client.send(resource)
        #expect(attempt == 5)
    }

    @Test
    func invalidRefreshFromBackgroundRequestReturnsToLogin() async throws {
        let original = SessionStorageStub.sample(expired: true)
        let storage = SessionStorageStub(original)
        let sessions = SessionService(storage: storage, refresh: AuthRepository.refresh)
        var calls = 0
        let client = APIClient(baseURL: base, sessions: sessions) { request in
            calls += 1
            #expect(request.url?.path == refresh)
            return try response(request, status: 401, json: """
            {"error":{"code":"invalid_refresh_token","message":"Сессия истекла, войдите снова"}}
            """)
        }
        let repository = AuthRepository(client: client, sessions: sessions)
        let model = AuthViewModel(
            restore: RestoreSessionUseCase(repository: repository),
            login: LoginUseCase(repository: repository),
            register: RegisterUseCase(repository: repository),
            refresh: RefreshProfileUseCase(repository: repository),
            logout: LogoutUseCase(repository: repository),
            saveProfile: SaveProfileUseCase(repository: repository)
        )
        await model.restoreSession()
        #expect(model.session == original)
        #expect(calls == 0)
        await #expect(throws: APIError.self) { try await client.send(resource) }
        #expect(calls == 1)
        #expect(model.session == nil)
        #expect(model.sessionExpired)
        #expect(await storage.load() == nil)
        await #expect(throws: AuthError.missingCredentials) { try await client.send(resource) }
        #expect(calls == 1)
    }

    @Test
    func staleRefreshCannotReplaceAnotherAccount() async throws {
        let original = SessionStorageStub.sample(expired: true)
        let next = SessionStorageStub.sample()
        let storage = SessionStorageStub(original)
        let sessions = SessionService(storage: storage, refresh: AuthRepository.refresh)
        let client = APIClient(baseURL: base, sessions: sessions) { request in
            try await sessions.signIn(next)
            return try rotated(request, old: original, access: UUID().uuidString)
        }
        await #expect(throws: CancellationError.self) { try await client.send(resource) }
        #expect(await storage.load() == next)
    }
}
