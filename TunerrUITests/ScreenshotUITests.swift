import Common
import XCTest

/// Holds the player with the controls shown, with Tune open, at rest and in Sleep, and the Settings screens,
/// while a script on the Mac takes a screenshot of each with `xcrun simctl io`. It runs only when the test
/// runner gets `SCREENSHOT_DIR` (pass `TEST_RUNNER_SCREENSHOT_DIR` to xcodebuild). For each state it writes
/// `<state>.request` there and waits until the script removes it. A request that holds a number asks the script to
/// wait that many seconds before the screenshot, for a state that a gesture holds, such as a drag halfway.
@MainActor
final class ScreenshotUITests: XCTestCase {
    func testPlayerStates() throws {
        guard let path = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] else {
            throw XCTSkip("Set TEST_RUNNER_SCREENSHOT_DIR to take the screenshots")
        }
        let folder = URL(filePath: path)
        XCUIDevice.shared.appearance = .light
        let app = XCUIApplication()
        app.launchArguments = ["-emptyStore"]
        app.launch()
        app.openScene("forest")
        app.buttons["play"].tap()
        try capture("controls", in: folder)
        app.buttons["tune"].tap()
        app.buttons["birds.expand"].tap()
        try capture("tune", in: folder)
        app.buttons["tuneDone"].tap()
        sleep(6)
        try capture("rest", in: folder)
        app.buttons["play"].tap()
        app.buttons["purpose"].tap()
        app.buttons["Sleep"].tap()
        try capture("sleep", in: folder)
    }

    /// Each Scene's art in each Purpose. `SCREENSHOT_SUFFIX` goes at the end of each name, for example `-reduced` for
    /// a run with Reduce Motion on.
    func testArtOfEveryScene() throws {
        guard let path = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] else {
            throw XCTSkip("Set TEST_RUNNER_SCREENSHOT_DIR to take the screenshots")
        }
        let folder = URL(filePath: path)
        let suffix = ProcessInfo.processInfo.environment["SCREENSHOT_SUFFIX"] ?? ""
        XCUIDevice.shared.appearance = .light
        let app = XCUIApplication()
        app.launchArguments = ["-showTestPanel", "NO"]
        app.launch()
        for scene in bundledCatalog.scenes.map(\.id) {
            app.openScene(scene)
            app.buttons["play"].tap()
            for purpose in ["Relax", "Focus", "Sleep"] {
                app.buttons["purpose"].tap()
                // A Purpose that does not fit the Scene is disabled in the menu.
                let item = app.buttons[purpose]
                guard item.waitForExistence(timeout: 2), item.isEnabled else {
                    app.buttons["purpose"].tap()
                    continue
                }
                item.tap()
                try capture("\(scene)-\(purpose.lowercased())\(suffix)", in: folder)
            }
            app.goHome()
        }
    }

    /// Lofi's page in the Relax stream and its player as it starts to play. The script sets light or dark mode with
    /// `xcrun simctl ui`; `SCREENSHOT_SUFFIX` goes at the end of each name, for example `-dark`.
    func testLofiHomeAndPlayer() throws {
        guard let path = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] else {
            throw XCTSkip("Set TEST_RUNNER_SCREENSHOT_DIR to take the screenshots")
        }
        let folder = URL(filePath: path)
        let suffix = ProcessInfo.processInfo.environment["SCREENSHOT_SUFFIX"] ?? ""
        let app = XCUIApplication()
        app.launchArguments = ["-emptyStore", "-showTestPanel", "NO"]
        app.launch()
        XCTAssertTrue(app.currentPage.waitForExistence(timeout: 10))
        for _ in bundledCatalog.scenes.indices where app.currentPage.identifier != "page.lofi" {
            app.swipeUp()
            _ = app.waitForPage(other: app.currentPage.identifier)
        }
        XCTAssertEqual(app.currentPage.identifier, "page.lofi")
        try capture("lofi-home\(suffix)", in: folder)
        app.openScene("lofi")
        app.buttons["play"].tap()
        try capture("lofi-player\(suffix)", in: folder)
    }

    /// Lounge's page in the Relax stream, its player as it starts to play and its Tune sheet. The script sets light or
    /// dark mode as for `testLofiHomeAndPlayer`.
    func testLoungeHomePlayerAndTune() throws {
        guard let path = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] else {
            throw XCTSkip("Set TEST_RUNNER_SCREENSHOT_DIR to take the screenshots")
        }
        let folder = URL(filePath: path)
        let suffix = ProcessInfo.processInfo.environment["SCREENSHOT_SUFFIX"] ?? ""
        let app = XCUIApplication()
        app.launchArguments = ["-emptyStore", "-showTestPanel", "NO"]
        app.launch()
        XCTAssertTrue(app.currentPage.waitForExistence(timeout: 10))
        for _ in bundledCatalog.scenes.indices where app.currentPage.identifier != "page.lounge" {
            app.swipeUp()
            _ = app.waitForPage(other: app.currentPage.identifier)
        }
        XCTAssertEqual(app.currentPage.identifier, "page.lounge")
        try capture("lounge-home\(suffix)", in: folder)
        app.openScene("lounge")
        app.buttons["play"].tap()
        try capture("lounge-player\(suffix)", in: folder)
        app.buttons["tune"].tap()
        XCTAssertTrue(app.sliders["Tempo"].firstMatch.waitForExistence(timeout: 2))
        try capture("lounge-tune\(suffix)", in: folder)
    }

    /// Jam's page in the Relax stream, its player as it starts to play and its Tune sheet. The script sets light or
    /// dark mode as for `testLofiHomeAndPlayer`.
    func testJamHomePlayerAndTune() throws {
        guard let path = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] else {
            throw XCTSkip("Set TEST_RUNNER_SCREENSHOT_DIR to take the screenshots")
        }
        let folder = URL(filePath: path)
        let suffix = ProcessInfo.processInfo.environment["SCREENSHOT_SUFFIX"] ?? ""
        let app = XCUIApplication()
        app.launchArguments = ["-emptyStore", "-showTestPanel", "NO"]
        app.launch()
        XCTAssertTrue(app.currentPage.waitForExistence(timeout: 10))
        for _ in bundledCatalog.scenes.indices where app.currentPage.identifier != "page.jam" {
            app.swipeUp()
            _ = app.waitForPage(other: app.currentPage.identifier)
        }
        XCTAssertEqual(app.currentPage.identifier, "page.jam")
        try capture("jam-home\(suffix)", in: folder)
        app.openScene("jam")
        app.buttons["play"].tap()
        try capture("jam-player\(suffix)", in: folder)
        app.buttons["tune"].tap()
        XCTAssertTrue(app.sliders["Tempo"].firstMatch.waitForExistence(timeout: 2))
        try capture("jam-tune\(suffix)", in: folder)
    }

    /// Techno's page in the Relax stream, its player as it starts to play, and its Tune panel with the Chords row open.
    /// `SCREENSHOT_SUFFIX` goes at the end of each name, for example `-dark`.
    func testTechnoHomePlayerAndTune() throws {
        guard let path = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] else {
            throw XCTSkip("Set TEST_RUNNER_SCREENSHOT_DIR to take the screenshots")
        }
        let folder = URL(filePath: path)
        let suffix = ProcessInfo.processInfo.environment["SCREENSHOT_SUFFIX"] ?? ""
        let app = XCUIApplication()
        app.launchArguments = ["-emptyStore", "-showTestPanel", "NO"]
        app.launch()
        XCTAssertTrue(app.currentPage.waitForExistence(timeout: 10))
        for _ in bundledCatalog.scenes.indices where app.currentPage.identifier != "page.techno" {
            app.swipeUp()
            _ = app.waitForPage(other: app.currentPage.identifier)
        }
        XCTAssertEqual(app.currentPage.identifier, "page.techno")
        try capture("home\(suffix)", in: folder)
        app.openScene("techno")
        app.buttons["play"].tap()
        try capture("player\(suffix)", in: folder)
        app.buttons["tune"].tap()
        XCTAssertTrue(app.buttons["stab.expand"].waitForExistence(timeout: 3))
        app.buttons["stab.expand"].tap()
        try capture("tune\(suffix)", in: folder)
    }

    /// Kalimba's page in the Relax stream, its player as it starts to play, and its Tune panel with the pad row open.
    /// `SCREENSHOT_SUFFIX` goes at the end of each name, for example `-dark`.
    func testKalimbaHomePlayerAndTune() throws {
        guard let path = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] else {
            throw XCTSkip("Set TEST_RUNNER_SCREENSHOT_DIR to take the screenshots")
        }
        let folder = URL(filePath: path)
        let suffix = ProcessInfo.processInfo.environment["SCREENSHOT_SUFFIX"] ?? ""
        let app = XCUIApplication()
        app.launchArguments = ["-emptyStore", "-showTestPanel", "NO"]
        app.launch()
        XCTAssertTrue(app.currentPage.waitForExistence(timeout: 10))
        for _ in bundledCatalog.scenes.indices where app.currentPage.identifier != "page.kalimba" {
            app.swipeUp()
            _ = app.waitForPage(other: app.currentPage.identifier)
        }
        XCTAssertEqual(app.currentPage.identifier, "page.kalimba")
        try capture("home\(suffix)", in: folder)
        app.openScene("kalimba")
        app.buttons["play"].tap()
        try capture("player\(suffix)", in: folder)
        app.buttons["tune"].tap()
        XCTAssertTrue(app.buttons["pad.expand"].waitForExistence(timeout: 3))
        app.buttons["pad.expand"].tap()
        try capture("tune\(suffix)", in: folder)
    }

    /// Drift's page in the Relax stream, its player as it starts to play, and its Tune panel with the Pads row open.
    /// `SCREENSHOT_SUFFIX` goes at the end of each name, for example `-dark`.
    func testDriftHomePlayerAndTune() throws {
        guard let path = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] else {
            throw XCTSkip("Set TEST_RUNNER_SCREENSHOT_DIR to take the screenshots")
        }
        let folder = URL(filePath: path)
        let suffix = ProcessInfo.processInfo.environment["SCREENSHOT_SUFFIX"] ?? ""
        let app = XCUIApplication()
        app.launchArguments = ["-emptyStore", "-showTestPanel", "NO"]
        app.launch()
        XCTAssertTrue(app.currentPage.waitForExistence(timeout: 10))
        for _ in bundledCatalog.scenes.indices where app.currentPage.identifier != "page.drift" {
            app.swipeUp()
            _ = app.waitForPage(other: app.currentPage.identifier)
        }
        XCTAssertEqual(app.currentPage.identifier, "page.drift")
        try capture("home\(suffix)", in: folder)
        app.openScene("drift")
        app.buttons["play"].tap()
        try capture("player\(suffix)", in: folder)
        app.buttons["tune"].tap()
        XCTAssertTrue(app.buttons["pad.expand"].waitForExistence(timeout: 3))
        app.buttons["pad.expand"].tap()
        try capture("tune\(suffix)", in: folder)
    }

    /// The Scenes in `SCREENSHOT_SCENES`, separated by commas, in each Purpose: the Scene's page on Home, its player as
    /// it starts to play and its player at rest. A Scene that is not in a Purpose's stream opens from All scenes. It keeps the simulator's appearance, so a run for each
    /// appearance names it with `SCREENSHOT_SUFFIX`, such as `-dark`.
    func testHomeAndPlayerOfScenes() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["SCREENSHOT_DIR"], let list = environment["SCREENSHOT_SCENES"] else {
            throw XCTSkip("Set TEST_RUNNER_SCREENSHOT_DIR and TEST_RUNNER_SCREENSHOT_SCENES to take the screenshots")
        }
        let folder = URL(filePath: path)
        let suffix = environment["SCREENSHOT_SUFFIX"] ?? ""
        let scenes = list.split(separator: ",").map(String.init)
        for purpose in Purpose.allCases {
            let name = "\(purpose)"
            let app = XCUIApplication()
            app.launchArguments = ["-emptyStore", "-showTestPanel", "NO", "-homePurpose", name]
            app.launch()
            XCTAssertTrue(app.currentPage.waitForExistence(timeout: 10))
            for scene in expectedStream(purpose) where scenes.contains(scene) {
                for _ in bundledCatalog.scenes.indices where app.currentPage.identifier != "page.\(scene)" {
                    app.swipeUp()
                    _ = app.waitForPage(other: app.currentPage.identifier)
                }
                XCTAssertEqual(app.currentPage.identifier, "page.\(scene)")
                try capture("\(scene)-\(name)-home\(suffix)", in: folder)
                app.currentPage.tap()
                XCTAssertTrue(app.buttons["play"].waitForExistence(timeout: 10))
                try capture("\(scene)-\(name)-player\(suffix)", in: folder)
                sleep(6)
                try capture("\(scene)-\(name)-rest\(suffix)", in: folder)
                app.buttons["closePlayer"].tap()
            }
            // A Scene that is not in this Purpose's stream opens from All scenes.
            for scene in scenes where !expectedStream(purpose).contains(scene) {
                app.openScene(scene)
                app.buttons["play"].tap()
                try capture("\(scene)-\(name)-player\(suffix)", in: folder)
                sleep(6)
                try capture("\(scene)-\(name)-rest\(suffix)", in: folder)
                app.goHome()
            }
            app.terminate()
        }
    }

    /// Night meadow with the owl calling often, Rain storm in Sleep with frequent thunder, and Campfire, each held for
    /// a video: the script records while `<state>-video.request` exists.
    func testDetailScenarios() throws {
        guard let path = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] else {
            throw XCTSkip("Set TEST_RUNNER_SCREENSHOT_DIR to take the screenshots")
        }
        let folder = URL(filePath: path)
        let suffix = ProcessInfo.processInfo.environment["SCREENSHOT_SUFFIX"] ?? ""
        XCUIDevice.shared.appearance = .light
        let app = XCUIApplication()
        app.launchArguments = ["-showTestPanel", "NO"]
        app.launch()
        for (scene, element, purpose) in [
            ("night", "owl", "Relax"), ("rain", "thunder", "Sleep"), ("campfire", "pops", "Relax"),
        ] {
            app.openScene(scene)
            app.buttons["play"].tap()
            app.buttons["purpose"].tap()
            app.buttons[purpose].tap()
            app.buttons["tune"].tap()
            app.buttons["\(element).expand"].tap()
            app.sliders["\(element).amount"].adjust(toNormalizedSliderPosition: 1)
            app.buttons["tuneDone"].tap()
            try capture("\(scene)-video\(suffix)", in: folder, timeout: 90)
            app.goHome()
        }
    }

    /// Home after the player closes on Forest that plays: Forest's page, which says Playing, and the third page with the
    /// open row. It keeps the simulator's appearance, so a run for each appearance names it with `SCREENSHOT_SUFFIX`,
    /// such as `-dark`.
    func testHomeDockWhilePlaying() throws {
        guard let path = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] else {
            throw XCTSkip("Set TEST_RUNNER_SCREENSHOT_DIR to take the screenshots")
        }
        let folder = URL(filePath: path)
        let suffix = ProcessInfo.processInfo.environment["SCREENSHOT_SUFFIX"] ?? ""
        let app = XCUIApplication()
        app.launchArguments = ["-emptyStore", "-showTestPanel", "NO"]
        app.launch()
        app.openScene("forest")
        app.buttons["play"].tap()
        app.goHome()
        XCTAssertTrue(app.buttons["nowPlaying"].waitForExistence(timeout: 5))
        try capture("forest-playing\(suffix)", in: folder)
        app.swipeUp()
        XCTAssertTrue(app.buttons["page.rain"].waitForExistence(timeout: 3))
        app.swipeUp()
        XCTAssertTrue(app.buttons["page.tent"].waitForExistence(timeout: 3))
        try capture("dock-page3\(suffix)", in: folder)
    }

    func testSettingsScreens() throws {
        guard let path = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] else {
            throw XCTSkip("Set TEST_RUNNER_SCREENSHOT_DIR to take the screenshots")
        }
        let folder = URL(filePath: path)
        XCUIDevice.shared.appearance = .light
        let app = XCUIApplication()
        app.launchArguments = ["-showTestPanel", "NO"]
        app.launch()
        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: 10))
        app.buttons["settings"].tap()
        try capture("settings", in: folder)
        app.buttons["credits"].tap()
        try capture("credits", in: folder)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["about"].tap()
        try capture("about", in: folder)
        app.navigationBars.buttons.firstMatch.tap()
        let toggle = app.switches["showTestPanel"]
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        app.navigationBars.buttons.firstMatch.tap()
        app.openScene("forest")
        try capture("testPanelButton", in: folder)
        app.goHome()
        app.buttons["settings"].tap()
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
    }

    /// Home with the kind row: the first launch on Relax with the hint, Relax with Music lit, Focus with Music and
    /// Sleep with Nature at rest, and a drag held halfway from Relax to Focus. It keeps the simulator's appearance, so a
    /// run for each appearance names it with `SCREENSHOT_SUFFIX`, such as `-dark`.
    func testHomeKindRow() throws {
        guard let path = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] else {
            throw XCTSkip("Set TEST_RUNNER_SCREENSHOT_DIR to take the screenshots")
        }
        let folder = URL(filePath: path)
        let suffix = ProcessInfo.processInfo.environment["SCREENSHOT_SUFFIX"] ?? ""
        let app = XCUIApplication()
        app.launchArguments = ["-emptyStore", "-showTestPanel", "NO"]
        app.launch()
        XCTAssertTrue(app.buttons["page.forest"].waitForExistence(timeout: 10))
        try capture("kinds-relax-first\(suffix)", in: folder)
        app.buttons["kind.music"].tap()
        try capture("kinds-relax-music\(suffix)", in: folder)
        app.buttons["kind.all"].tap()
        // The script waits the delay in the request, so it takes this one while the drag holds still halfway.
        try request("kinds-relax-drag\(suffix)", in: folder, delay: 1.6)
        let width = app.windows.firstMatch.frame.width
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: width * 0.8, dy: 300))
        start.press(
            forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: -width * 0.5, dy: 0)),
            withVelocity: XCUIGestureVelocity(300), thenHoldForDuration: 3)
        try waitForScreenshot("kinds-relax-drag\(suffix)", in: folder)
        XCTAssertTrue(app.buttons["purposeWord.focus"].waitForExistence(timeout: 3))
        app.buttons["kind.music"].tap()
        try capture("kinds-focus-music\(suffix)", in: folder)
        app.swipeLeft()
        XCTAssertTrue(app.buttons["kind.nature"].waitForExistence(timeout: 3))
        sleep(1)
        app.buttons["kind.nature"].tap()
        try capture("kinds-sleep-nature\(suffix)", in: folder)
    }

    private func capture(_ state: String, in folder: URL, timeout: Double = 15) throws {
        sleep(1)
        try request(state, in: folder)
        try waitForScreenshot(state, in: folder, timeout: timeout)
    }

    /// Asks the script on the Mac for a screenshot of `state`, and does not wait for it. The request holds `delay`, the
    /// seconds that the script waits before the screenshot.
    private func request(_ state: String, in folder: URL, delay: Double? = nil) throws {
        try Data((delay.map { "\($0)" } ?? "").utf8).write(to: folder.appending(path: "\(state).request"))
    }

    /// Waits until the script has taken the screenshot of `state`.
    private func waitForScreenshot(_ state: String, in folder: URL, timeout: Double = 15) throws {
        let request = folder.appending(path: "\(state).request")
        let end = Date.now.addingTimeInterval(timeout)
        while FileManager.default.fileExists(atPath: request.path()), Date.now < end {
            RunLoop.current.run(until: Date.now.addingTimeInterval(0.2))
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: request.path()), "No screenshot of \(state)")
    }
}
