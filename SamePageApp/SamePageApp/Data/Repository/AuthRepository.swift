import Foundation

struct AuthRepository: AuthRepositoryProtocol {
    let client: APIClient
    let sessions: SessionService

    func restoreSession(onChange: @escaping (AuthSession?) -> Void) async throws -> AuthSession? {
        try await sessions.restore(onChange: onChange)
    }

    func refreshProfile() async throws {
        guard let userID = try await sessions.currentUserID() else { return }
        let sessionID = sessions.sessionID
        let revision = sessions.profileRevision
        let request = APIRequest(method: .get, path: "users/me", userID: userID)
        let user = try await client.send(request, as: UserMeDTO.self)
        guard revision == sessions.profileRevision else { return }
        try await sessions.updateUser(Self.profile(user), sessionID: sessionID)
    }

    func logout() async throws {
        guard let token = try await sessions.signOut() else { return }
        let request = APIRequest(
            method: .post, path: "auth/logout", body: ["refresh_token": token], expectedStatuses: [204]
        )
        do {
            try await client.send(request)
        } catch {
            // Отсутствие связи не восстанавливает завершённую локально сессию.
            return
        }
    }

    private static func profile(_ user: UserMeDTO) -> UserMe {
        UserMe(
            id: user.id, username: user.username, email: user.email,
            fullName: user.fullName, avatarURL: user.avatarUrl
        )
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
        return AuthSession(
            user: profile(response.user),
            accessToken: response.accessToken,
            refreshToken: response.refreshToken,
            expiresIn: response.expiresIn,
            issuedAt: issuedAt
        )
    }
}

extension AuthRepository {
    func saveProfile(user: UserMe, name: String, avatar: Data?) async throws {
        guard try await sessions.currentUserID() == user.id else { throw CancellationError() }
        let sessionID = sessions.sessionID
        let changed = name != user.fullName
        var result = user
        if changed {
            result = try await patchName(name, user: user)
        }
        if let avatar {
            guard sessions.sessionID == sessionID else { throw CancellationError() }
            do {
                result = try await upload(avatar, user: user)
            } catch {
                if changed, sessions.sessionID == sessionID {
                    do {
                        _ = try await patchName(user.fullName, user: user)
                    } catch {
                        // При потере связи сверим с сервером при следующем обновлении.
                        try? await refreshProfile()
                    }
                }
                throw error
            }
        }
        if changed || avatar != nil {
            try await sessions.updateUser(result, sessionID: sessionID)
        }
    }

    private func patchName(_ name: String, user: UserMe) async throws -> UserMe {
        let request = APIRequest(
            method: .patch, path: "users/me", body: ["full_name": name], userID: user.id
        )
        return Self.profile(try await client.send(request, as: UserMeDTO.self))
    }

    private func upload(_ data: Data, user: UserMe) async throws -> UserMe {
        let boundary = UUID().uuidString
        var body = Data("--\(boundary)\r\n".utf8)
        body.append(Data("Content-Disposition: form-data; name=\"file\"; filename=\"avatar\"\r\n".utf8))
        body.append(Data("Content-Type: application/octet-stream\r\n\r\n".utf8))
        body.append(data)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        let request = APIRequest(
            method: .put, path: "users/me/avatar",
            headers: ["Content-Type": "multipart/form-data; boundary=\(boundary)"],
            multipart: body, userID: user.id
        )
        return Self.profile(try await client.send(request, as: UserMeDTO.self))
    }
}
