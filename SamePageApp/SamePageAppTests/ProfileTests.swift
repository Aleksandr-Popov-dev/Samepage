import Foundation
import SwiftUI
import Testing
@testable import SamePageApp

@MainActor
struct ProfileTests {
    private func model(_ repo: AuthRepository) -> AuthViewModel {
        AuthViewModel(
            restore: RestoreSessionUseCase(repository: repo),
            login: LoginUseCase(repository: repo),
            register: RegisterUseCase(repository: repo),
            refresh: RefreshProfileUseCase(repository: repo),
            logout: LogoutUseCase(repository: repo),
            saveProfile: SaveProfileUseCase(repository: repo)
        )
    }

    private func response(_ request: URLRequest, id: UUID) throws -> (Data, URLResponse) {
        let url = try #require(request.url)
        let http = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
        let json = """
        {"id":"\(id)","username":"reader","email":"a@example.org","full_name":"Анна Петрова","avatar_url":null}
        """
        return (Data(json.utf8), http)
    }

    @Test
    func reloadAndOfflineLogout() async throws {
        let service = UUID().uuidString
        let storage = KeychainSessionStorage(service: service)
        let original = SessionStorageStub.sample()
        try await storage.save(original)
        let sessions = SessionService(storage: storage, refresh: AuthRepository.refresh)
        var calls: [String] = []
        let client = APIClient(baseURL: "https://example.com/api/v1", sessions: sessions) { request in
            calls.append(try #require(request.url?.path))
            if request.httpMethod == "GET" {
                #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer " + original.accessToken)
                return try response(request, id: original.user.id)
            }
            #expect(try await storage.load() == nil)
            #expect(sessions.activeUserID == nil)
            #expect(request.httpMethod == "POST")
            #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
            let data = try #require(request.httpBody)
            let json = try JSONDecoder().decode([String: String].self, from: data)
            #expect(json == ["refresh_token": original.refreshToken])
            throw URLError(.notConnectedToInternet)
        }
        let auth = model(AuthRepository(client: client, sessions: sessions))
        await auth.restoreSession()
        #expect(auth.session == original)
        await auth.refreshProfile()
        let current = try #require(auth.session)
        #expect(current.user.initials == "АП")
        #expect(current.user.avatarURL == nil)
        #expect(current.expiresAt == original.expiresAt && current.refreshToken == original.refreshToken)
        #expect(try await KeychainSessionStorage(service: service).load() == current)
        await auth.signOut()
        #expect(auth.session == nil && auth.sessionExpired == false)
        #expect(auth.account.isEmpty && auth.password.isEmpty && auth.isRegistering == false)
        #expect(calls == ["/api/v1/users/me", "/api/v1/auth/logout"])
    }

    @Test
    func ignoresOldUserResponse() async throws {
        let old = SessionStorageStub.sample()
        let next = SessionStorageStub.sample()
        let storage = SessionStorageStub(old)
        let sessions = SessionService(storage: storage, refresh: AuthRepository.refresh)
        let client = APIClient(baseURL: "https://example.com", sessions: sessions) { request in
            try await sessions.signIn(next)
            return try response(request, id: old.user.id)
        }
        let auth = model(AuthRepository(client: client, sessions: sessions))
        await auth.restoreSession()
        await auth.refreshProfile()
        #expect(auth.session == next)
        #expect(await storage.load() == next)
    }

    @Test
    func initialsWithoutNameAndHeader() {
        let user = UserMe(id: UUID(), username: "reader", email: "r@example.org", fullName: "", avatarURL: nil)
        #expect(user.initials == "R")
        let view = ProfileHeaderView(user: user, edit: {}).frame(width: 350, height: 110)
        #expect(ImageRenderer(content: view).cgImage != nil)
    }
}
