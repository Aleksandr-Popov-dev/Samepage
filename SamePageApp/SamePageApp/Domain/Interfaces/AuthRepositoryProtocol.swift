import Foundation

protocol AuthRepositoryProtocol {
    func saveProfile(user: UserMe, name: String, avatar: Data?) async throws
    func restoreSession(onChange: @escaping (AuthSession?) -> Void) async throws -> AuthSession?
    func refreshProfile() async throws
    func logout() async throws
    func login(login: String, password: String) async throws -> AuthSession
    func register(email: String, username: String, password: String) async throws -> AuthSession
}
