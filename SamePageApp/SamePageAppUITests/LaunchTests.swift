import XCTest

final class LaunchTests: XCTestCase {
    @MainActor
    func testLaunchShowsBookPicker() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        XCTAssertTrue(app.staticTexts["Откройте книгу"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Выбрать книгу"].exists)
        XCTAssertFalse(app.secureTextFields.firstMatch.exists)
        XCTAssertTrue(app.buttons["Книга"].isSelected)
        XCTAssertTrue(app.buttons["Друзья"].exists)
        XCTAssertTrue(app.buttons["Профиль"].exists)
        XCTAssertFalse(app.buttons["Вход"].exists)
    }
}
