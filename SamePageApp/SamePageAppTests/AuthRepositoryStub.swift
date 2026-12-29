import Foundation
@testable import SamePageApp

@MainActor
final class AuthRepositoryStub: AuthRepositoryProtocol {
    var storedSession: AuthSession?
    var onChange: ((AuthSession?) -> Void)?

    func restoreSession(onChange: @escaping (AuthSession?) -> Void) async throws -> AuthSession? {
        self.onChange = onChange
        return storedSession
    }

    func refreshProfile() async throws {
        try await onRequest()
        onChange?(storedSession)
    }

    func saveProfile(user: UserMe, name: String, avatar: Data?) async throws {
        try await onRequest()
    }

    func logout() async throws {
        storedSession = nil
        onChange?(nil)
        try await onRequest()
    }

    var calls = 0
    var account = ""
    var username: String?
    var password = ""
    var onRequest: () async throws -> Void = {}

    func login(login: String, password: String) async throws -> AuthSession {
        try await request(login, nil, password)
    }

    func register(email: String, username: String, password: String) async throws -> AuthSession {
        try await request(email, username, password)
    }

    private func request(_ account: String, _ username: String?, _ password: String) async throws -> AuthSession {
        calls += 1
        self.account = account
        self.username = username
        self.password = password
        try await onRequest()
        return AuthSession(
            user: UserMe(
                id: UUID(), username: username ?? "reader", email: "reader@example.com",
                fullName: "", avatarURL: nil
            ),
            accessToken: UUID().uuidString,
            refreshToken: UUID().uuidString,
            expiresIn: 900
        )
    }
}
