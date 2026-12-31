import Foundation

@MainActor
final class SessionService {
    let coverCache: CoverCache
    private let storage: any SessionStorageProtocol
    private let refresh: (APIClient, String) async throws -> AuthSession
    private var current: AuthSession?
    private(set) var sessionID = UUID()
    private(set) var profileRevision = UUID()
    private var loaded = false
    private var pending: Task<AuthSession, Error>?
    private var onChange: ((AuthSession?) -> Void)?

    init(
        storage: any SessionStorageProtocol,
        coverCache: CoverCache = CoverCache(),
        refresh: @escaping (APIClient, String) async throws -> AuthSession
    ) {
        self.coverCache = coverCache
        self.storage = storage
        self.refresh = refresh
    }

    // MARK: - Session

    var activeUserID: UUID? { current?.user.id }

    func currentUserID() async throws -> UUID? {
        try await load()?.user.id
    }

    func restore(onChange: @escaping (AuthSession?) -> Void) async throws -> AuthSession? {
        self.onChange = onChange
        return try await load()
    }

    func signIn(_ session: AuthSession) async throws {
        pending?.cancel()
        pending = nil
        try await storage.save(session)
        let previous = activeUserID
        loaded = true
        sessionID = UUID()
        current = session
        onChange?(session)
        if let previous, previous != session.user.id { await coverCache.clear(user: previous) }
    }

    func updateUser(_ user: UserMe, sessionID: UUID) async throws {
        if let pending { _ = try await pending.value }
        try Task.checkCancellation()
        guard self.sessionID == sessionID, var session = current else { throw CancellationError() }
        guard user.id == session.user.id else { throw APIError.invalidResponse }
        profileRevision = UUID()
        session.user = user
        try await storage.save(session)
        guard self.sessionID == sessionID, current?.refreshToken == session.refreshToken else {
            throw CancellationError()
        }
        current = session
        onChange?(session)
    }

    func signOut() async throws -> String? {
        guard let session = try await load() else { return nil }
        pending?.cancel()
        pending = nil
        sessionID = UUID()
        current = nil
        onChange?(nil)
        await coverCache.clear(user: session.user.id)
        try await storage.delete()
        return session.refreshToken
    }

    func authorize(using client: APIClient, rejected: AuthSession? = nil) async throws -> AuthSession {
        guard let session = try await load() else { throw AuthError.missingCredentials }
        if let rejected, rejected.user.id != session.user.id { throw CancellationError() }
        if let pending { return try await pending.value }

        // Старый 401 может прийти уже после ротации. Access у двух пар иногда одинаковый.
        if session.expiresAt > .now, rejected?.refreshToken != session.refreshToken {
            return session
        }

        let task = Task {
            defer { if Task.isCancelled == false { pending = nil } }
            return try await renew(session, using: client)
        }
        pending = task
        return try await task.value
    }

    // MARK: - Private Methods

    private func load() async throws -> AuthSession? {
        if loaded == false {
            let stored = try await storage.load()
            if loaded == false {
                current = stored
                loaded = true
            }
        }
        return current
    }

    private func renew(_ session: AuthSession, using client: APIClient) async throws -> AuthSession {
        let updated: AuthSession
        do {
            updated = try await refresh(client, session.refreshToken)
        } catch APIError.server(401, "invalid_refresh_token", let message) {
            try Task.checkCancellation()
            sessionID = UUID()
            current = nil
            onChange?(nil)
            await coverCache.clear(user: session.user.id)
            try await storage.delete()
            throw APIError.server(status: 401, code: "invalid_refresh_token", message: message)
        }
        try Task.checkCancellation()
        guard updated.user.id == session.user.id else { throw APIError.invalidResponse }
        try await storage.save(updated)
        try Task.checkCancellation()
        current = updated
        onChange?(updated)
        return updated
    }
}
