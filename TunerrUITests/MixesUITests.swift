import XCTest

/// Named Mixes and My mixes: Save with the suggested name, delete with a confirmation, and play from History.
@MainActor
final class MixesUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-emptyStore"]
    }

    override func tearDown() async throws {
        app.terminate()
    }

    func testSavingForestWithTheSuggestedNameShowsForestTwoOnItsPageAndUnderSaved() {
        app.launch()
        saveForestTwo()
        XCTAssertTrue((app.buttons["page.forest"].value as? String ?? "").contains("Mixes: Forest 2"))
        app.buttons["tab.mixes"].tap()
        XCTAssertTrue(app.buttons["mix.Forest 2"].waitForExistence(timeout: 3))
    }

    func testDeletingForestTwoAsksFirstAndRemovesItFromMyMixesAndTheForestPage() {
        app.launch()
        saveForestTwo()
        app.buttons["tab.mixes"].tap()
        let row = app.buttons["mix.Forest 2"]
        XCTAssertTrue(row.waitForExistence(timeout: 3))
        row.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        let confirm = app.buttons["confirmDelete"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 3))
        // Nothing is deleted before the confirmation.
        XCTAssertTrue(row.exists)
        confirm.tap()
        XCTAssertTrue(wait(until: !row.exists, timeout: 3))
        app.buttons["tab.listen"].tap()
        let forest = app.buttons["page.forest"]
        XCTAssertTrue(forest.waitForExistence(timeout: 3))
        XCTAssertFalse((forest.value as? String ?? "").contains("Forest 2"))
    }

    func testTappingRainStormWithSleepInHistoryStartsRainStormWithSleep() {
        app.launchArguments += ["-homePurpose", "sleep"]
        app.launch()
        XCTAssertTrue(app.buttons["page.forest"].waitForExistence(timeout: 10))
        app.swipeUp()
        let rain = app.buttons["page.rain"]
        XCTAssertTrue(rain.waitForExistence(timeout: 3))
        rain.tap()
        closePlayer()
        // Then Forest with Focus, so Rain storm is not the open Scene. Focus keeps Rain storm's page, one below Forest.
        app.buttons["purposeWord.focus"].tap()
        XCTAssertTrue(wait(until: self.app.buttons["purposeWord.focus"].isSelected, timeout: 3))
        XCTAssertTrue(rain.waitForExistence(timeout: 3))
        app.swipeDown()
        XCTAssertTrue(app.buttons["page.forest"].waitForExistence(timeout: 3))
        app.buttons["page.forest"].tap()
        closePlayer()

        app.buttons["tab.mixes"].tap()
        let entry = app.buttons["history.rain"]
        XCTAssertTrue(entry.waitForExistence(timeout: 3))
        XCTAssertTrue(entry.label.hasPrefix("Rain storm, Sleep, today "), entry.label)
        entry.tap()
        let name = app.staticTexts["sceneName"]
        XCTAssertTrue(wait(until: name.exists && name.label == "Rain storm", timeout: 10))
        XCTAssertEqual(app.buttons["purpose"].value as? String, "Sleep")
        XCTAssertEqual(app.buttons["play"].label, "Pause")
    }

    // MARK: Helpers

    /// Opens Forest from Home, saves it under the suggested name and closes the player.
    private func saveForestTwo() {
        let forest = app.buttons["page.forest"]
        XCTAssertTrue(forest.waitForExistence(timeout: 10))
        forest.tap()
        let save = app.buttons["save"]
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        save.tap()
        let alert = app.alerts["Save Mix"]
        XCTAssertTrue(alert.waitForExistence(timeout: 3))
        XCTAssertEqual(alert.textFields.firstMatch.value as? String, "Forest 2")
        alert.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", "Save", "save")).firstMatch.tap()
        closePlayer()
        XCTAssertTrue(
            wait(until: (forest.value as? String ?? "").contains("Mixes: Forest 2"), timeout: 3),
            forest.value as? String ?? "")
    }

    private func closePlayer() {
        let close = app.buttons["closePlayer"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        close.tap()
        XCTAssertTrue(wait(until: !close.exists, timeout: 3))
    }

    private func wait(until condition: @autoclosure () -> Bool, timeout: TimeInterval) -> Bool {
        let end = Date.now.addingTimeInterval(timeout)
        while Date.now < end {
            if condition() { return true }
            RunLoop.current.run(until: Date.now.addingTimeInterval(0.2))
        }
        return condition()
    }
}
