import Foundation

struct ReaderSettingsRepository: ReaderSettingsRepositoryProtocol {
    let defaults: UserDefaults

    func load() -> ReaderSettings {
        var settings = ReaderSettings(light: defaults.bool(forKey: "reader.light"))
        if let value = defaults.object(forKey: "reader.brightness") as? Double {
            settings.setBrightness(value)
        }
        return settings
    }

    func save(_ settings: ReaderSettings) {
        defaults.set(settings.light, forKey: "reader.light")
        defaults.set(settings.brightness, forKey: "reader.brightness")
    }
}
