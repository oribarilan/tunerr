import PlayerLayout
import XCTest

/// The player scenarios on the simulator, with the bundled Forest.
@MainActor
final class PlayerUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.appearance = .light
        app = XCUIApplication()
        app.launchArguments = ["-emptyStore"]
        app.launch()
        app.openScene("forest")
    }

    override func tearDown() async throws {
        app.terminate()
    }

    func testPlayAndPauseAndTheForestShowsNoDialSliders() {
        XCTAssertEqual(app.buttons["play"].label, "Play")
        XCTAssertEqual(app.sliders.count, 0)
        let play = app.buttons["play"]
        play.tap()
        XCTAssertTrue(wait(until: play.label == "Pause", timeout: 5))
        play.tap()
        XCTAssertTrue(wait(until: play.label == "Play", timeout: 5))
    }

    func testControlsKept() {
        XCTAssertEqual(app.staticTexts["sceneName"].label, "Forest")
        XCTAssertEqual(section.value as? String, "Calm")
        for control in ["play", "purpose", "timer", "remix", "tune"] {
            XCTAssertTrue(app.buttons[control].isHittable, control)
        }
    }

    /// The Purpose is a small label above the Scene name, on its leading edge, and stays in its place when the Purpose
    /// changes.
    func testPurposeLabelAboveTheName() {
        let purpose = app.buttons["purpose"]
        let name = app.staticTexts["sceneName"].frame
        let place = purpose.frame
        XCTAssertTrue(purpose.isHittable)
        XCTAssertEqual(purpose.value as? String, "Relax")
        XCTAssertLessThanOrEqual(place.maxY, name.minY + 0.5)
        XCTAssertEqual(place.minX, name.minX, accuracy: 0.5)

        choose(purpose: "Sleep")
        XCTAssertEqual(purpose.value as? String, "Sleep")
        XCTAssertEqual(purpose.frame.minX, place.minX, accuracy: 0.5)
        XCTAssertEqual(purpose.frame.maxY, place.maxY, accuracy: 0.5)
    }

    /// The places come from the layout constants, which no Scene changes.
    func testSamePlacesFromTheSharedLayout() {
        let screen = app.windows.firstMatch.frame
        let lift = PanelLayout.lift(.controls, screenHeight: screen.height)
        let play = app.buttons["play"].frame
        XCTAssertEqual(play.midX, screen.midX, accuracy: 1)
        XCTAssertEqual(
            play.midY, PanelLayout.crestY(screenHeight: screen.height, lift: lift) - PanelLayout.playAboveCrest,
            accuracy: 1)
        XCTAssertEqual(play.width, PanelLayout.playDiameter, accuracy: 1)

        let bar = ["timer", "remix", "tune", "save"].map { app.buttons[$0].frame }
        // The four buttons share the bar's width, inset 12 points on each side.
        XCTAssertEqual(bar[0].width * 4, screen.width - 24, accuracy: 2)
        for frame in bar {
            XCTAssertEqual(frame.height, PanelLayout.barHeight, accuracy: 1)
            XCTAssertEqual(frame.midY, bar[0].midY, accuracy: 0.5)
            XCTAssertEqual(frame.width, bar[0].width, accuracy: 0.5)
            // The bar sits on the bottom safe area, below the Dials' place.
            XCTAssertGreaterThan(
                frame.minY,
                PanelLayout.crestY(screenHeight: screen.height, lift: lift) + PanelLayout.bodyBelowCrest
                    + PanelLayout.dialsHeight)
            XCTAssertLessThan(frame.maxY, screen.maxY)
        }
    }

    func testRestAndWake() {
        let play = app.buttons["play"]
        let place = play.frame
        play.tap()
        sleep(2)
        XCTAssertTrue(play.isHittable)
        XCTAssertTrue(wait(until: !play.exists || !play.isHittable, timeout: 6))
        XCTAssertFalse(app.buttons["tune"].isHittable)
        XCTAssertTrue(app.staticTexts["sceneName"].exists)
        XCTAssertTrue(section.exists)

        tap(at: CGPoint(x: place.midX, y: place.midY))
        XCTAssertTrue(wait(until: play.exists && play.isHittable, timeout: 3))
        XCTAssertEqual(play.label, "Pause")
        XCTAssertTrue(app.buttons["tune"].isHittable)
    }

    func testPurposeChangeAppliesWhileTheSceneKeepsPlaying() {
        app.buttons["play"].tap()
        choose(purpose: "Focus")
        XCTAssertEqual(app.buttons["purpose"].value as? String, "Focus")
        XCTAssertEqual(app.buttons["play"].label, "Pause")
    }

    func testRemixAndUndoInFocus() {
        app.buttons["play"].tap()
        choose(purpose: "Focus")
        app.buttons["tune"].tap()
        let elements = ["wind", "stream", "birds", "woodpecker"]
        let before = elements.map(volume)

        app.buttons["remix"].tap()
        XCTAssertTrue(wait(until: section.value as? String == "Breezy", timeout: 2))
        // Remix can pick an Element's old volume again, so the test expects only that something changed.
        XCTAssertNotEqual(elements.map(volume), before)
        let birds = volume("birds")
        XCTAssertTrue((30...65).contains(birds), "\(birds)")
        app.buttons["undo"].tap()

        XCTAssertEqual(elements.map(volume), before)
        XCTAssertTrue(wait(until: section.value as? String == "Calm", timeout: 2))
        XCTAssertFalse(app.buttons["undo"].exists)

        app.buttons["remix"].tap()
        for element in elements {
            XCTAssertTrue((30...65).contains(volume(element)), element)
        }
        // Undo goes away after 5 s.
        XCTAssertTrue(wait(until: !app.buttons["undo"].exists, timeout: 7))
    }

    func testResetBringsBackTheDefaultsWithUndo() {
        app.buttons["play"].tap()
        app.buttons["tune"].tap()
        let elements = ["wind", "stream", "birds", "woodpecker"]
        let defaults = elements.map(volume)
        let reset = app.buttons["tuneReset"]
        XCTAssertFalse(reset.isEnabled)

        app.buttons["remix"].tap()
        XCTAssertTrue(wait(until: reset.isEnabled, timeout: 2))
        let remixed = elements.map(volume)
        reset.tap()

        XCTAssertEqual(elements.map(volume), defaults)
        XCTAssertFalse(reset.isEnabled)
        XCTAssertEqual(app.buttons["undo"].label, "Undo reset")
        app.buttons["undo"].tap()

        XCTAssertEqual(elements.map(volume), remixed)
        XCTAssertTrue(reset.isEnabled)
    }

    func testTuneShowsTheElementRowsAndTheirControls() {
        app.buttons["play"].tap()
        app.buttons["tune"].tap()
        XCTAssertTrue(app.sliders["Overall volume"].exists)
        XCTAssertTrue(app.staticTexts["sceneName"].isHittable)
        XCTAssertTrue(section.isHittable)
        app.buttons["birds.expand"].tap()
        XCTAssertEqual(app.sliders["birds.amount"].label, "Birds, How often")
        XCTAssertNotNil(app.sliders["birds.amount"].value as? String)
        XCTAssertTrue(app.sliders["birds.distance"].exists)
        for letter in ["A", "B", "C"] {
            XCTAssertTrue(app.descendants(matching: .any)["birds.recording\(letter)"].exists, letter)
        }
        XCTAssertEqual(app.buttons["play"].label, "Pause")
    }

    func testCloseTuneByDrag() {
        app.buttons["tune"].tap()
        XCTAssertTrue(app.buttons["tuneDone"].waitForExistence(timeout: 2))
        let screen = app.windows.firstMatch.frame
        let crest = PanelLayout.crestY(
            screenHeight: screen.height, lift: PanelLayout.lift(.tune, screenHeight: screen.height))
        let edge = CGPoint(x: screen.width * 0.2, y: crest + 10)

        drag(from: edge, by: 60)
        XCTAssertTrue(app.buttons["tuneDone"].exists)

        drag(from: edge, by: 200)
        XCTAssertTrue(wait(until: !app.buttons["tuneDone"].exists, timeout: 2))
        for control in ["play", "purpose", "remix", "tune"] {
            XCTAssertTrue(app.buttons[control].isHittable, control)
        }

        let controlsCrest = PanelLayout.crestY(
            screenHeight: screen.height, lift: PanelLayout.lift(.controls, screenHeight: screen.height))
        drag(from: CGPoint(x: edge.x, y: controlsCrest + 10), by: -200)
        XCTAssertTrue(app.buttons["tuneDone"].waitForExistence(timeout: 2))
    }

    /// The deeper dusk sky of Relax measures about 0.44 here, and the Sleep night sky about 0.19.
    func testSleepTurnsThePlayerDarkInLightMode() {
        let sky = CGPoint(x: app.windows.firstMatch.frame.midX, y: 300)
        XCTAssertGreaterThan(brightness(at: sky), 0.38)
        choose(purpose: "Sleep")
        sleep(1)
        XCTAssertLessThan(brightness(at: sky), 0.3)
        choose(purpose: "Relax")
        sleep(1)
        XCTAssertGreaterThan(brightness(at: sky), 0.38)
    }

    /// At the largest text size of the head, the Section stands lower than the window's top in Library's art, so the
    /// window moves down below the measured head: just below the Section the screen shows the wall, the same paper as
    /// above the name, and not the Focus sky.
    func testTheWindowStartsBelowTheSectionAtALargeTextSize() {
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        app.launch()
        app.openScene("library")
        choose(purpose: "Focus")
        sleep(1)
        let x = app.windows.firstMatch.frame.width - 100
        let wall = color(at: CGPoint(x: x, y: 100))
        let belowSection = color(at: CGPoint(x: x, y: section.frame.maxY + 3))
        let distance = zip(wall, belowSection).map { abs($0 - $1) }.max() ?? 1
        XCTAssertLessThan(distance, 0.06, "wall \(wall), below the Section \(belowSection)")
    }

    func testFastForwardChangesTheSection() {
        app.buttons["play"].tap()
        app.staticTexts["sceneName"].press(forDuration: 1.2)
        let fastForward = app.switches["fastForward"]
        XCTAssertTrue(fastForward.waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["latestEvent"].exists)
        fastForward.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        XCTAssertEqual(fastForward.value as? String, "1")
        app.buttons["testPanelDone"].tap()

        // Fast-forward ends the Section within 10 s and the next one differs from it.
        XCTAssertTrue(wait(until: section.value as? String != "Calm", timeout: 20))
    }

    // MARK: Helpers

    private var section: XCUIElement { app.descendants(matching: .any)["section"] }

    private func volume(_ element: String) -> Int {
        let value = app.sliders["\(element).volume"].value as? String ?? ""
        return Int(value.split(separator: " ").first ?? "") ?? -1
    }

    private func choose(purpose: String) {
        app.buttons["purpose"].tap()
        let item = app.buttons[purpose]
        XCTAssertTrue(item.waitForExistence(timeout: 2))
        item.tap()
        XCTAssertTrue(wait(until: !item.exists, timeout: 2))
    }

    private func tap(at point: CGPoint) {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y)).tap()
    }

    /// A slow drag, so that only its length decides.
    private func drag(from point: CGPoint, by distance: Double) {
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let start = origin.withOffset(CGVector(dx: point.x, dy: point.y))
        let end = origin.withOffset(CGVector(dx: point.x, dy: point.y + distance))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: 250, thenHoldForDuration: 0.2)
    }

    private func wait(until condition: @autoclosure () -> Bool, timeout: TimeInterval) -> Bool {
        let end = Date.now.addingTimeInterval(timeout)
        while Date.now < end {
            if condition() { return true }
            RunLoop.current.run(until: Date.now.addingTimeInterval(0.2))
        }
        return condition()
    }

    /// The mean red, green and blue of the screen in the 4 x 4 pt square around a point, each from 0 to 1, so the
    /// paper grain averages out.
    private func color(at point: CGPoint) -> [Double] {
        let image = XCUIScreen.main.screenshot().image
        let side = Int(4 * image.scale)
        let square = CGRect(
            x: (point.x - 2) * image.scale, y: (point.y - 2) * image.scale, width: Double(side), height: Double(side))
        guard let crop = image.cgImage?.cropping(to: square) else { return [] }
        var rgba = [UInt8](repeating: 0, count: side * side * 4)
        let context = CGContext(
            data: &rgba, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(crop, in: CGRect(x: 0, y: 0, width: side, height: side))
        return (0..<3).map { channel in
            stride(from: channel, to: rgba.count, by: 4).map { Double(rgba[$0]) }.reduce(0, +)
                / Double(side * side * 255)
        }
    }

    /// The brightness of the screen at a point, from 0 to 1.
    private func brightness(at point: CGPoint) -> Double {
        let image = XCUIScreen.main.screenshot().image
        guard
            let pixel = image.cgImage?.cropping(
                to: CGRect(x: point.x * image.scale, y: point.y * image.scale, width: 1, height: 1))
        else { return -1 }
        var rgba = [UInt8](repeating: 0, count: 4)
        let context = CGContext(
            data: &rgba, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return Double(Int(rgba[0]) + Int(rgba[1]) + Int(rgba[2])) / (3 * 255)
    }
}
