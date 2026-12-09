import XCTest

/// A long play with fast-forward on, one Purpose after another. It runs only when
/// `TEST_RUNNER_SOAK_MINUTES` is set, as the minutes for each Purpose.
@MainActor
final class SoakUITests: XCTestCase {
    func testPlayEachPurposeWithFastForward() throws {
        guard let minutes = ProcessInfo.processInfo.environment["SOAK_MINUTES"].flatMap(Double.init) else {
            throw XCTSkip("Set TEST_RUNNER_SOAK_MINUTES to run the soak.")
        }
        let app = XCUIApplication()
        app.launchArguments = ["-emptyStore"]
        app.launch()
        app.openScene("forest")
        let play = app.buttons["play"]
        let place = play.frame
        play.tap()
        app.staticTexts["sceneName"].press(forDuration: 1.2)
        app.switches["fastForward"].coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        app.buttons["testPanelDone"].tap()

        for purpose in ["Relax", "Focus", "Sleep"] {
            if !app.buttons["purpose"].isHittable {
                app.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: place.midX, dy: place.midY)).tap()
            }
            app.buttons["purpose"].tap()
            app.buttons[purpose].tap()
            NSLog("SOAK start \(purpose)")
            let end = Date().addingTimeInterval(minutes * 60)
            while Date() < end { Thread.sleep(forTimeInterval: 1) }
            NSLog("SOAK end \(purpose)")
        }
    }
}
