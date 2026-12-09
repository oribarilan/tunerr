import CoreGraphics
import Testing

@testable import Common

// The anchor Scene on Home: what sets it, and the neighbour pages that a swipe maps from it. The streams: Relax has
// Tent and Library, Focus has neither, Sleep has Night but no Tent.
private let relax = ["forest", "rain", "tent", "night", "library"]
private let focus = ["forest", "rain", "ocean"]
private let sleep = ["rain", "night", "cafe", "train", "noise"]

/// Relax on its Library page, the anchor, with the three streams above.
@MainActor
private func onLibrary() -> ListenMotion {
    let motion = ListenMotion()
    motion.streams = [.relax: relax, .focus: focus, .sleep: sleep]
    motion.width = 400
    motion.show(page: 4)
    settle(motion)
    return motion
}

@MainActor
private func settle(_ motion: ListenMotion) {
    for _ in 0..<1200 where motion.tick(1.0 / 120) {}
}

@MainActor
private func swipe(_ motion: ListenMotion, by width: Double, velocity: Double = 0) {
    motion.dragChanged(CGSize(width: width < 0 ? -10 : 10, height: 0))
    motion.dragChanged(CGSize(width: width, height: 0))
    motion.dragEnded(CGSize(width: width, height: 0), velocity: CGSize(width: velocity, height: 0))
    settle(motion)
}

@MainActor
@Test func theFirstStreamsMakeTheFirstPageTheAnchor() {
    let motion = ListenMotion(purpose: .sleep)
    #expect(motion.anchor == nil)
    motion.streams = [.relax: relax, .focus: focus, .sleep: sleep]
    #expect(motion.anchor == "rain")
}

@MainActor
@Test func bothNeighboursShowTheirMappedPageAsSoonAsADragLocksSideways() {
    for direction in [-1.0, 1.0] {
        let motion = onLibrary()
        motion.dragChanged(CGSize(width: 10 * direction, height: 0))
        #expect(motion.page(of: .focus) == 2)
        #expect(motion.page(of: .sleep) == 4)
        #expect(motion.position(of: .focus) == 2)
        motion.dragChanged(CGSize(width: 200 * direction, height: 0))
        #expect(motion.page(of: motion.neighbor) == (direction < 0 ? 2 : 4))
    }
}

@MainActor
@Test func aDragThatSpringsBackKeepsThePageAndTheAnchor() {
    let motion = onLibrary()
    swipe(motion, by: -80)
    #expect(motion.purpose == .relax)
    #expect(motion.page == 4)
    #expect(motion.anchor == "library")
}

@MainActor
@Test func aSwipeAFlickAndAWordTapLandOnTheMappedPageAndKeepTheAnchor() {
    let motion = onLibrary()
    swipe(motion, by: -200)
    #expect(motion.purpose == .focus)
    #expect(motion.page == 2)
    #expect(motion.anchor == "library")
    swipe(motion, by: 40, velocity: 900)
    #expect(motion.purpose == .relax)
    #expect(motion.page == 4)
    motion.stepPurpose(-1)
    // The word tap sets the page before the swipe moves, so the art does not jump when it lands.
    #expect(motion.page(of: .sleep) == 4)
    settle(motion)
    #expect(motion.purpose == .sleep)
    #expect(motion.page == 4)
    #expect(motion.anchor == "library")
}

@MainActor
@Test func aFullLoopOfSwipesComesBackToTheAnchor() {
    let motion = onLibrary()
    for expected in [2, 2, 4] {
        swipe(motion, by: -200)
        #expect(motion.page == expected)
    }
    #expect(motion.purpose == .relax)
}

@MainActor
@Test func aVerticalMoveInTheOtherPurposeMovesTheAnchor() {
    let motion = onLibrary()
    motion.show(page: 2)
    settle(motion)
    swipe(motion, by: -200)
    #expect(motion.page == 2)
    motion.dragChanged(CGSize(width: 0, height: 10))
    motion.dragChanged(CGSize(width: 0, height: 300))
    motion.dragEnded(CGSize(width: 0, height: 300), velocity: .zero)
    settle(motion)
    #expect(motion.page == 1)
    #expect(motion.anchor == "rain")
    swipe(motion, by: 200)
    #expect(motion.purpose == .relax)
    #expect(motion.page == 1)
}

@MainActor
@Test func placeAndSurpriseMeSetTheAnchor() {
    let motion = onLibrary()
    motion.place(page: 3)
    #expect(motion.anchor == "night")
    motion.place(page: 0, of: .sleep)
    #expect(motion.anchor == "night")
    motion.surprise(to: 1) {}
    #expect(motion.anchor == "rain")
}

@MainActor
@Test func aDragThatCatchesThePageInFlightAndGoesSidewaysLetsThePageLand() {
    let motion = onLibrary()
    motion.show(page: 1)
    for _ in 0..<12 { motion.tick(1.0 / 120) }
    #expect(motion.position > 1.2 && motion.position < 3.8)
    swipe(motion, by: -60)
    #expect(motion.purpose == .relax)
    #expect(motion.position == 1)
    #expect(motion.anchor == "rain")
}

