struct RefreshProfileUseCase {
    let repository: any AuthRepositoryProtocol

    func execute() async throws {
        try await repository.refreshProfile()
    }
}
