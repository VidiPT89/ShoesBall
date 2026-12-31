import XCTest

final class ShoesBallUITests: XCTestCase {
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"] + extra
        app.launch()
        return app
    }

    override func setUp() {
        continueAfterFailure = false
    }

    func testSplashShowsCreditsInOrderAndThenTheMenu() {
        let app = launch(["-language", "en", "-splashHold", "6"])
        let developer = app.staticTexts["splash.developer"]
        XCTAssertTrue(developer.waitForExistence(timeout: 5))
        XCTAssertEqual(developer.label, "Developed by David Arsénio Martins")
        XCTAssertEqual(app.staticTexts["splash.site"].label, "https://ividi.dev/")
        XCTAssertEqual(app.staticTexts["splash.github"].label, "https://github.com/VidiPT89/")
        XCTAssertLessThan(developer.frame.minY, app.staticTexts["splash.site"].frame.minY)
        XCTAssertLessThan(app.staticTexts["splash.site"].frame.minY, app.staticTexts["splash.github"].frame.minY)
        XCTAssertTrue(app.buttons["menu.settings"].waitForExistence(timeout: 10))
        XCTAssertFalse(developer.exists)
    }

    func testLanguageChangesWithoutRestart() {
        let app = launch(["-language", "en", "-skipSplash"])
        let settings = app.buttons["menu.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        XCTAssertTrue(app.staticTexts["Settings"].waitForExistence(timeout: 3))
        app.buttons["settings.language.portuguese"].tap()
        XCTAssertTrue(app.staticTexts["Definições"].waitForExistence(timeout: 3))
        app.buttons["settings.language.english"].tap()
        XCTAssertTrue(app.staticTexts["Settings"].waitForExistence(timeout: 3))
    }

    func testAppearanceCanBeChosen() {
        let app = launch(["-language", "pt-PT", "-skipSplash"])
        app.buttons["menu.settings"].tap()
        for choice in ["dark", "light", "system"] {
            let button = app.buttons["settings.appearance.\(choice)"]
            XCTAssertTrue(button.waitForExistence(timeout: 3))
            button.tap()
            XCTAssertTrue(button.isSelected)
        }
    }
}
