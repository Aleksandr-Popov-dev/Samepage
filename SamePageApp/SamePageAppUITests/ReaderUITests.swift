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
        let original = counter.frame
        center.doubleTap()
        XCTAssertTrue(app.buttons["Каталог"].waitForExistence(timeout: 3))
        XCTAssertLessThan(counter.frame.height, original.height)
        if forward { app.swipeLeft() } else { app.swipeRight() }
        XCTAssertNotEqual(counter.label, page)
        XCTAssertTrue(app.buttons["Каталог"].exists)
        if forward { app.swipeRight() } else { app.swipeLeft() }
        XCTAssertEqual(counter.label, page)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        XCTAssertTrue(app.buttons["Каталог"].waitForExistence(timeout: 3))
        XCTAssertLessThan(counter.frame.maxY, app.buttons["Каталог"].frame.minY)
        XCUIDevice.shared.orientation = .portrait
        let rotated = counter.label
        center.tap()
        XCTAssertTrue(app.buttons["Каталог"].waitForNonExistence(timeout: 3))
        XCTAssertEqual(counter.label, rotated)
        XCTAssertEqual(counter.frame.height, original.height, accuracy: 1)
    }
}
