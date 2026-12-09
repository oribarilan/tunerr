import XCTest

/// The player over Home: it opens from a page, and a drag down on its sky closes it or springs back.
@MainActor
final class PlayerOverlayUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-emptyStore"]
        app.launch()
        let forest = app.buttons["page.forest"]
        XCTAssertTrue(forest.waitForExistence(timeout: 10))
        forest.tap()
        XCTAssertTrue(app.buttons["closePlayer"].waitForExistence(timeout: 10))
        // The player has finished growing.
        sleep(1)
    }

    override func tearDown() async throws {
        app.terminate()
    }

    func testADragDownOfTwoHundredPointsClosesThePlayerIntoItsPage() {
        let start = point(x: 200, y: 170)
        start.press(forDuration: 0.05, thenDragTo: point(x: 200, y: 370))
        XCTAssertTrue(wait(until: !app.buttons["closePlayer"].exists, timeout: 3))
        XCTAssertTrue(app.buttons["page.forest"].isHittable)
    }

    func testASlowDragOfSixtyPointsSpringsBack() {
        let start = point(x: 200, y: 170)
        start.press(
            forDuration: 0.05, thenDragTo: point(x: 200, y: 230), withVelocity: XCUIGestureVelocity(60),
            thenHoldForDuration: 0.5)
        sleep(1)
        XCTAssertTrue(app.buttons["closePlayer"].exists)
        XCTAssertTrue(app.buttons["play"].exists)
        XCTAssertEqual(app.staticTexts["sceneName"].label, "Forest")
    }

    func testTheCloseButtonClosesThePlayerAndTheSceneKeepsPlaying() {
        app.buttons["closePlayer"].tap()
        XCTAssertTrue(wait(until: !app.buttons["closePlayer"].exists, timeout: 3))
        app.buttons["page.forest"].tap()
        XCTAssertTrue(app.buttons["play"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["play"].label, "Pause")
    }

    func testStartingOceanBeachWhileForestPlaysSwitchesWithNoPause() {
        app.buttons["closePlayer"].tap()
        XCTAssertTrue(wait(until: !app.buttons["closePlayer"].exists, timeout: 3))
        for _ in 0..<5 { app.swipeUp() }
        let ocean = app.buttons["page.ocean"]
        XCTAssertTrue(ocean.waitForExistence(timeout: 3))
        ocean.tap()
        let name = app.staticTexts["sceneName"]
        XCTAssertTrue(wait(until: name.exists && name.label == "Ocean beach", timeout: 10))
        XCTAssertEqual(app.buttons["play"].label, "Pause")
        // The 4-second crossfade ends with Ocean beach playing on its own.
        sleep(5)
        XCTAssertEqual(app.buttons["play"].label, "Pause")
        XCTAssertFalse(app.buttons["retry"].exists)
    }

    private func point(x: Double, y: Double) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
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
