protocol AuthRepositoryProtocol {
    func restoreSession(onChange: @escaping (AuthSession?) -> Void) async throws -> AuthSession?
    func login(login: String, password: String) async throws -> AuthSession
    func register(email: String, username: String, password: String) async throws -> AuthSession
}
