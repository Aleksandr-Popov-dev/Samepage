import Foundation
import SwiftUI
import Testing
@testable import SamePageApp

@MainActor
struct ReaderSettingsTests {
    @Test func devicePreferences() throws {
        let suite = UUID().uuidString
        let store = try #require(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        let model = AppDependencies().makeBookViewModel(defaults: store)
        #expect(model.settings == ReaderSettings())
        #expect(model.settings.intensity == 1)
        model.setBrightness(-1)
        model.toggleTheme()
        let next = AppDependencies().makeBookViewModel(defaults: store)
        #expect(next.settings.light)
        #expect(next.settings.brightness == 0)
        #expect(next.settings.intensity == 0.3)
        next.setBrightness(101)
        #expect(next.settings.brightness == 100)
        #expect(next.readingSettings.light == false)
        for _ in 0..<2 {
            let controls = ReaderControls(model: next).frame(width: 393, height: 60)
            #expect(ImageRenderer(content: controls).cgImage != nil)
            next.toggleTheme()
        }
    }
}
