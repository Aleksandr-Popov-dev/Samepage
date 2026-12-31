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

    func testReadingSettings() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let counter = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]+ / [0-9]+")).firstMatch
        guard counter.waitForExistence(timeout: 6) else { throw XCTSkip("Нужен открытый EPUB") }
        let page = counter.label
        func openPanel() {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleTap()
            XCTAssertTrue(app.buttons["Каталог"].waitForExistence(timeout: 4))
        }
        openPanel()
        let light = app.buttons["Включить светлую тему"]
        let dark = app.buttons["Включить тёмную тему"]
        let change = light.exists ? light : dark
        let restore = light.exists ? dark : light
        let slider = app.descendants(matching: .any)["Яркость"].firstMatch
        let original = try XCTUnwrap(slider.value as? String)
        change.tap()
        let extreme: CGFloat = original == "0%" ? 0.99 : 0.01
        slider.coordinate(withNormalizedOffset: CGVector(dx: extreme, dy: 0.5)).tap()
        let expected = extreme > 0.5 ? "100%" : "0%"
        XCTAssertEqual(slider.value as? String, expected)
        app.buttons["Каталог"].tap()
        XCTAssertTrue(app.buttons["Каталог"].isSelected)
        XCTAssertTrue(restore.waitForNonExistence(timeout: 3))
        app.buttons["Книга"].tap()
        XCTAssertTrue(restore.exists)
        app.terminate()
        app.launch()
        XCTAssertTrue(counter.waitForExistence(timeout: 6))
        openPanel()
        XCTAssertTrue(restore.exists)
        XCTAssertEqual(slider.value as? String, expected)
        restore.tap()
        let initialValue = Double(original.dropLast()) ?? 100
        let x = 15 + (slider.frame.width - 30) * initialValue / 100
        slider.coordinate(withNormalizedOffset: CGVector(dx: x / slider.frame.width, dy: 0.5)).tap()
        XCTAssertEqual(counter.label, page)
    }

    func testMissingDictionaryOnFixture() throws {
        let app = XCUIApplication()
        app.launch()
        let counter = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "1 / ")).firstMatch
        guard counter.waitForExistence(timeout: 5),
              app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Книга & мир")).firstMatch.exists
        else { throw XCTSkip("Нужна первая страница тестового EPUB") }
        let point = app.coordinate(withNormalizedOffset: CGVector(dx: 0.355, dy: 0.13))
        point.press(forDuration: 0.65)
        let missing = app.alerts["Определение не найдено"]
        if missing.waitForExistence(timeout: 3) {
            missing.buttons["Закрыть"].tap()
        } else {
            XCTAssertTrue(app.sheets.firstMatch.waitForExistence(timeout: 3))
            app.swipeDown()
        }
        XCTAssertTrue(counter.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Каталог"].exists)
    }
}
