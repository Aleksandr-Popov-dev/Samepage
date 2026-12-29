import XCTest

final class TabNavigationUITests: XCTestCase {
    @MainActor private lazy var app = XCUIApplication()

    @MainActor
    func testNavigationForCurrentSession() {
        continueAfterFailure = false
        app.launch()

        let pattern = NSPredicate(format: "label MATCHES %@", "[0-9]+ / [0-9]+")
        let counter = app.staticTexts.matching(pattern).firstMatch
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let reading = counter.waitForExistence(timeout: 3)
        let page = reading ? counter.label : nil
        let frame = reading ? counter.frame : nil
        if reading { middle.tap() }
        tap("Друзья")
        if app.buttons["Войти"].waitForExistence(timeout: 2) {
            XCTAssertFalse(app.buttons["Уведомления"].exists)
            tap("Профиль")
            XCTAssertTrue(app.buttons["Войти"].exists)
            XCTAssertFalse(app.buttons["Редактировать профиль"].exists)
        } else {
            checkAccountRoutes()
        }
        tap("Книга")
        if let page, let frame {
            middle.tap()
            XCTAssertEqual(counter.label, page)
            XCTAssertEqual(counter.frame, frame)
        } else {
            XCTAssertTrue(app.buttons["Книга"].isSelected)
        }
    }

    @MainActor
    private func checkAccountRoutes() {
        tap("Уведомления")
        title("Уведомления")
        back()

        tap("Профиль друга")
        title("Библиотека")
        tap("Прочитано")
        tap("Порекомендовать")
        title("Выберите книгу")
        tap("Закрыть")
        tap("Удалить из друзей")
        title("Удалить из друзей?")
        tap("Отмена")
        tap("Меню книги")
        title("Меню книги")
        tap("Закрыть")

        tap("Профиль")
        title("Библиотека")
        tap("Отложенное")
        tap("Редактировать профиль")
        title("Редактировать профиль")
        tap("Закрыть")
        tap("Выгрузить книги из папки")
        let cancel = app.buttons.matching(NSPredicate(
            format: "label IN %@", ["Cancel", "Отменить", "Отмена"]
        )).firstMatch
        if cancel.waitForExistence(timeout: 10) {
            cancel.tap()
        } else {
            title("Выгрузка из папки")
            tap("Закрыть")
        }
        tap("Меню книги")
        tap("Удалить")
        title("Удалить книгу из библиотеки?")
        tap("Отмена")
        tap("Порекомендовать")
        title("Выберите друга")
        tap("Закрыть")

        tap("Друзья")
        title("Профиль друга")
        XCTAssertTrue(app.buttons["Прочитано"].isSelected)
        back()
        tap("Профиль другого пользователя")
        title("Библиотека")
        back()
        tap("Профиль")
        XCTAssertTrue(app.buttons["Отложенное"].isSelected)
    }

    @MainActor
    private func tap(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons[title].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), title, file: file, line: line)
        button.tap()
    }

    @MainActor
    private func title(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.staticTexts[text].firstMatch.waitForExistence(timeout: 5), text, file: file, line: line)
    }

    @MainActor
    private func back() {
        app.navigationBars.firstMatch.buttons.firstMatch.tap()
    }
}
