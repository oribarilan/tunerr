import XCTest

/// The bottom row of Home and the session's Scene on Home: the row stays open on every page, and its tabs switch to
/// My mixes. After the player closes, the row and the Scene's page show whether the Scene plays, and both open its
/// player again with no new start.
@MainActor
final class DockUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-emptyStore"]
        app.launch()
        XCTAssertTrue(app.buttons["page.forest"].waitForExistence(timeout: 10))
    }

    override func tearDown() async throws {
        app.terminate()
    }

    func testTheRowStaysOpenAfterEachPageDownAndPurposeSwipeAndWhileIdle() {
        XCTAssertTrue(isOpen, app.buttons.debugDescription)
        app.swipeUp()
        XCTAssertTrue(app.buttons["page.rain"].waitForExistence(timeout: 3))
        assertOpenNowAndAfterIdle()
        app.swipeUp()
        XCTAssertTrue(app.buttons["page.tent"].waitForExistence(timeout: 3))
        assertOpenNowAndAfterIdle()
        app.swipeLeft()
        XCTAssertTrue(wait(until: self.app.buttons["purposeWord.focus"].isSelected, timeout: 3))
        assertOpenNowAndAfterIdle()
    }

    func testMyMixesShowsSavedAndHistoryAndListenComesBack() {
        app.buttons["tab.mixes"].tap()
        XCTAssertTrue(app.staticTexts["Saved"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["History"].exists)
        app.buttons["tab.listen"].tap()
        XCTAssertTrue(app.buttons["page.forest"].waitForExistence(timeout: 3))
    }

    func testAfterThePlayerClosesTheRowShowsTheSceneAndItsToggleAndATapOpensItsPlayer() {
        XCTAssertFalse(app.buttons["nowPlaying"].exists)
        app.openScene("forest")
        app.buttons["play"].tap()
        app.goHome()
        let slot = app.buttons["nowPlaying"]
        XCTAssertTrue(slot.waitForExistence(timeout: 5))
        XCTAssertEqual(slot.label, "Now playing")
        XCTAssertEqual(slot.value as? String, "Forest")
        XCTAssertFalse(app.buttons["lastPick"].exists)

        let toggle = app.buttons["nowPlayingToggle"]
        XCTAssertEqual(toggle.label, "Pause")
        toggle.tap()
        XCTAssertTrue(wait(until: toggle.label == "Play", timeout: 2))
        XCTAssertFalse(app.buttons["closePlayer"].exists)
        toggle.tap()
        XCTAssertTrue(wait(until: toggle.label == "Pause", timeout: 2))

        // The player opens again on the Scene that plays on.
        slot.tap()
        XCTAssertTrue(app.buttons["closePlayer"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["sceneName"].label, "Forest")
        XCTAssertEqual(app.buttons["play"].label, "Pause")
    }

    func testAPausedSceneOpensAgainPausedFromTheRowOnALaterPage() {
        app.openScene("forest")
        app.buttons["play"].tap()
        app.goHome()
        XCTAssertTrue(app.buttons["nowPlaying"].waitForExistence(timeout: 5))
        app.swipeUp()
        XCTAssertTrue(app.buttons["page.rain"].waitForExistence(timeout: 3))
        XCTAssertTrue(wait(until: self.app.buttons["nowPlayingToggle"].isHittable, timeout: 2))
        app.buttons["nowPlayingToggle"].tap()
        XCTAssertTrue(wait(until: self.app.buttons["nowPlayingToggle"].label == "Play", timeout: 2))
        app.buttons["nowPlaying"].tap()
        XCTAssertTrue(app.buttons["closePlayer"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["sceneName"].label, "Forest")
        XCTAssertEqual(app.buttons["play"].label, "Play")
    }

    func testTheSessionScenesPageSaysPlayingOrPausedAndATapOpensItsPlayerWithNoNewStart() {
        app.openScene("forest")
        app.buttons["play"].tap()
        app.goHome()
        let forest = app.buttons["page.forest"]
        XCTAssertTrue(forest.waitForExistence(timeout: 5))
        XCTAssertTrue(wait(until: self.state(of: forest) == "Playing", timeout: 3), forest.debugDescription)
        app.buttons["nowPlayingToggle"].tap()
        XCTAssertTrue(wait(until: self.state(of: forest) == "Paused", timeout: 3), forest.debugDescription)
        forest.tap()
        XCTAssertTrue(app.buttons["closePlayer"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["sceneName"].label, "Forest")
        XCTAssertEqual(app.buttons["play"].label, "Play")
    }

    /// The row shows Surprise me and the two tabs, and a touch reaches each of them.
    private var isOpen: Bool {
        ["surprise", "tab.listen", "tab.mixes"].allSatisfy { app.buttons[$0].exists && app.buttons[$0].isHittable }
    }

    private func assertOpenNowAndAfterIdle(line: UInt = #line) {
        XCTAssertTrue(isOpen, app.buttons.debugDescription, line: line)
        sleep(5)
        XCTAssertTrue(isOpen, app.buttons.debugDescription, line: line)
    }

    /// The last part of a page's value: "Playing" or "Paused" on the session's Scene.
    /// The playing Scene's page in another Purpose is a plain page: a tap moves the Scene to that Purpose and it plays on.
    func testTheSceneInAnotherPurposeSaysTapToPlayAndATapMovesItThere() {
        app.openScene("forest")
        app.buttons["play"].tap()
        app.goHome()
        XCTAssertTrue(app.buttons["page.forest"].waitForExistence(timeout: 5))
        app.swipeLeft()
        let forest = app.buttons["page.forest"]
        XCTAssertTrue(
            wait(until: forest.exists && self.state(of: forest) != "Playing", timeout: 3), forest.debugDescription)
        forest.tap()
        XCTAssertTrue(app.buttons["closePlayer"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["purpose"].value as? String, "Focus")
        XCTAssertEqual(app.buttons["play"].label, "Pause")
    }

    private func state(of page: XCUIElement) -> String? {
        (page.value as? String)?.components(separatedBy: ". ").last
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