/// A scroll that catches a flick to Focus in flight finishes the flick: the stream that the scroll would move is
/// almost hidden, so the touch stays sideways and the anchor stays.
@MainActor
@Test func aScrollThatCatchesAFlickInFlightFinishesTheFlick() {
    let motion = onLibrary()
    motion.dragChanged(CGSize(width: -10, height: 0))
    motion.dragEnded(CGSize(width: -40, height: 0), velocity: CGSize(width: -900, height: 0))
    for _ in 0..<12 { motion.tick(1.0 / 120) }
    #expect(motion.swipe > 0.3)
    motion.dragChanged(CGSize(width: 0, height: -10))
    motion.dragChanged(CGSize(width: 0, height: -300))
    motion.dragEnded(CGSize(width: 0, height: -300), velocity: .zero)
    settle(motion)
    #expect(motion.purpose == .focus)
    #expect(motion.swipe == 0)
    #expect(motion.page == 2)
    #expect(motion.page(of: .relax) == 4)
    #expect(motion.anchor == "library")
}

/// A scroll that catches only the last of a spring back scrolls, and the spring back ends.
@MainActor
@Test func aScrollThatCatchesTheEndOfASpringBackScrolls() throws {
    let motion = onLibrary()
    motion.dragChanged(CGSize(width: -10, height: 0))
    motion.dragChanged(CGSize(width: -80, height: 0))
    motion.dragEnded(CGSize(width: -80, height: 0), velocity: .zero)
    for _ in 0..<600 where abs(motion.swipe) >= 0.005 { motion.tick(1.0 / 120) }
    try #require(motion.swipe != 0 && abs(motion.swipe) < 0.005)
    motion.dragChanged(CGSize(width: 0, height: 10))
    motion.dragChanged(CGSize(width: 0, height: 300))
    motion.dragEnded(CGSize(width: 0, height: 300), velocity: .zero)
    settle(motion)
    #expect(motion.swipe == 0)
    #expect(motion.purpose == .relax)
    #expect(motion.page == 3)
    #expect(motion.anchor == "night")
}

/// Surprise me waits for a swipe to end, so a pick from the old stream never becomes the anchor.
@MainActor
@Test func surpriseMeDoesNothingDuringASwipe() {
    let motion = onLibrary()
    var opened = false
    motion.stepPurpose(1)
    motion.tick(1.0 / 120)
    motion.surprise(to: 1) { opened = true }
    #expect(!motion.isSurprising)
    #expect(motion.anchor == "library")
    settle(motion)
    #expect(motion.purpose == .focus)
    #expect(!opened)
}

/// A sideways drag that catches the pull on its way back lets the pull finish, so the pull indicator and the raised
/// land go away.
@MainActor
@Test func aSidewaysDragThatCatchesThePullLetsThePullEnd() {
    let motion = ListenMotion()
    motion.streams = [.relax: relax, .focus: focus, .sleep: sleep]
    motion.dragChanged(CGSize(width: 0, height: 10))
    motion.dragChanged(CGSize(width: 0, height: 150))
    motion.dragEnded(CGSize(width: 0, height: 150), velocity: .zero)
    for _ in 0..<6 { motion.tick(1.0 / 120) }
    #expect(motion.pull > 20)
    swipe(motion, by: -60)
    #expect(motion.pull == 0)
    #expect(motion.purpose == .relax)
}

/// A pull from the second page to past the first, when Surprise me does not run, leaves the stream on the first page.
/// A later swipe keeps it there, and the first page is the anchor.
@MainActor
@Test func aPullThatEndsWithNoSurpriseLeavesTheFirstPageAndItsAnchor() {
    let motion = ListenMotion()
    motion.streams = [.relax: relax, .focus: focus, .sleep: sleep]
    motion.show(page: 1)
    settle(motion)
    motion.dragChanged(CGSize(width: 0, height: 10))
    motion.dragChanged(CGSize(width: 0, height: 670))
    motion.dragEnded(CGSize(width: 0, height: 670), velocity: .zero)
    settle(motion)
    #expect(motion.position == 0)
    #expect(motion.anchor == "forest")
    swipe(motion, by: -60)
    #expect(motion.position == 0)
}

/// A kind tap sets the anchor at once, so a swipe that starts during the kind change's fade maps from the Scene that
/// the change lands on, and the change's `place` at the end of the fade keeps that anchor.
@MainActor
@Test func aSwipeDuringAKindChangeMapsFromTheSceneTheChangeLandsOn() {
    let motion = onLibrary()
    motion.setAnchor(scene: "rain")
    motion.dragChanged(CGSize(width: -10, height: 0))
    #expect(motion.page(of: .focus) == 1)
    motion.place(page: 1)
    #expect(motion.anchor == "rain")
    motion.dragChanged(CGSize(width: -200, height: 0))
    motion.dragEnded(CGSize(width: -200, height: 0), velocity: .zero)
    settle(motion)
    #expect(motion.purpose == .focus)
    #expect(motion.page == 1)
}
