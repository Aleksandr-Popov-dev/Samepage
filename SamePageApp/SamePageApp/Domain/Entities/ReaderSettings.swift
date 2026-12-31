struct ReaderSettings: Equatable {
    var light = false
    private(set) var brightness: Double = 100
    var intensity: Double { 0.30 + 0.007 * brightness }

    mutating func setBrightness(_ value: Double) {
        guard value.isFinite else { return }
        brightness = min(100, max(0, value))
    }
}
