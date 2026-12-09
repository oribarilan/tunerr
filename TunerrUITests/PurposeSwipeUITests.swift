import Common
import XCTest

/// The sideways Purpose swipe on Home: the wrap, the neighbour words, and the drags that change the Purpose or spring
/// back. The sky's blend and the text contrast mid swipe are checked by the unit tests of `ListenMotion` and `HomeInk`.
@MainActor
final class PurposeSwipeUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-emptyStore"]
    }

    override func tearDown() async throws {
        app.terminate()
    }

    func testASwipeLeftFromSleepWrapsToRelax() {
        app.launchArguments += ["-homePurpose", "sleep"]
        launchHome()
        XCTAssertTrue(word("sleep").isSelected)
        app.swipeLeft()
        XCTAssertTrue(waitForPurpose("relax"))
        assertFirstPageCount(of: .relax)
    }

    func testATapOnTheNeighbourWordFocusShowsFocus() {
        launchHome()
        XCTAssertTrue(word("relax").isSelected)
        word("focus").tap()
        XCTAssertTrue(waitForPurpose("focus"))
        assertFirstPageCount(of: .focus)
    }

    func testAHalfWidthDragChangesThePurpose() {
        launchHome()
        let width = app.windows.firstMatch.frame.width
        drag(from: width * 0.75, to: width * 0.25)
        XCTAssertTrue(waitForPurpose("focus"))
    }

    func testAShortSlowDragKeepsThePurpose() {
        launchHome()
        let width = app.windows.firstMatch.frame.width
        drag(from: width * 0.6, to: width * 0.4)
        sleep(1)
        XCTAssertTrue(word("relax").isSelected)
        XCTAssertFalse(word("focus").isSelected)
    }

    /// Sleep has no Library, so a swipe from Library in Focus lands on Sleep's page at Library's index, and the swipe
    /// back lands on Library again.
    func testASwipeFromASceneThatTheNextPurposeLacksAndBackLandsOnTheScene() throws {
        app.launchArguments += ["-homePurpose", "focus"]
        launchHome()
        let focus = expectedStream(.focus)
        let sleep = expectedStream(.sleep)
        let index = try XCTUnwrap(focus.firstIndex(of: "library"))
        XCTAssertFalse(sleep.contains("library"))
        for page in focus[..<index] {
            app.swipeUp()
            XCTAssertNotNil(app.waitForPage(other: "page.\(page)"))
        }
        assertPage("library")
        app.swipeLeft()
        XCTAssertTrue(waitForPurpose("sleep"))
        assertPage(sleep[min(index, sleep.count - 1)])
        app.swipeRight()
        XCTAssertTrue(waitForPurpose("focus"))
        assertPage("library")
    }

    // MARK: Helpers

    /// Checks that the page of Scene `id` shows, with the Scene's name, waiting up to 3 s for it.
    private func assertPage(_ id: String) {
        let page = app.buttons["page.\(id)"]
        XCTAssertTrue(page.waitForExistence(timeout: 3), app.currentPage.debugDescription)
        XCTAssertEqual(page.label, bundledCatalog.scenes.first { $0.id == id }?.title)
    }

    private func launchHome() {
        app.launch()
        XCTAssertTrue(app.buttons["page.forest"].waitForExistence(timeout: 10))
    }

    private func word(_ purpose: String) -> XCUIElement {
        app.buttons["purposeWord.\(purpose)"]
    }

    /// A slow sideways drag across the middle of the sky that holds still before it lifts, so it ends with no flick.
    private func drag(from startX: Double, to endX: Double) {
        let origin = app.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: startX, dy: 300)).press(
            forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: endX, dy: 300)),
            withVelocity: XCUIGestureVelocity(150), thenHoldForDuration: 0.4)
    }

    /// Checks that the first page shows the length of `purpose`'s stream, waiting up to 3 s for it.
    private func assertFirstPageCount(of purpose: Purpose) {
        let stream = expectedStream(purpose)
        let page = app.buttons["page.\(stream[0])"]
        let end = Date.now.addingTimeInterval(3)
        while Date.now < end, !(page.value as? String ?? "").contains("scene 1 of \(stream.count)") {
            RunLoop.current.run(until: Date.now.addingTimeInterval(0.2))
        }
        XCTAssertTrue((page.value as? String ?? "").contains("scene 1 of \(stream.count)"), page.debugDescription)
    }

    private func waitForPurpose(_ purpose: String) -> Bool {
        let end = Date.now.addingTimeInterval(3)
        while Date.now < end {
            if word(purpose).exists, word(purpose).isSelected { return true }
            RunLoop.current.run(until: Date.now.addingTimeInterval(0.2))
        }
        return false
    }
}
