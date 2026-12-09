import CoreGraphics
import Testing

@testable import Common

/// A motion with Relax's eight pages, as on the first launch.
@MainActor
private func relaxMotion(arrivalDelay: Duration = .milliseconds(160)) -> ListenMotion {
    let motion = ListenMotion(arrivalDelay: arrivalDelay)
    motion.streams = [.relax: pageIDs("r", 8), .focus: pageIDs("f", 9), .sleep: pageIDs("s", 8)]
    return motion
}

/// `count` Scene ids that start with `prefix`, such as r0, r1 and r2, so no two streams share a Scene.
func pageIDs(_ prefix: String, _ count: Int) -> [String] {
    (0..<count).map { "\(prefix)\($0)" }
}

/// Steps the springs at 120 frames per second until they rest, for at most `seconds`.
@MainActor
private func settle(_ motion: ListenMotion, seconds: Double = 5) {
    for _ in 0..<Int(seconds * 120) where motion.tick(1.0 / 120) {}
}

@MainActor
@Test func aSlowDragUpPastHalfAPageMovesToTheNextPage() {
    let motion = relaxMotion()
    motion.dragChanged(CGSize(width: 0, height: -10))
    motion.dragChanged(CGSize(width: 0, height: -300))
    #expect(abs(motion.position - 300.0 / 520) < 1e-9)
    motion.dragEnded(CGSize(width: 0, height: -300), velocity: CGSize(width: 0, height: -50))
    settle(motion)
    #expect(motion.page == 1)
    #expect(motion.position == 1)
}

@MainActor
@Test func aShortSlowDragSpringsBackToThePage() {
    let motion = relaxMotion()
    motion.dragChanged(CGSize(width: 0, height: -100))
    motion.dragEnded(CGSize(width: 0, height: -100), velocity: CGSize(width: 0, height: -50))
    settle(motion)
    #expect(motion.position == 0)
}

@MainActor
@Test func aFlickMovesOnePageEvenWhenShort() {
    let motion = relaxMotion()
    motion.dragChanged(CGSize(width: 0, height: -40))
    motion.dragEnded(CGSize(width: 0, height: -40), velocity: CGSize(width: 0, height: -1500))
    settle(motion)
    #expect(motion.position == 1)
}

@MainActor
@Test func theStreamStopsAtItsLastPage() {
    let motion = relaxMotion()
    motion.show(page: 7)
    settle(motion)
    motion.dragChanged(CGSize(width: 0, height: -400))
    // Past the end the stream moves less than the finger.
    #expect(motion.position > 7)
    #expect(motion.position < 7 + 400.0 / 520)
    motion.dragEnded(CGSize(width: 0, height: -400), velocity: CGSize(width: 0, height: -1500))
    settle(motion)
    #expect(motion.position == 7)
}

@MainActor
@Test func aDragLocksToTheFirstDirectionPastEightPoints() {
    let motion = relaxMotion()
    motion.dragChanged(CGSize(width: 5, height: -5))
    #expect(motion.position == 0)
    // Mostly sideways at the lock: later vertical movement does not page.
    motion.dragChanged(CGSize(width: 9, height: -2))
    motion.dragChanged(CGSize(width: 9, height: -300))
    #expect(motion.position == 0)
    motion.dragEnded(CGSize(width: 9, height: -300), velocity: .zero)
    settle(motion)
    #expect(motion.position == 0)
}

@MainActor
@Test func aDragCatchesThePageInFlight() {
    let motion = relaxMotion()
    motion.show(page: 3)
    for _ in 0..<6 { motion.tick(1.0 / 120) }
    let caught = motion.position
    #expect(caught > 0 && caught < 3)
    motion.dragChanged(CGSize(width: 0, height: -10))
    for _ in 0..<12 { motion.tick(1.0 / 120) }
    #expect(abs(motion.position - (caught + 10.0 / 520)) < 1e-9)
}

@MainActor
@Test func aPullOfOneHundredTwentyPointsOnTheFirstPageRunsSurpriseMe() {
    let motion = relaxMotion()
    var surprises = 0
    motion.onPullSurprise = { surprises += 1 }
    motion.dragChanged(CGSize(width: 0, height: 10))
    motion.dragChanged(CGSize(width: 0, height: 120))
    // The page stays, and the art follows the pull less and less.
    #expect(motion.position == 0)
    #expect(motion.pull == 120)
    #expect(motion.pullShown > 0 && motion.pullShown < 120)
    motion.dragEnded(CGSize(width: 0, height: 120), velocity: .zero)
    #expect(surprises == 1)
    settle(motion)
    #expect(motion.pull == 0)
}

@MainActor
@Test func aShortPullDoesNotRunSurpriseMe() {
    let motion = relaxMotion()
    var surprises = 0
    motion.onPullSurprise = { surprises += 1 }
    motion.dragChanged(CGSize(width: 0, height: 80))
    motion.dragEnded(CGSize(width: 0, height: 80), velocity: .zero)
    settle(motion)
    #expect(surprises == 0)
    #expect(motion.pull == 0)
    #expect(motion.position == 0)
}

@MainActor
@Test func surpriseMeMovesToItsPickAndThenOpensIt() {
    let motion = relaxMotion(arrivalDelay: .zero)
    var opened = false
    motion.surprise(to: 4) { opened = true }
    #expect(motion.isSurprising)
    // A drag waits while Surprise me moves the stream.
    motion.dragChanged(CGSize(width: 0, height: -300))
    settle(motion)
    #expect(motion.position == 4)
    #expect(opened)
    #expect(!motion.isSurprising)
}

