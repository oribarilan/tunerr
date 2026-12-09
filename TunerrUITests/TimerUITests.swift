import XCTest

/// The sleep timer scenarios on the simulator, with the bundled Forest.
@MainActor
final class TimerUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
        app.openScene("forest")
    }

    override func tearDown() async throws {
        app.terminate()
    }

    func testSetATimerShowsTheMinutesLeftCountingDown() {
        let timer = app.buttons["timer"]
        XCTAssertEqual(timer.value as? String, "Off")
        app.buttons["play"].tap()
        timer.tap()
        let item = app.buttons["timer.30"]
        XCTAssertTrue(item.waitForExistence(timeout: 2))
        item.tap()
        XCTAssertTrue(wait(until: !item.exists, timeout: 2))
        XCTAssertEqual(timer.value as? String, "30 minutes left")

        // The resting controls leave the screen, so a touch brings them back before each look.
        XCTAssertTrue(
            wait(
                until: {
                    self.app.staticTexts["sceneName"].tap()
                    return timer.value as? String == "29 minutes left"
                }(), timeout: 75))
        XCTAssertEqual(app.buttons["play"].label, "Pause")
    }

    func testTimerOffEndsTheTimer() {
        app.buttons["timer"].tap()
        app.buttons["timer.15"].tap()
        XCTAssertTrue(wait(until: app.buttons["timer"].value as? String == "15 minutes left", timeout: 2))
        app.buttons["timer"].tap()
        let off = app.buttons["timer.off"]
        XCTAssertTrue(off.waitForExistence(timeout: 2))
        off.tap()
        XCTAssertTrue(wait(until: app.buttons["timer"].value as? String == "Off", timeout: 2))
    }

    private func wait(until condition: @autoclosure () -> Bool, timeout: TimeInterval) -> Bool {
        let end = Date.now.addingTimeInterval(timeout)
        while Date.now < end {
            if condition() { return true }
            RunLoop.current.run(until: Date.now.addingTimeInterval(0.5))
        }
        return condition()
    }
}
