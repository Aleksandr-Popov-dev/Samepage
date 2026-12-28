struct RestoreSessionUseCase {
    let repository: any AuthRepositoryProtocol

    func execute(onChange: @escaping (AuthSession?) -> Void) async throws -> AuthSession? {
        try await repository.restoreSession(onChange: onChange)
    }
}
