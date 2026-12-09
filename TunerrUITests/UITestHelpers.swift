import Common
import XCTest

private final class BundleToken {}

/// The Scenes that the app bundles, read through the app's own catalog from the copy of `Resources/Scenes` in the
/// test bundle, so a new Scene file needs no edit in the UI tests. The test bundle has no audio, so the catalog hides
/// no Scene; the UI tests need the recordings.
let bundledCatalog = try! SceneCatalog(folder: Bundle(for: BundleToken.self).resourceURL!.appending(path: "Scenes"))

/// The Scene ids of Home's stream for `purpose`, in the app's stream order.
func expectedStream(_ purpose: Purpose) -> [String] {
    ListenStream.scenes(for: purpose, in: bundledCatalog.scenes).map(\.id)
}

/// The Scenes of Home's stream for `purpose` with only `kind`, in the app's stream order. Nil is All.
func expectedStream(_ purpose: Purpose, kind: SceneKind?) -> [SceneSummary] {
    ListenStream.scenes(for: purpose, kind: kind, in: bundledCatalog.scenes)
}

extension XCUIApplication {
    /// Opens a Scene from All scenes and waits for its player. Opening plays the Scene; the helper pauses it, so each
    /// test starts from a paused Scene.
    @MainActor
    func openScene(_ id: String) {
        let cell = buttons["scene.\(id)"]
        if !cell.exists {
            let allScenes = buttons["allScenes"]
            XCTAssertTrue(allScenes.waitForExistence(timeout: 10))
            allScenes.tap()
        }
        XCTAssertTrue(cell.waitForExistence(timeout: 5))
        cell.tap()
        let play = buttons["play"]
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        // Playback can start a moment after the player shows, so wait for it before the pause.
        XCTAssertTrue(play.waitFor(label: "Pause", timeout: 5), "the Scene did not start to play")
        play.tap()
        XCTAssertTrue(play.waitFor(label: "Play", timeout: 5), "the Scene did not pause")
    }

    /// Closes the player, if it is open, and goes back to Home.
    @MainActor
    func goHome() {
        if buttons["closePlayer"].exists { buttons["closePlayer"].tap() }
        for _ in 0..<3 where navigationBars.buttons.firstMatch.exists {
            navigationBars.buttons.firstMatch.tap()
        }
    }

    /// The page of Home's stream that shows, by its accessibility identifier, such as "page.forest".
    @MainActor
    var currentPage: XCUIElement {
        buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'page.'")).firstMatch
    }

    /// The Scene ids of Home's stream, from the current page down: it swipes up until the page stays the same.
    @MainActor
    func streamIDs() -> [String] {
        XCTAssertTrue(currentPage.waitForExistence(timeout: 10))
        var ids = [currentPage.identifier]
        // A stream is never longer than the catalog.
        for _ in bundledCatalog.scenes.indices {
            swipeUp()
            let next = waitForPage(other: ids.last!)
            guard let next else { break }
            ids.append(next)
        }
        return ids.map { String($0.dropFirst("page.".count)) }
    }

    /// Waits for a page other than `page` to show. Nil when the page stays the same.
    @MainActor
    func waitForPage(other page: String, timeout: TimeInterval = 2) -> String? {
        let end = Date.now.addingTimeInterval(timeout)
        while Date.now < end {
            let shown = currentPage
            if shown.exists, shown.identifier != page { return shown.identifier }
            RunLoop.current.run(until: Date.now.addingTimeInterval(0.1))
        }
        return nil
    }
}

extension XCUIElement {
    /// Waits until the element's label is `label`, and returns false after `timeout` seconds.
    @MainActor
    func waitFor(label: String, timeout: TimeInterval) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", label), object: self)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }
}