@MainActor
@Test func aPurposeChangeDuringSurpriseMeEndsItSoDragsWorkAgain() {
    let motion = relaxMotion()
    motion.surprise(to: 4) {}
    motion.stepPurpose(1)
    settle(motion)
    #expect(motion.purpose == .focus)
    #expect(!motion.isSurprising)
    motion.dragChanged(CGSize(width: 0, height: -10))
    motion.dragChanged(CGSize(width: 0, height: -300))
    #expect(motion.position > 0)
}

/// A spring that overshoots its page must not bring the page after it on screen, even for one frame.
@MainActor
@Test func aFlickNeverShowsThePageAfterItsTarget() {
    for speed in [400.0, 1500.0, 4000.0] {
        let motion = relaxMotion()
        motion.dragChanged(CGSize(width: 0, height: -40))
        motion.dragEnded(CGSize(width: 0, height: -40), velocity: CGSize(width: 0, height: -speed))
        var overshot = false
        for _ in 0..<600 where motion.tick(1.0 / 120) {
            overshot = overshot || motion.position > 1
            #expect(!motion.shows(page: 2), "speed \(speed): position \(motion.position)")
        }
        #expect(overshot, "speed \(speed): the spring no longer overshoots, so this test checks nothing")
    }
}

/// On the way back up the stream, the page being left stays on screen until the stream reaches the page before it.
@MainActor
@Test func thePageBeingLeftShowsUntilTheStreamArrives() {
    let motion = relaxMotion()
    for _ in 0..<2 {
        motion.dragChanged(CGSize(width: 0, height: -40))
        motion.dragEnded(CGSize(width: 0, height: -40), velocity: CGSize(width: 0, height: -1500))
        settle(motion)
    }
    #expect(motion.position == 2)
    motion.dragChanged(CGSize(width: 0, height: 10))
    motion.dragEnded(CGSize(width: 0, height: 40), velocity: CGSize(width: 0, height: 1500))
    var leftShown = 0
    for _ in 0..<600 where motion.tick(1.0 / 120) {
        guard motion.position > 1.05 else { continue }
        if motion.shows(page: 2) { leftShown += 1 }
        #expect(motion.shows(page: 1))
    }
    #expect(leftShown > 0)
}

@MainActor
@Test func placeSetsThePageAtOnceWithNoFrames() {
    let motion = relaxMotion()
    var frames = 0
    motion.requestFrames = { frames += 1 }
    motion.place(page: 3)

    #expect(motion.position == 3)
    #expect(motion.page == 3)
    #expect(frames == 0)
    #expect(!motion.tick(1.0 / 120))
}

@MainActor
@Test func placeClampsThePageToThePageCount() {
    let motion = relaxMotion()
    motion.place(page: 20)
    #expect(motion.page == 7)
    motion.place(page: -2)
    #expect(motion.page == 0)
}

@MainActor
@Test func aDragHasAnAxisLockFromEightPointsUntilItEnds() {
    let motion = relaxMotion()
    motion.dragChanged(CGSize(width: 3, height: 0))
    #expect(!motion.isDragLocked)
    motion.dragChanged(CGSize(width: 8, height: 0))
    #expect(motion.isDragLocked)
    motion.dragEnded(CGSize(width: 8, height: 0), velocity: .zero)
    #expect(!motion.isDragLocked)
}

@MainActor
@Test func placeDuringSurpriseMeLetsItArriveSoHomeTakesDragsAgain() {
    let motion = relaxMotion(arrivalDelay: .zero)
    var opened = false
    motion.surprise(to: 4) { opened = true }
    motion.place(page: 1)
    settle(motion)
    #expect(opened)
    #expect(!motion.isSurprising)
}

@MainActor
@Test func placeDuringAVerticalDragMovesTheDragToTheNewPage() {
    let motion = relaxMotion()
    motion.dragChanged(CGSize(width: 0, height: -10))
    motion.dragChanged(CGSize(width: 0, height: -100))
    motion.place(page: 5)
    #expect(motion.position == 5)
    motion.dragChanged(CGSize(width: 0, height: -110))
    #expect(abs(motion.position - (5 + 10.0 / 520)) < 1e-9)
    motion.dragEnded(CGSize(width: 0, height: -110), velocity: CGSize(width: 0, height: -20))
    settle(motion)
    #expect(motion.page == 5)
}

@MainActor
@Test func placeCanSetThePageOfAnotherPurpose() {
    let motion = relaxMotion()
    motion.place(page: 2, of: .sleep)
    #expect(motion.page(of: .sleep) == 2)
    #expect(motion.page == 0)
}

@MainActor
@Test func aTouchThatLockedAnAxisStaysLockedUntilTheNextTouchBegins() {
    let motion = relaxMotion()
    #expect(!motion.touchLocked)
    motion.touchBegan()
    motion.dragChanged(CGSize(width: 0, height: 12))
    motion.dragEnded(CGSize(width: 0, height: 12), velocity: .zero)
    #expect(!motion.isDragLocked)
    #expect(motion.touchLocked)
    motion.touchBegan()
    #expect(!motion.touchLocked)
}

@MainActor
@Test func aPressDuringALockedDragDoesNotClearTheLock() {
    let motion = relaxMotion()
    motion.touchBegan()
    motion.dragChanged(CGSize(width: 0, height: 12))
    // A finger that slides off a word and back, or a press that arrives after the drag locked, reports a press.
    motion.touchBegan()
    #expect(motion.touchLocked)
    motion.dragEnded(CGSize(width: 0, height: 12), velocity: .zero)
    #expect(motion.touchLocked)
}
