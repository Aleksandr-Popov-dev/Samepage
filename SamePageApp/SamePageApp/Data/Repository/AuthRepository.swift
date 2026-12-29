import Foundation

struct AuthRepository: AuthRepositoryProtocol {
    let client: APIClient
    let sessions: SessionService

    func restoreSession(onChange: @escaping (AuthSession?) -> Void) async throws -> AuthSession? {
        try await sessions.restore(onChange: onChange)
    }

    static func refresh(using client: APIClient, token: String) async throws -> AuthSession {
        let request = APIRequest(method: .post, path: "auth/refresh", body: ["refresh_token": token])
        return try await fetchSession(request, using: client)
    }

    func login(login: String, password: String) async throws -> AuthSession {
        let request = APIRequest(
            method: .post, path: "auth/login", body: ["login": login, "password": password]
        )
        return try await authenticate(request)
    }

    func register(email: String, username: String, password: String) async throws -> AuthSession {
        let request = APIRequest(
            method: .post, path: "auth/register",
            body: ["email": email, "username": username, "password": password],
            expectedStatuses: [201]
        )
        return try await authenticate(request)
    }

    private func authenticate(_ request: APIRequest) async throws -> AuthSession {
        let session = try await Self.fetchSession(request, using: client)
        try await sessions.signIn(session)
        return session
    }

    private static func fetchSession(_ request: APIRequest, using client: APIClient) async throws -> AuthSession {
        let issuedAt = Date.now
        let response = try await client.send(request, as: AuthResponseDTO.self)
        guard response.tokenType == "bearer", response.expiresIn > 0,
              response.accessToken.isEmpty == false, response.refreshToken.isEmpty == false else {
            throw APIError.invalidResponse
        }
        let user = response.user
        return AuthSession(
            user: UserMe(
                id: user.id, username: user.username, email: user.email,
                fullName: user.fullName, avatarURL: user.avatarUrl
            ),
            accessToken: response.accessToken,
            refreshToken: response.refreshToken,
            expiresIn: response.expiresIn,
            issuedAt: issuedAt
        )
    }
}
