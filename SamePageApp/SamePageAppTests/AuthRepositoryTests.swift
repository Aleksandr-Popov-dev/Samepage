import Foundation
import Testing
@testable import SamePageApp

@MainActor
struct AuthRepositoryTests {
    private let base = "https://example.com/api/v1"

    private let storage = SessionStorageStub()

    @Test
    func bothRequestsUseContractAndDecodeUserAndTokens() async throws {
        let id = UUID()
        let password = UUID().uuidString
        let access = UUID().uuidString
        let refresh = UUID().uuidString
        let email = "Reader@example.com"
        for registering in [true, false] {
            let sessions = SessionService(storage: storage, refresh: AuthRepository.refresh)
            let client = APIClient(baseURL: base, sessions: sessions) { request in
                let url = try #require(request.url)
                let path = registering ? "register" : "login"
                #expect(url.absoluteString == "\(base)/auth/\(path)")
                #expect(request.httpMethod == "POST")
                #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
                #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
                let body = try #require(request.httpBody)
                let fields = try JSONDecoder().decode([String: String].self, from: body)
                let expected = registering
                    ? ["email": email, "username": "Reader", "password": password]
                    : ["login": email, "password": password]
                #expect(fields == expected)
                let json = """
                {"user":{"id":"\(id)","email":"\(email)","username":"Reader","full_name":"","avatar_url":null},
                 "access_token":"\(access)","refresh_token":"\(refresh)","token_type":"bearer","expires_in":900}
                """
                let response = try #require(HTTPURLResponse(
                    url: url, statusCode: registering ? 201 : 200, httpVersion: nil, headerFields: nil
                ))
                return (Data(json.utf8), response)
            }
            let repository = AuthRepository(client: client, sessions: sessions)
            let session = if registering {
                try await repository.register(email: email, username: "Reader", password: password)
            } else {
                try await repository.login(login: email, password: password)
            }
            #expect(session.user == UserMe(id: id, username: "Reader", email: email, fullName: "", avatarURL: nil))
            #expect(await storage.load() == session)
            #expect(session.expiresIn == 900)
            #expect(session.accessToken == access)
            #expect(session.refreshToken == refresh)
        }
    }

    @Test
    func preservesServerStatusCodeAndMessage() async {
        let cases = [
            (401, "invalid_credentials", "Неверный логин или пароль"),
            (409, "username_taken", "Этот username уже занят"),
            (422, "validation_error", "Некорректные данные запроса"),
        ]
        for (status, code, message) in cases {
            let expected = APIError.server(status: status, code: code, message: message)
            let sessions = SessionService(storage: storage, refresh: AuthRepository.refresh)
            let client = APIClient(baseURL: base, sessions: sessions) { request in
                let url = try #require(request.url)
                let response = try #require(HTTPURLResponse(
                    url: url, statusCode: status, httpVersion: nil, headerFields: nil
                ))
                let json = """
                {"error":{"code":"\(code)","message":"\(message)"}}
                """
                return (Data(json.utf8), response)
            }
            let repository = AuthRepository(client: client, sessions: sessions)
            await #expect(throws: expected) {
                try await repository.login(login: "reader", password: UUID().uuidString)
            }
        }
    }

    @Test
    func distinguishesOfflineFromTimeout() async {
        for code in [URLError.Code.notConnectedToInternet, .timedOut, .cannotConnectToHost] {
            let sessions = SessionService(storage: storage, refresh: AuthRepository.refresh)
            let client = APIClient(baseURL: base, sessions: sessions) { _ in throw URLError(code) }
            let repository = AuthRepository(client: client, sessions: sessions)
            let error: APIError = code == .notConnectedToInternet ? .offline : .unavailable
            await #expect(throws: error) {
                try await repository.login(login: "reader", password: UUID().uuidString)
            }
        }
    }
}
