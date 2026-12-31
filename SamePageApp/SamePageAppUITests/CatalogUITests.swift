import XCTest

final class CatalogUITests: XCTestCase {
    @MainActor
    func testLocalCatalog() throws {
        let env = ProcessInfo.processInfo.environment
        guard let login = env["SAMEPAGE_CATALOG_LOGIN"], let password = env["SAMEPAGE_CATALOG_PASSWORD"] else {
            throw XCTSkip("Для проверки на двух устройствах нужен отдельный локальный аккаунт")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        func tap(_ name: String) {
            let button = app.buttons[name].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 12), name)
            button.tap()
        }
        if !app.buttons["Каталог"].waitForExistence(timeout: 4) {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleTap()
        }
        tap("Каталог")
        let user = app.textFields["Email или username"]
        if user.waitForExistence(timeout: 3) {
            user.tap()
            user.typeText(login)
            let field = app.secureTextFields.firstMatch
            field.tap()
            field.typeText(password + "\n")
        }
        let query = app.textFields["Название или автор"]
        XCTAssertTrue(query.waitForExistence(timeout: 15))
        if env["SAMEPAGE_CATALOG_FEEDS"] == "1" {
            checkPositions(app)
            return
        }
        query.tap()
        query.typeText("Пушкин\n")
        XCTAssertTrue(app.buttons["Метель"].firstMatch.waitForExistence(timeout: 10))
        tap("Профиль")
        tap("Каталог")
        XCTAssertEqual(query.value as? String, "Пушкин")
        let jacket = app.buttons["Метель"].firstMatch
        let width = min(600, app.frame.width)
        XCTAssertEqual(jacket.frame.width, (width - 44 - 16) / 2, accuracy: 2)
        tap("Очистить")
        XCTAssertTrue(app.staticTexts["Читают друзья"].exists || app.staticTexts["От любимых авторов"].exists
                      || app.staticTexts["Найдите книгу по названию или автору"].exists)
        query.tap()
        query.typeText("Метель\n")
        XCTAssertTrue(app.buttons["Метель"].firstMatch.waitForExistence(timeout: 10))
        if env["SAMEPAGE_CATALOG_READ"] == "1" {
            tap("Метель")
            XCTAssertTrue(app.staticTexts["В библиотеке"].waitForExistence(timeout: 8))
            tap("Читать")
            let page = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]+ / [0-9]+"))
            XCTAssertTrue(page.firstMatch.waitForExistence(timeout: 20))
        } else {
            if app.buttons["Сохранить в отложенное"].firstMatch.exists {
                tap("Сохранить в отложенное")
            }
            let saved = app.buttons["Уже в библиотеке"].firstMatch
            XCTAssertTrue(saved.waitForExistence(timeout: 10))
            XCTAssertFalse(saved.isEnabled)
            XCTAssertTrue(query.exists)
            tap("Профиль")
            tap("Отложенное")
            let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'library-'")).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10))
            XCTAssertEqual(app.buttons["Отложенное"].value as? String, "1")
        }
    }

    @MainActor
    private func checkPositions(_ app: XCUIApplication) {
        let first = app.buttons["Станционный смотритель"].firstMatch
        let second = app.buttons["Каштанка"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        let initial = second.frame.minX
        first.swipeLeft()
        let moved = first.frame.minX
        XCTAssertLessThan(moved, initial - 20)
        XCTAssertEqual(second.frame.minX, initial, accuracy: 2)
        second.swipeLeft()
        let other = second.frame.minX
        XCTAssertLessThan(other, initial - 20)
        app.buttons["Профиль"].tap()
        app.buttons["Каталог"].tap()
        XCTAssertEqual(first.frame.minX, moved, accuracy: 2)
        XCTAssertEqual(second.frame.minX, other, accuracy: 2)
    }
}
