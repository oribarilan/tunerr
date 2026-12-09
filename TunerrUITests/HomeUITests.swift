import Common
import XCTest

/// The Listen tab's scenarios on the simulator: the stream, the page down, the first open and the Home buttons.
@MainActor
final class HomeUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-emptyStore"]
    }

    override func tearDown() async throws {
        app.terminate()
    }

    func testFirstOpenShowsTheRelaxStreamAtItsFirstPage() {
        app.launch()
        let forest = app.buttons["page.forest"]
        XCTAssertTrue(forest.waitForExistence(timeout: 10))
        let relax = expectedStream(.relax)
        XCTAssertTrue((forest.value as? String ?? "").contains("scene 1 of \(relax.count)"))
        // The Relax stream has every Scene that fits Relax, in the app's stream order.
        XCTAssertEqual(app.streamIDs(), relax)
    }

    func testSleepStreamHasEverySceneThatFitsSleepAndNoCafeOrLibrary() {
        app.launchArguments += ["-homePurpose", "sleep"]
        app.launch()
        XCTAssertEqual(app.streamIDs(), expectedStream(.sleep))
    }

    func testPageDownShowsTheNextScenesKindNameAndLine() {
        let relax = ListenStream.scenes(for: .relax, in: bundledCatalog.scenes)
        let second = relax[1]
        app.launch()
        XCTAssertTrue(app.buttons["page.\(relax[0].id)"].waitForExistence(timeout: 10))
        app.swipeUp()
        let page = app.buttons["page.\(second.id)"]
        XCTAssertTrue(page.waitForExistence(timeout: 2))
        XCTAssertEqual(page.label, second.title)
        let value = page.value as? String ?? ""
        XCTAssertTrue(value.contains("\(second.kind.title), scene 2 of \(relax.count)"), value)
        XCTAssertTrue(value.contains(second.line), value)
        XCTAssertFalse(app.buttons["page.\(relax[0].id)"].exists)
    }

    func testSettingsOpensFromTheThirdPage() {
        app.launch()
        XCTAssertTrue(app.buttons["page.forest"].waitForExistence(timeout: 10))
        app.swipeUp()
        XCTAssertNotNil(app.waitForPage(other: "page.forest"))
        app.swipeUp()
        XCTAssertNotNil(app.waitForPage(other: "page.rain"))
        app.buttons["settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 2))
    }

    func testAllScenesShowsEverySceneAndATapOpensThePlayer() {
        app.launch()
        XCTAssertTrue(app.buttons["allScenes"].waitForExistence(timeout: 10))
        app.buttons["allScenes"].tap()
        for id in bundledCatalog.scenes.map(\.id) {
            XCTAssertTrue(app.buttons["scene.\(id)"].waitForExistence(timeout: 5), id)
        }
        app.openScene("forest")
        XCTAssertEqual(app.staticTexts["sceneName"].label, "Forest")
        app.goHome()
        XCTAssertTrue(app.buttons["page.forest"].waitForExistence(timeout: 5))
    }

    func testATapOnAPageOpensItsPlayerAndPlaysIt() {
        app.launch()
        let forest = app.buttons["page.forest"]
        XCTAssertTrue(forest.waitForExistence(timeout: 10))
        forest.tap()
        let play = app.buttons["play"]
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        XCTAssertEqual(play.label, "Pause")
        XCTAssertEqual(app.staticTexts["sceneName"].label, "Forest")
    }
}
