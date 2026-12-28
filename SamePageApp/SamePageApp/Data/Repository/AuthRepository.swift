struct AuthRepository: AuthRepositoryProtocol {
    let client: APIClient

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
            expectedStatus: 201
        )
        return try await authenticate(request)
    }

    private func authenticate(_ request: APIRequest) async throws -> AuthSession {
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
            expiresIn: response.expiresIn
        )
    }
}
