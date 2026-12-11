import PlayerLayout
import XCTest

/// The app-settings scenarios on the simulator: Settings, Credits, Show test panel and About with the Freesound credit.
@MainActor
final class SettingsUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        // Each test starts with Show test panel off, whatever an earlier run stored.
        app.launchArguments = ["-showTestPanel", "NO"]
    }

    override func tearDown() async throws {
        app.terminate()
    }

    func testSettingsShowsTheOtherAudioModeCreditsShowTestPanelAndAbout() {
        openSettings()
        for mode in ["Duck under other audio", "Pause other audio", "Play alongside"] {
            XCTAssertTrue(app.buttons[mode].exists, mode)
        }
        XCTAssertTrue(app.buttons["Pause other audio"].isSelected)
        XCTAssertTrue(app.staticTexts["otherAudioNote"].label.hasPrefix("For this iPhone only."))
        XCTAssertTrue(app.buttons["credits"].exists)
        XCTAssertEqual(app.switches["showTestPanel"].value as? String, "0")
        XCTAssertTrue(app.buttons["about"].exists)
    }

    func testAForestCreditLinksToItsFreesoundPage() {
        openSettings()
        app.buttons["credits"].tap()
        XCTAssertTrue(app.navigationBars["Credits"].waitForExistence(timeout: 2))
        let row = app.descendants(matching: .any)[
            "credit.forest:https://freesound.org/people/bruno.auzet/sounds/714265/"]
        for _ in 0..<10 where !row.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(row.isHittable)
        XCTAssertEqual(row.label, "gusts in a tree, by bruno.auzet, CC0 1.0")
    }

    func testShowTestPanelAddsTheButtonAndMovesNoOtherControl() {
        // The frames are checked at the default text size.
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        app.openScene("forest")
        let play = app.buttons["play"]
        let name = app.staticTexts["sceneName"]
        let places = (play.frame, name.frame)
        XCTAssertFalse(app.buttons["testPanelButton"].exists)

        app.goHome()
        setShowTestPanel(on: true)
        app.navigationBars.buttons.firstMatch.tap()
        app.openScene("forest")
        let button = app.buttons["testPanelButton"]
        XCTAssertTrue(button.isHittable)
        XCTAssertEqual(play.frame, places.0)
        XCTAssertEqual(name.frame, places.1)
        // The button has its own place from the layout constants.
        let screen = app.windows.firstMatch.frame
        XCTAssertEqual(button.frame.minY, PanelLayout.headTop, accuracy: 1)
        XCTAssertEqual(button.frame.maxX, screen.maxX - PanelLayout.sideMargin, accuracy: 1)
        XCTAssertEqual(button.frame.width, PanelLayout.testButtonSize, accuracy: 1)

        // At rest the button hides with the other controls, and a touch brings it back.
        play.tap()
        XCTAssertTrue(wait(until: !play.exists || !play.isHittable, timeout: 8))
        XCTAssertFalse(button.exists && button.isHittable)
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: places.0.midX, dy: places.0.midY)).tap()
        XCTAssertTrue(wait(until: button.exists && button.isHittable, timeout: 3))
        button.tap()
        XCTAssertTrue(app.switches["fastForward"].waitForExistence(timeout: 2))

        // Turn the switch off again, so that the other tests see the player as it ships.
        app.buttons["testPanelDone"].tap()
        app.goHome()
        setShowTestPanel(on: false)
    }

    func testAboutShowsTheNameTheVersionTheNotAMedicalDeviceLineAndTheFreesoundCredit() {
        openSettings()
        app.buttons["about"].tap()
        XCTAssertTrue(app.navigationBars["About"].waitForExistence(timeout: 2))
        // The name and its line are one header, so VoiceOver reads the line once.
        let name = app.descendants(matching: .any)["appName"]
        XCTAssertEqual(name.label, "Tunerr, Silence is overrated.")
        let version = app.descendants(matching: .any)["version"]
        XCTAssertTrue(version.exists)
        XCTAssertTrue("\(version.label) \(version.value ?? "")".contains("1.0.0 (1)"), version.debugDescription)
        let core = app.descendants(matching: .any)["coreVersion"]
        XCTAssertTrue("\(core.label) \(core.value ?? "")".contains("1.0.0"), core.debugDescription)
        XCTAssertTrue(app.staticTexts["The code is open source under the Mozilla Public License 2.0."].exists)
        // A query by a label longer than 128 characters needs a predicate.
        let line =
            "Tunerr plays sounds for relaxing, focusing and sleeping. It is not a medical device and does not "
            + "diagnose or treat any condition."
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == %@", line)).firstMatch.exists)
        // The credit is the last line of About. The query lists the header's two texts last, so it goes by place.
        let texts = app.collectionViews.firstMatch.staticTexts.allElementsBoundByIndex
        let last = texts.max { $0.frame.maxY < $1.frame.maxY }
        XCTAssertEqual(last?.identifier, "freesoundCredit")
        XCTAssertEqual(last?.label, "Sounds from the Freesound community")
    }

    // MARK: Helpers

    private func openSettings() {
        app.launch()
        let settings = app.buttons["settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 2))
    }

    /// Opens Settings from Home and sets the Show test panel switch.
    private func setShowTestPanel(on: Bool) {
        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: 10))
        app.buttons["settings"].tap()
        let toggle = app.switches["showTestPanel"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 2))
        if (toggle.value as? String == "1") != on {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        }
        XCTAssertEqual(toggle.value as? String, on ? "1" : "0")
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
