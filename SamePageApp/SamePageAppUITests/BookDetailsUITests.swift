import XCTest

final class BookDetailsUITests: XCTestCase {
    @MainActor private lazy var app = XCUIApplication()
    private let env = ProcessInfo.processInfo.environment

    @MainActor
    private func tap(_ name: String) {
        let button = app.buttons[name].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), name)
        button.tap()
    }

    @MainActor
    private func start() throws {
        guard let login = env["DETAILS_LOGIN"], let password = env["DETAILS_PASSWORD"] else {
            throw XCTSkip("Нужны локальные данные из Specs/Client75.md")
        }
        continueAfterFailure = false
        app.launch()
        tap("Профиль")
        let user = app.textFields["Email или username"]
        if user.waitForExistence(timeout: 2) {
            user.tap()
            user.typeText(login)
            let field = app.secureTextFields.firstMatch
            field.tap()
            field.typeText(password + "\n")
        }
        XCTAssertTrue(app.staticTexts["Моя библиотека"].waitForExistence(timeout: 12))
    }

    @MainActor
    private func progress(_ percent: String) {
        let label = app.staticTexts["details-progress"]
        XCTAssertTrue(label.waitForExistence(timeout: 8))
        XCTAssertEqual(label.label, percent)
        let tab = app.buttons["Профиль"].firstMatch
        XCTAssertFalse(tab.exists && tab.isHittable)
    }

    @MainActor
    func testSources() throws {
        try start()
        let id = try XCTUnwrap(env["DETAILS_BOOK"])
        tap("Отложенное")
        tap("library-" + id)
        progress("43%")
        tap("Назад")
        XCTAssertTrue(app.buttons["Отложенное"].isSelected)
        tap("Друзья")
        let peer = try XCTUnwrap(env["DETAILS_PEER"])
        let link = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", peer)).firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        link.tap()
        XCTAssertTrue(app.staticTexts["Библиотека"].waitForExistence(timeout: 8))
        tap("library-" + id)
        progress("67%")
        tap("Назад")
        tap("Каталог")
        tap("Метель")
        progress("43%")
        tap("Назад")
        let query = app.textFields["Название или автор"]
        query.tap()
        query.typeText("Ася\n")
        tap("Ася")
        progress("0%")
        tap("Назад")
        XCTAssertEqual(query.value as? String, "Ася")
    }
}
