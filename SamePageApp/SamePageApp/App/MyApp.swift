import SwiftUI

@main
struct MyApp: App {
    private let contentView: ContentView

    // MARK: - Init

    init() {
        let dependencies = AppDependencies()
        self.init { ContentView(dependencies: dependencies) }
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
