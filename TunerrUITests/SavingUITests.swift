import XCTest

/// Automatic saving per scene: what the user tunes comes back after the app quits.
@MainActor
final class SavingUITests: XCTestCase {
    func testReopenedForestKeepsTheLoweredBirdsAndThePurpose() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-emptyStore"]
        app.launch()
        app.openScene("forest")
        app.buttons["purpose"].tap()
        XCTAssertTrue(app.buttons["Focus"].waitForExistence(timeout: 2))
        app.buttons["Focus"].tap()
        app.buttons["tune"].tap()
        let birds = app.sliders["birds.volume"]
        XCTAssertTrue(birds.waitForExistence(timeout: 2))
        let before = birds.value as? String
        birds.adjust(toNormalizedSliderPosition: 0.2)
        let lowered = birds.value as? String
        XCTAssertNotEqual(lowered, before)
        // The app saves once the value has stayed the same for half a second.
        sleep(2)
        app.terminate()

        app.launchArguments = []
        app.launch()
        app.openScene("forest")
        XCTAssertEqual(app.buttons["purpose"].value as? String, "Focus")
        app.buttons["tune"].tap()
        XCTAssertTrue(birds.waitForExistence(timeout: 2))
        XCTAssertEqual(birds.value as? String, lowered)
        app.terminate()
    }
}
