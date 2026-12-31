struct ReaderSettingsUseCase {
    let repository: any ReaderSettingsRepositoryProtocol

    func load() -> ReaderSettings { repository.load() }
    func save(_ settings: ReaderSettings) { repository.save(settings) }
}
