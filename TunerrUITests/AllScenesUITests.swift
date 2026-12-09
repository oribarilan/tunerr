import Common
import XCTest

/// All scenes: every Scene with a kind filter, and the player's disabled Purposes with their reasons.
@MainActor
final class AllScenesUITests: XCTestCase {
    private var app: XCUIApplication!
    private let allIDs = bundledCatalog.scenes.map(\.id)

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-emptyStore"]
        app.launch()
        let allScenes = app.buttons["allScenes"]
        XCTAssertTrue(allScenes.waitForExistence(timeout: 10))
        allScenes.tap()
    }

    override func tearDown() async throws {
        app.terminate()
    }

    func testAllScenesShowsEveryVersionOneSceneWithCafeAndLibrary() {
        for id in allIDs {
            XCTAssertTrue(sceneTile(id).waitForExistence(timeout: 3), id)
        }
    }

    func testEveryTileAndKindFitsInsideTheScreenWidth() {
        let width = app.windows.firstMatch.frame.width
        for id in allIDs {
            let tile = sceneTile(id)
            XCTAssertTrue(tile.waitForExistence(timeout: 3), id)
            XCTAssertGreaterThanOrEqual(tile.frame.minX, 0, id)
            XCTAssertLessThanOrEqual(tile.frame.maxX, width, id)
        }
        for title in [SceneKind.allTitle] + SceneKind.allCases.map(\.title) {
            let segment = app.segmentedControls.buttons[title]
            XCTAssertTrue(segment.exists, title)
            XCTAssertGreaterThanOrEqual(segment.frame.minX, 0, title)
            XCTAssertLessThanOrEqual(segment.frame.maxX, width, title)
        }
    }

    /// The art is part of the tile's one accessibility element, so the test reads the screen: just inside each tile's
    /// right edge, near the top, the art's colour shows and not the tile's grey.
    func testTheArtFillsEachTileToItsRightEdge() {
        XCTAssertTrue(sceneTile(allIDs[0]).waitForExistence(timeout: 3))
        let window = app.windows.firstMatch.frame
        let screen = XCUIScreen.main.screenshot().image
        let shown = allIDs.map(sceneTile).filter { $0.frame.maxY <= window.maxY }
        XCTAssertGreaterThanOrEqual(shown.count, 2)
        for tile in shown {
            let edge = CGPoint(x: tile.frame.maxX - 2, y: tile.frame.minY + 24)
            XCTAssertGreaterThan(saturation(of: screen, at: edge), 0.08, tile.identifier)
        }
    }

    func testAKindFilterShowsTheScenesOfThatKindOnly() {
        XCTAssertTrue(sceneTile("forest").waitForExistence(timeout: 3))
        app.buttons["Urban"].tap()
        XCTAssertTrue(wait(until: !self.sceneTile("forest").exists, timeout: 2))
        for id in allIDs {
            XCTAssertEqual(sceneTile(id).exists, ids(of: .urban).contains(id), id)
        }
        app.buttons["Nature"].tap()
        XCTAssertTrue(wait(until: self.sceneTile("forest").exists, timeout: 2))
        XCTAssertEqual(allIDs.filter { sceneTile($0).exists }, ids(of: .nature))
    }

    func testLibraryOpenedFromAllScenesShowsSleepDisabledWithItsReason() {
        app.openScene("library")
        app.buttons["purpose"].tap()
        let sleep = app.buttons["Sleep"]
        XCTAssertTrue(sleep.waitForExistence(timeout: 2))
        XCTAssertFalse(sleep.isEnabled)
        XCTAssertEqual(sleep.value as? String, "Coughs and moving chairs can wake you")
        XCTAssertTrue(app.buttons["Focus"].isEnabled)
    }

    func testCafeOpenedFromAllScenesShowsRelaxDisabledWithItsReason() {
        app.openScene("cafe")
        app.buttons["purpose"].tap()
        let relax = app.buttons["Relax"]
        XCTAssertTrue(relax.waitForExistence(timeout: 2))
        XCTAssertFalse(relax.isEnabled)
        XCTAssertEqual(relax.value as? String, "Voices and clinks keep the mind busy")
    }

    private func ids(of kind: SceneKind) -> [String] {
        bundledCatalog.scenes.filter { $0.kind == kind }.map(\.id)
    }

    /// The HSB saturation of the pixel at `point`, in screen points: 0 for grey, white and black.
    private func saturation(of image: UIImage, at point: CGPoint) -> CGFloat {
        let pixel = CGRect(x: point.x * image.scale, y: point.y * image.scale, width: 1, height: 1)
        guard let crop = image.cgImage?.cropping(to: pixel) else { return 0 }
        var rgba = [UInt8](repeating: 0, count: 4)
        rgba.withUnsafeMutableBytes { bytes in
            let context = CGContext(
                data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(crop, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        let channels = rgba[0..<3].map { CGFloat($0) / 255 }
        guard let high = channels.max(), let low = channels.min(), high > 0 else { return 0 }
        return (high - low) / high
    }

    private func sceneTile(_ id: String) -> XCUIElement {
        app.buttons["scene.\(id)"]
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
