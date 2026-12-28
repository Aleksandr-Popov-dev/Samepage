protocol SessionStorageProtocol: Actor {
    func load() async throws -> AuthSession?
    func save(_ session: AuthSession) async throws
    func delete() async throws
}
