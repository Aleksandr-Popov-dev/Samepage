import SwiftUI

@main
struct MyApp: App {
    private let contentView: ContentView

    // MARK: - Init

    init() {
        self.init { ContentView() }
    }

    init(makeContentView: @MainActor () -> ContentView) {
        contentView = makeContentView()
    }

    // MARK: - Scene

    var body: some Scene {
        WindowGroup {
            contentView
        }
    }
}
