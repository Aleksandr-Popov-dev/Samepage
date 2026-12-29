import XCTest

final class AuthUITests: XCTestCase {
    @MainActor
    func testValidationAndSwitchingModes() {
        let app = XCUIApplication()
        app.launch()
        let login = app.buttons["Друзья"]
        XCTAssertTrue(login.waitForExistence(timeout: 10))
        login.tap()
        XCTAssertTrue(app.staticTexts["Вход"].waitForExistence(timeout: 10))
        app.buttons["Войти"].tap()
        let missing = app.staticTexts["Введите логин и пароль."]
        XCTAssertTrue(missing.waitForExistence(timeout: 3))

        app.buttons["Нет аккаунта? Зарегистрироваться"].tap()
        XCTAssertFalse(missing.exists)
        XCTAssertTrue(app.staticTexts["Регистрация"].exists)
        app.buttons["Профиль"].tap()
        XCTAssertTrue(app.staticTexts["Регистрация"].exists)
        XCTAssertEqual(app.textFields.count, 2)
        XCTAssertEqual(app.secureTextFields.count, 1)
        app.buttons["Зарегистрироваться"].tap()
        XCTAssertTrue(app.staticTexts["Введите корректный email."].waitForExistence(timeout: 3))
        app.buttons["Уже есть аккаунт? Войти"].tap()
        XCTAssertEqual(app.textFields.count, 1)
        XCTAssertFalse(app.staticTexts["Введите корректный email."].exists)
        app.buttons["Книга"].tap()
        XCTAssertTrue(app.buttons["Выбрать книгу"].waitForExistence(timeout: 5))
    }
}
