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
        if reading { middle.doubleTap() }
        tap("Каталог")
        XCTAssertTrue(app.buttons["Каталог"].isSelected)
        if app.buttons["Войти"].waitForExistence(timeout: 2) == false {
            title("Каталог")
        }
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

        tap("Профиль")
        title("Моя библиотека")
        tap("Отложенное")
        tap("Редактировать профиль")
        title("Редактировать профиль")
        tap("Закрыть")
        tap("Выгрузить книги из папки")
        let cancel = app.buttons.matching(NSPredicate(
            format: "label IN %@", ["Cancel", "Отменить", "Отмена"]
        )).firstMatch
        if cancel.waitForExistence(timeout: 5) {
            cancel.tap()
        } else if app.staticTexts["Выгрузка из папки"].exists {
            title("Выгрузка из папки")
            tap("Закрыть")
        } else {
            // На вкладке «Недавние» системный выбор папки может скрывать кнопку отмены.
            let handle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.11))
            handle.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.92)))
        }
        XCTAssertTrue(app.buttons["Отложенное"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Отложенное"].isSelected)

        tap("Друзья")
        tap("Уведомления")
        title("Уведомления")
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
        tap("Назад")
    }
}
