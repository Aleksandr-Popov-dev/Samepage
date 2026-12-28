protocol AuthRepositoryProtocol {
    func login(login: String, password: String) async throws -> AuthSession
    func register(email: String, username: String, password: String) async throws -> AuthSession
}
