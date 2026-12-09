import Common
import XCTest

/// The kind row under the Purpose words on Home: its words, the filter, the page after a kind change, the kind of each
/// Purpose across launches, Surprise me and the last pick with a kind, and a swipe that starts on the row.
@MainActor
final class KindRowUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-emptyStore"]
    }

    override func tearDown() async throws {
        app.terminate()
    }

    // MARK: The row

    func testRelaxRowShowsAllThenItsKindsInOrderWithAllLitAndFullHitAreas() {
        launchHome()
        let words = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'kind.'")).allElementsBoundByIndex
            .sorted { $0.frame.minX < $1.frame.minX }
        let kinds = ListenStream.kinds(for: .relax, in: bundledCatalog.scenes)
        XCTAssertEqual(words.map(\.identifier), ["kind.all"] + kinds.map { "kind.\($0.rawValue)" })
        XCTAssertEqual(words.map(\.label), ["All"] + kinds.map(\.title))
        XCTAssertTrue(word(nil).isSelected)
        for word in words {
            // Frames on fractional points can read a hair under 44.
            XCTAssertGreaterThanOrEqual(word.frame.width, 44 - 0.01, word.identifier)
            XCTAssertGreaterThanOrEqual(word.frame.height, 44 - 0.01, word.identifier)
        }
        for (left, right) in zip(words, words.dropFirst()) {
            XCTAssertLessThanOrEqual(left.frame.maxX, right.frame.minX + 0.5, "\(left.identifier) overlaps")
        }
    }

    func testATapTwentyPointsAboveTheMiddleOfAllLightsAll() {
        launchHome()
        choose(.music)
        word(nil).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: 0, dy: -20))
            .tap()
        XCTAssertTrue(waitFor(word(nil).isSelected))
    }

    // MARK: The filter

    func testMusicInRelaxShowsOnlyTheMusicScenes() {
        launchHome()
        let music = expectedStream(.relax, kind: .music)
        choose(.music)
        XCTAssertTrue(waitFor(self.app.currentPage.identifier == "page.\(music[0].id)"))
        let value = app.currentPage.value as? String ?? ""
        XCTAssertTrue(value.contains("Music, scene 1 of \(music.count)"), value)
        XCTAssertEqual(app.streamIDs(), music.map(\.id))
    }

    func testBackToAllShowsTheFullStream() {
        launchHome()
        let full = expectedStream(.relax, kind: nil)
        let first = expectedStream(.relax, kind: .music)[0]
        choose(.music)
        choose(nil)
        // Back on All, the stream stays on the Music Scene, at its place in the full stream.
        let index = full.firstIndex { $0.id == first.id }!
        XCTAssertTrue(waitFor(self.pageValue(first.id).contains("scene \(index + 1) of \(full.count)")))
        XCTAssertEqual(app.streamIDs(), full[index...].map(\.id))
    }

    /// The kind change lands on the first Music Scene, so the swipe keeps that Scene and Focus shows its page in the
    /// full stream.
    func testAKindInRelaxLeavesFocusOnAll() {
        launchHome()
        choose(.music)
        let first = expectedStream(.relax, kind: .music)[0].id
        app.swipeLeft()
        XCTAssertTrue(waitForPurpose("focus"))
        XCTAssertTrue(waitFor(self.word(nil).isSelected))
        let focus = expectedStream(.focus, kind: nil)
        let index = focus.firstIndex { $0.id == first }!
        XCTAssertTrue(waitFor(self.pageValue(first).contains("scene \(index + 1) of \(focus.count)")))
    }

    // MARK: The page after a kind change

    func testTheSceneStaysWhenTheNewStreamHasIt() {
        launchHome()
        for _ in bundledCatalog.scenes.indices where app.currentPage.identifier != "page.lofi" {
            app.swipeUp()
            _ = app.waitForPage(other: app.currentPage.identifier)
        }
        XCTAssertEqual(app.currentPage.identifier, "page.lofi")
        let music = expectedStream(.relax, kind: .music)
        let index = music.firstIndex { $0.id == "lofi" }!
        choose(.music)
        XCTAssertTrue(waitFor(self.pageValue("lofi").contains("Music, scene \(index + 1) of \(music.count)")))
        XCTAssertEqual(app.currentPage.identifier, "page.lofi")
    }

    func testTheFirstPageShowsWhenTheSceneLeaves() {
        launchHome()
        let music = expectedStream(.relax, kind: .music)
        choose(.music)
        XCTAssertTrue(waitFor(self.app.currentPage.identifier == "page.\(music[0].id)"))
        XCTAssertFalse(app.buttons["page.forest"].exists)
    }

    // MARK: The kind of each Purpose

    func testTwoPurposesKeepTwoKinds() {
        app.launchArguments += ["-homePurpose", "focus"]
        launchHome()
        choose(.music)
        app.swipeLeft()
        XCTAssertTrue(waitForPurpose("sleep"))
        choose(.nature)
        app.swipeRight()
        XCTAssertTrue(waitForPurpose("focus"))
        XCTAssertTrue(waitFor(self.word(.music).isSelected))
        let music = expectedStream(.focus, kind: .music)
        XCTAssertTrue(waitFor(self.pageValue(music[0].id).contains("Music, scene 1 of \(music.count)")))
        app.swipeLeft()
        XCTAssertTrue(waitForPurpose("sleep"))
        XCTAssertTrue(waitFor(self.word(.nature).isSelected))
    }

    func testTheKindIsKeptAfterARelaunch() {
        app.launchArguments += ["-homePurpose", "focus"]
        launchHome()
        choose(.music)
        app.terminate()
        app.launchArguments = ["-homePurpose", "focus"]
        app.launch()
        let music = expectedStream(.focus, kind: .music)
        XCTAssertTrue(app.buttons["page.\(music[0].id)"].waitForExistence(timeout: 10))
        XCTAssertTrue(word(.music).isSelected)
        XCTAssertTrue(pageValue(music[0].id).contains("Music, scene 1 of \(music.count)"))
        XCTAssertEqual(app.streamIDs(), music.map(\.id))
    }

    func testTheFirstLaunchShowsAllInEveryPurpose() {
        launchHome()
        XCTAssertTrue(word(nil).isSelected)
        for purpose in ["focus", "sleep"] {
            app.swipeLeft()
            XCTAssertTrue(waitForPurpose(purpose))
            XCTAssertTrue(waitFor(self.word(nil).isSelected), purpose)
        }
    }

    // MARK: Surprise me and the last pick

    func testSurpriseMeStartsASceneOfTheKind() {
        launchHome()
        choose(.music)
        XCTAssertTrue(waitFor(!self.app.buttons["page.forest"].exists))
        app.buttons["surprise"].tap()
        let name = app.staticTexts["sceneName"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        XCTAssertTrue(expectedStream(.relax, kind: .music).map(\.title).contains(name.label), name.label)
    }

    func testTheLastPickOutsideTheKindStillShowsAndStarts() {
        launchHome()
        app.buttons["page.forest"].tap()
        XCTAssertTrue(app.buttons["closePlayer"].waitForExistence(timeout: 10))
        app.buttons["play"].tap()
        app.buttons["closePlayer"].tap()
        app.terminate()
        app.launchArguments = []
        launchHome()
        choose(.music)
        let lastPick = app.buttons["lastPick"]
        XCTAssertTrue(lastPick.waitForExistence(timeout: 5))
        XCTAssertEqual(lastPick.label, "Play last time's pick, Forest")
        lastPick.tap()
        XCTAssertTrue(app.buttons["play"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["sceneName"].label, "Forest")
    }

    // MARK: The swipe

    func testASwipeThatStartsOnTheRowChangesThePurposeAndNotTheKind() {
        launchHome()
        let width = app.windows.firstMatch.frame.width
        let start = word(.music).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(
            forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: -width * 0.5, dy: 0)),
            withVelocity: XCUIGestureVelocity(150), thenHoldForDuration: 0.4)
        XCTAssertTrue(waitForPurpose("focus"))
        app.swipeRight()
        XCTAssertTrue(waitForPurpose("relax"))
        XCTAssertTrue(waitFor(self.word(nil).isSelected))
        XCTAssertFalse(word(.music).isSelected)
    }

    func testAShortVerticalDragThatStartsOnAWordDoesNotChooseIt() {
        launchHome()
        let start = word(.music).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(
            forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 16)),
            withVelocity: XCUIGestureVelocity(100), thenHoldForDuration: 0.1)
        RunLoop.current.run(until: Date.now.addingTimeInterval(1))
        XCTAssertTrue(word(nil).isSelected)
        XCTAssertFalse(word(.music).isSelected)
        XCTAssertTrue(app.buttons["page.forest"].exists)
    }

    // MARK: Reduce Motion

    func testWithReduceMotionMusicFadesInWithNoSlide() {
        app.launchArguments += ["-reduceMotion", "YES"]
        launchHome()
        let first = expectedStream(.relax, kind: .music)[0]
        choose(.music)
        let page = app.buttons["page.\(first.id)"]
        XCTAssertTrue(page.waitForExistence(timeout: 3))
        let before = page.frame
        RunLoop.current.run(until: Date.now.addingTimeInterval(0.1))
        XCTAssertEqual(page.frame, before)
        XCTAssertTrue(word(.music).isSelected)
    }

    // MARK: Helpers

    private func launchHome() {
        app.launch()
        XCTAssertTrue(app.currentPage.waitForExistence(timeout: 10))
    }

    private func word(_ kind: SceneKind?) -> XCUIElement {
        app.buttons["kind.\(kind?.rawValue ?? "all")"]
    }

    /// Taps the word of `kind` and waits until it is lit.
    private func choose(_ kind: SceneKind?) {
        XCTAssertTrue(word(kind).waitForExistence(timeout: 5))
        word(kind).tap()
        XCTAssertTrue(waitFor(self.word(kind).isSelected), "\(String(describing: kind)) is not lit")
    }

    /// Waits until Home shows `purpose`: its word is selected once the swipe has arrived, so the next swipe starts
    /// from rest and does not catch this one in flight.
    private func waitForPurpose(_ purpose: String) -> Bool {
        waitFor(self.app.buttons["purposeWord.\(purpose)"].isSelected)
    }

    private func pageValue(_ scene: String) -> String {
        app.buttons["page.\(scene)"].value as? String ?? ""
    }

    private func waitFor(_ condition: @autoclosure () -> Bool, timeout: TimeInterval = 3) -> Bool {
        let end = Date.now.addingTimeInterval(timeout)
        while Date.now < end {
            if condition() { return true }
            RunLoop.current.run(until: Date.now.addingTimeInterval(0.2))
        }
        return condition()
    }
}
