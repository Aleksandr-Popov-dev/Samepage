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

    @MainActor
    func testMenuCancellation() throws {
        try start()
        let id = try XCTUnwrap(env["DETAILS_BOOK"])
        tap("Отложенное")
        tap("library-" + id)
        tap("Ещё действия")
        XCTAssertTrue(app.buttons["mark-finished"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["mark-postponed"].exists)
        tap("Удалить из библиотеки")
        tap("Отмена")
        tap("Ещё действия")
        tap("Закрыть")
        tap("Назад")
    }

    @MainActor
    func testActions() throws {
        try start()
        let id = try XCTUnwrap(env["DETAILS_BOOK"])
        tap("Отложенное")
        tap("library-" + id)
        progress("43%")
        XCTAssertFalse(app.buttons["mark-postponed"].exists)
        tap("Порекомендовать")
        XCTAssertTrue(app.staticTexts["Выберите друга"].waitForExistence(timeout: 6))
        tap("Закрыть")
        progress("43%")
        tap("Ещё действия")
        tap("Удалить из библиотеки")
        tap("Отмена")
        progress("43%")
        tap("Назад")
        tap("Каталог")
        let query = app.textFields["Название или автор"]
        query.tap()
        query.typeText("Ася\n")
        tap("Ася")
        tap("В отложенное")
        XCTAssertTrue(app.staticTexts["В библиотеке"].waitForExistence(timeout: 8))
        progress("0%")
        tap("Назад")
        tap("Профиль")
        tap("Отложенное")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Ася'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 8))
        row.tap()
        tap("Ещё действия")
        tap("mark-finished")
        tap("Прочитано")
        XCTAssertTrue(row.waitForExistence(timeout: 8))
        row.tap()
        progress("100%")
        tap("Ещё действия")
        XCTAssertFalse(app.buttons["mark-finished"].exists)
        tap("Удалить из библиотеки")
        app.buttons["confirm-removal"].tap()
        XCTAssertTrue(app.staticTexts["Пусто"].waitForExistence(timeout: 8))
    }

    @MainActor
    func testSharedAccess() throws {
        try start()
        tap("Друзья")
        let peer = try XCTUnwrap(env["DETAILS_PEER"])
        let link = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", peer)).firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        link.tap()
        tap("Отложенное")
        tap("library-" + (try XCTUnwrap(env["DETAILS_PRIVATE"])))
        progress("25%")
        XCTAssertFalse(app.buttons["Посмотреть обложку"].exists)
        if env["DETAILS_ACCEPTED"] == "1" {
            XCTAssertTrue(app.buttons["Читать"].exists)
            XCTAssertTrue(app.buttons["postpone-shared"].exists)
        } else {
            XCTAssertTrue(app.staticTexts["Книга доступна только по личной рекомендации"].exists)
            XCTAssertFalse(app.buttons["Читать"].exists)
            XCTAssertFalse(app.buttons["postpone-shared"].exists)
        }
    }

    @MainActor
    func testCover() throws {
        try start()
        tap("Отложенное")
        tap("library-" + (try XCTUnwrap(env["DETAILS_COVER"])))
        let expected = env["DETAILS_COVER_PROGRESS"] ?? "25%"
        progress(expected)
        let expand = app.buttons["Посмотреть обложку"]
        XCTAssertTrue(expand.waitForExistence(timeout: 10))
        let position = app.staticTexts["details-progress"].frame
        for button in [true, false] {
            expand.tap()
            let close = app.buttons["Закрыть обложку"]
            XCTAssertTrue(close.waitForExistence(timeout: 6))
            if button {
                let snapshot = XCTAttachment(screenshot: app.screenshot())
                snapshot.lifetime = .keepAlways
                add(snapshot)
                close.tap()
            } else {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            }
            XCTAssertTrue(close.waitForNonExistence(timeout: 6))
            progress(expected)
            XCTAssertEqual(app.staticTexts["details-progress"].frame, position)
            XCTAssertFalse(app.buttons["mark-postponed"].exists)
        }
        tap("Назад")
        XCTAssertTrue(app.buttons["Отложенное"].isSelected)
    }
}
