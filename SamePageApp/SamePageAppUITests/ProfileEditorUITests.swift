import XCTest

final class ProfileEditorUITests: XCTestCase {
    @MainActor
    func testCloseWithoutSaving() throws {
        let env = ProcessInfo.processInfo.environment
        guard let login = env["SAMEPAGE_PROFILE_LOGIN"], let password = env["SAMEPAGE_PROFILE_PASSWORD"] else {
            throw XCTSkip("Нужен отдельный локальный аккаунт для проверки профиля")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let profile = app.buttons["Профиль"]
        XCTAssertTrue(profile.waitForExistence(timeout: 12))
        profile.tap()
        let account = app.textFields["Email или username"]
        if account.waitForExistence(timeout: 3) {
            account.tap()
            account.typeText(login)
            let secure = app.secureTextFields.firstMatch
            secure.tap()
            secure.typeText(password + "\n")
        }
        let edit = app.buttons["Редактировать профиль"]
        XCTAssertTrue(edit.waitForExistence(timeout: 15))
        edit.tap()
        let name = app.textFields["Полное имя"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        add(XCTAttachment(screenshot: app.screenshot()))
        XCTAssertFalse(profile.isHittable)
        XCTAssertFalse(app.buttons["Выйти"].isHittable)
        let original = name.value as? String
        name.tap()
        name.typeText("Test")
        XCTAssertTrue(app.buttons["Сохранить"].isHittable)
        app.buttons["Закрыть"].tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.value as? String, original)
        app.buttons["Закрыть"].tap()
        XCTAssertTrue(profile.waitForExistence(timeout: 5))
    }
}
