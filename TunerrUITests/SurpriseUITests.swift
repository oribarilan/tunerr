import Common
import XCTest

/// Surprise me, the pull to surprise and the last pick on Home.
@MainActor
final class SurpriseUITests: XCTestCase {
    private var app: XCUIApplication!
    /// The Scenes that fit Relax.
    private let relaxTitles = ListenStream.scenes(for: .relax, in: bundledCatalog.scenes).map(\.title)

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

    func testTheFirstOpenOffersSurpriseMeAndNoLastPick() {
        XCTAssertTrue(app.buttons["surprise"].isHittable)
        XCTAssertFalse(app.buttons["lastPick"].exists)
    }

    func testTheLastPickAfterForestShowsItAndOneTapStartsIt() {
        app.buttons["page.forest"].tap()
        XCTAssertTrue(app.buttons["closePlayer"].waitForExistence(timeout: 10))
        app.buttons["play"].tap()
        app.buttons["closePlayer"].tap()
        // While the session holds Forest, the row shows it in place of the last pick; the next launch has none.
        XCTAssertTrue(app.buttons["nowPlaying"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["lastPick"].exists)
        app.terminate()
        app.launchArguments = []
        app.launch()
        let lastPick = app.buttons["lastPick"]
        XCTAssertTrue(lastPick.waitForExistence(timeout: 10))
        XCTAssertEqual(lastPick.label, "Play last time's pick, Forest")
        lastPick.tap()
        XCTAssertTrue(app.buttons["play"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["sceneName"].label, "Forest")
        XCTAssertEqual(app.buttons["play"].label, "Pause")
    }

    func testSurpriseMeStartsASceneThatFitsRelax() {
        app.buttons["surprise"].tap()
        let name = app.staticTexts["sceneName"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        XCTAssertTrue(relaxTitles.contains(name.label), name.label)
        XCTAssertEqual(app.buttons["play"].label, "Pause")
    }

    func testAPullDownOfOneHundredTwentyPointsRunsSurpriseMe() {
        let origin = app.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: 200, dy: 300)).press(
            forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: 200, dy: 420)),
            withVelocity: XCUIGestureVelocity(300), thenHoldForDuration: 0.2)
        let name = app.staticTexts["sceneName"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        XCTAssertTrue(relaxTitles.contains(name.label), name.label)
    }
}
