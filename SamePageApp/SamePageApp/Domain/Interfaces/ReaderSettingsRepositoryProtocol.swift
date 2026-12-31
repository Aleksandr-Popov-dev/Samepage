protocol ReaderSettingsRepositoryProtocol {
    func load() -> ReaderSettings
    func save(_ settings: ReaderSettings)
}
