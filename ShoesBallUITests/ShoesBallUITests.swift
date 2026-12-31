import XCTest

final class ShoesBallUITests: XCTestCase {
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"] + extra
        app.launch()
        return app
    }

    /// The phone has a shortcut in the header; wider layouts reach the tile through the sidebar.
    private func openSettings(_ app: XCUIApplication) {
        let inside = app.buttons["settings.section.general"]
        let shortcut = app.buttons["menu.settings.quick"]
        XCTAssertTrue(app.buttons["menu.play"].waitForExistence(timeout: 8))
        if shortcut.exists {
            shortcut.tap()
        } else {
            app.buttons["menu.settings"].firstMatch.tap()
            app.buttons["menu.settings"].firstMatch.tap()
        }
        XCTAssertTrue(inside.waitForExistence(timeout: 3))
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
        XCTAssertTrue(app.buttons["menu.play"].waitForExistence(timeout: 10))
        XCTAssertFalse(developer.exists)
    }

    func testLanguageChangesWithoutRestart() {
        let app = launch(["-language", "en", "-skipSplash"])
        openSettings(app)
        XCTAssertTrue(app.staticTexts["Settings"].waitForExistence(timeout: 3))
        app.buttons["settings.language.portuguese"].tap()
        XCTAssertTrue(app.staticTexts["Definições"].waitForExistence(timeout: 3))
        app.buttons["settings.language.english"].tap()
        XCTAssertTrue(app.staticTexts["Settings"].waitForExistence(timeout: 3))
    }

    func testAppearanceCanBeChosen() {
        let app = launch(["-language", "pt-PT", "-skipSplash"])
        openSettings(app)
        for choice in ["dark", "light", "system"] {
            let button = app.buttons["settings.appearance.\(choice)"]
            XCTAssertTrue(button.waitForExistence(timeout: 3))
            button.tap()
            XCTAssertTrue(button.isSelected)
        }
    }

    func testStartAndPauseAMatch() {
        let app = launch(["-skipSplash", "-language", "en", "-screen", "quickMatch"])
        let play = app.buttons["quick.play"]
        XCTAssertTrue(play.waitForExistence(timeout: 8))
        play.tap()
        let pause = app.buttons["match.pause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 8))
        pause.tap()
        let resume = app.buttons["match.resume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 3))
        resume.tap()
        XCTAssertTrue(pause.waitForExistence(timeout: 3))
        pause.tap()
        app.buttons["match.quit"].tap()
    }

    func testTrainingCentreStartsADrillThatCanBeLeft() {
        let app = launch(["-skipSplash", "-language", "en", "-screen", "training"])
        let drill = app.buttons["training.drill.shooting"]
        XCTAssertTrue(drill.waitForExistence(timeout: 8))
        drill.tap()
        let pause = app.buttons["practice.pause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 8))
        pause.tap()
        app.buttons["practice.leave"].tap()
        XCTAssertTrue(drill.waitForExistence(timeout: 5))
    }

    func testMatchOfTheDayOffersTodaysScenario() {
        let app = launch(["-skipSplash", "-language", "en", "-screen", "daily"])
        XCTAssertTrue(app.buttons["daily.play"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["daily.streak"].exists || app.otherElements["daily.streak"].exists)
    }
}
