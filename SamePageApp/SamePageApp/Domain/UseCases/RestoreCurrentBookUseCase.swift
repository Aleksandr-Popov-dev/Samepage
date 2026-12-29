struct RestoreCurrentBookUseCase {
    let repository: any CurrentBookRepositoryProtocol

    func execute() async throws -> StoredBook? {
        try await repository.load()
    }
}
