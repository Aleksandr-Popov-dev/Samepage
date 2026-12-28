import XCTest

final class LaunchTests: XCTestCase {
    @MainActor
    func testLaunchShowsWindow() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
    }
}
