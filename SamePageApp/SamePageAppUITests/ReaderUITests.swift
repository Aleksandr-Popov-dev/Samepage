import XCTest

@MainActor
final class ReaderUITests: XCTestCase {
    func testReadingGestures() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let counter = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]+ / [0-9]+")).firstMatch
        guard counter.waitForExistence(timeout: 6) else { throw XCTSkip("Нужен открытый EPUB") }
        let center = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let page = counter.label
        center.tap()
        XCTAssertFalse(app.buttons["Каталог"].exists)
        app.swipeUp()
        XCTAssertEqual(counter.label, page)
        let forward = page.hasPrefix("1 /")
        if forward { app.swipeLeft() } else { app.swipeRight() }
        XCTAssertNotEqual(counter.label, page)
        if forward { app.swipeRight() } else { app.swipeLeft() }
        XCTAssertEqual(counter.label, page)
        center.doubleTap()
        XCTAssertTrue(app.buttons["Каталог"].waitForExistence(timeout: 3))
        center.tap()
        XCTAssertTrue(app.buttons["Каталог"].waitForNonExistence(timeout: 3))
        XCTAssertEqual(counter.label, page)
    }
}
