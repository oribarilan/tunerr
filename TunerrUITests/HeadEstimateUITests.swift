import SwiftUI
import XCTest

/// The app's head estimate, which places the window before SwiftUI measures the head, matches the measured head.
@MainActor
final class HeadEstimateUITests: XCTestCase {
    /// At the largest text size of the head, "Rain on a tent" wraps to two lines on a 393 pt wide iPhone. On a wider
    /// one it stays on one line, and the estimate still has to match.
    func testTheEstimateMatchesTheMeasuredHeadForRainOnATent() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-emptyStore", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL",
        ]
        app.launch()
        app.openScene("tent")
        let width = app.windows.firstMatch.frame.width
        let measured = app.descendants(matching: .any)["section"].frame.maxY
        let estimate = HeadEstimate.bottom(title: "Rain on a tent", screenWidth: width, typeSize: .accessibility2)
        let oneLine = HeadEstimate.bottom(title: "Rain", screenWidth: width, typeSize: .accessibility2)

        XCTAssertEqual(estimate, measured, accuracy: 1)
        if width <= 393 { XCTAssertGreaterThan(estimate - oneLine, 30, "The name wraps") }
        app.terminate()
    }
}
