import XCTest

/// The Noise scene on the simulator: it plays, and Tune shows its three Volumes.
@MainActor
final class NoiseUITests: XCTestCase {
    func testNoisePlaysAndTuneMovesWhiteNoiseUp() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-emptyStore"]
        app.launch()
        defer { app.terminate() }
        app.openScene("noise")
        XCTAssertEqual(app.staticTexts["sceneName"].label, "Noise")
        XCTAssertEqual(app.descendants(matching: .any)["section"].value as? String, "Steady")

        app.buttons["play"].tap()
        XCTAssertEqual(app.buttons["play"].label, "Pause")
        app.buttons["tune"].tap()
        let white = app.sliders["white.volume"]
        XCTAssertTrue(white.waitForExistence(timeout: 2))
        XCTAssertEqual(white.label, "White noise, Volume")
        XCTAssertEqual(volume(app.sliders["white.volume"]), 0)
        XCTAssertEqual(volume(app.sliders["pink.volume"]), 25)
        XCTAssertEqual(volume(app.sliders["brown.volume"]), 60)
        // A noise has no Controls or recordings behind an expand button.
        XCTAssertFalse(app.buttons["white.expand"].exists)

        white.adjust(toNormalizedSliderPosition: 0.5)
        XCTAssertGreaterThan(volume(white), 30)
        XCTAssertEqual(app.buttons["play"].label, "Pause")
    }

    private func volume(_ slider: XCUIElement) -> Int {
        Int((slider.value as? String ?? "").split(separator: " ").first ?? "") ?? -1
    }
}
