import Testing
@testable import SamePageApp

@MainActor
struct MyAppTests {
    @Test
    func createsRootOncePerApp() {
        var creationCount = 0
        let app = MyApp {
            creationCount += 1
            return ContentView(dependencies: AppDependencies())
        }

        #expect(creationCount == 1)
        _ = app.body
        _ = app.body
        #expect(creationCount == 1)
    }
}
