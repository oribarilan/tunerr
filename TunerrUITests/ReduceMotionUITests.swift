import XCTest

/// Home with Reduce Motion: a Purpose change and a page change crossfade in place. The layout rules are checked by the
/// unit tests of `ListenLayout`; this test checks them in the app.
@MainActor
final class ReduceMotionUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-emptyStore", "-reduceMotion", "YES"]
        app.launch()
        XCTAssertTrue(app.buttons["page.forest"].waitForExistence(timeout: 10))
    }

    override func tearDown() async throws {
        app.terminate()
    }

    func testASwipeFromRelaxToFocusFadesTheFocusPageInWithNoSlide() {
        let caption = app.buttons["page.forest"].frame
        let screen = app.windows.firstMatch.frame
        app.swipeLeft()
        let focus = app.buttons["purposeWord.focus"]
        XCTAssertTrue(wait(until: focus.isSelected, timeout: 3))
        XCTAssertTrue(
            wait(
                until: (self.app.buttons["page.forest"].value as? String ?? "")
                    .contains("of \(expectedStream(.focus).count)"), timeout: 3))
        XCTAssertEqual(app.buttons["page.forest"].frame.minX, caption.minX, accuracy: 0.5)
        XCTAssertEqual(app.buttons["page.forest"].frame.minY, caption.minY, accuracy: 0.5)
        XCTAssertEqual(focus.frame.midX, screen.midX, accuracy: 1)
    }

    func testAPageChangeShowsTheNextCaptionInTheSamePlace() {
        let caption = app.buttons["page.forest"].frame
        app.swipeUp()
        let rain = app.buttons["page.rain"]
        XCTAssertTrue(rain.waitForExistence(timeout: 3))
        XCTAssertTrue(wait(until: !self.app.buttons["page.forest"].exists, timeout: 3))
        XCTAssertEqual(rain.frame.minY, caption.minY, accuracy: 0.5)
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
