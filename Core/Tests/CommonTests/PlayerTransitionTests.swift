import CoreGraphics
import Testing

@testable import Common

@MainActor
private func openPlayer(title: CGRect? = nil) -> PlayerTransition {
    let transition = PlayerTransition()
    transition.open(from: CGRect(x: 0, y: 492, width: 402, height: 382), title: title)
    settle(transition)
    return transition
}

@MainActor
private func settle(_ transition: PlayerTransition) {
    for _ in 0..<600 where transition.tick(1.0 / 120) {}
}

@MainActor
@Test func openingGrowsThePlayerFromItsSourceToFullScreen() {
    let transition = PlayerTransition()
    transition.open(from: CGRect(x: 0, y: 492, width: 402, height: 382), title: nil)
    #expect(transition.isPresented)
    #expect(transition.progress == 0)
    for _ in 0..<12 { transition.tick(1.0 / 120) }
    #expect(transition.progress > 0 && transition.progress < 1)
    settle(transition)
    #expect(transition.progress == 1)
}

@MainActor
@Test func aDragDownOfTwoHundredPointsClosesThePlayer() {
    let transition = openPlayer()
    transition.dragChanged(200)
    // The player follows the finger.
    #expect(abs(transition.progress - (1 - 200.0 / 720)) < 1e-9)
    transition.dragEnded(200, velocity: 100)
    #expect(transition.isClosing)
    settle(transition)
    #expect(!transition.isPresented)
    #expect(transition.progress == 0)
}

@MainActor
@Test func aSlowDragOfSixtyPointsSpringsBackOpen() {
    let transition = openPlayer()
    transition.dragChanged(60)
    transition.dragEnded(60, velocity: 50)
    settle(transition)
    #expect(transition.isPresented)
    #expect(transition.progress == 1)
}

@MainActor
@Test func aFastFlickClosesThePlayerEvenWhenShort() {
    let transition = openPlayer()
    transition.dragChanged(40)
    transition.dragEnded(40, velocity: 900)
    settle(transition)
    #expect(!transition.isPresented)
}

@MainActor
@Test func aDragUpLeavesThePlayerOpen() {
    let transition = openPlayer()
    transition.dragChanged(-80)
    #expect(transition.progress == 1)
    transition.dragEnded(-80, velocity: -400)
    settle(transition)
    #expect(transition.isPresented)
}

/// The player leaves once it has shrunk out of sight, instead of waiting while the spring creeps its last percent.
@MainActor
@Test func theCloseEndsOnceThePlayerHasShrunkOutOfSight() {
    let transition = openPlayer()
    transition.close()
    var seconds = 0.0
    while transition.tick(1.0 / 120) { seconds += 1.0 / 120 }
    #expect(!transition.isPresented)
    #expect(transition.progress == 0)
    #expect(seconds < 0.45, "the close took \(seconds) s")
}

/// The player fades as it lands, so its panel never sits on Home's land and then vanishes in one frame.
@MainActor
@Test func thePlayerFadesInTheLastQuarterOfItsShrink() {
    let transition = openPlayer()
    #expect(transition.opacity == 1)
    transition.close()
    var last = 1.0
    while transition.tick(1.0 / 120) {
        #expect(transition.opacity <= last + 1e-9)
        if transition.progress >= PlayerTransition.fadeStart { #expect(transition.opacity == 1) }
        last = transition.opacity
    }
    #expect(last < 0.05)
}

@MainActor
@Test func withReduceMotionThePlayerFadesThroughTheWholeTransition() {
    let transition = PlayerTransition()
    transition.reduceMotion = true
    transition.open(from: nil, title: nil)
    for _ in 0..<6 { transition.tick(1.0 / 120) }
    #expect(transition.opacity == transition.progress)
}

/// The close aims below 0 and ends when the spring reaches 0, so the shown progress gets to 0 at speed: the Scene name
/// and the player land on their place on Home and do not jump the last bit on one frame.
@MainActor
@Test func theCloseLandsOnItsSourceWithNoJumpOnItsLastFrame() {
    for start in [0, 200.0] {
        let transition = openPlayer()
        transition.dragChanged(start)
        let before = transition.progress
        transition.close()
        #expect(abs(transition.progress - before) < 1e-9, "the close started with a jump from \(before)")
        var shown = transition.progress
        var endStep = 0.0
        while transition.tick(1.0 / 120) {
            if shown < 0.02 { endStep = max(endStep, shown - transition.progress) }
            shown = transition.progress
        }
        #expect(!transition.isPresented)
        #expect(endStep < 0.005, "near its source the close moved \(endStep) in one frame")
    }
}

/// In the simulator, Home's own Scene name showed one frame after the player went, so the close holds the player at 0
/// before it removes it: the two names overlap there instead of leaving a frame with no name.
@MainActor
@Test func theCloseHoldsThePlayerLandedBeforeItGoes() {
    // The close button, and a slow release at the bottom of a drag, which starts the close where it ends.
    for drag in [0, PlayerTransition.travel] {
        let transition = openPlayer(title: CGRect(x: 24, y: 550, width: 117, height: 50))
        if drag > 0 {
            transition.dragChanged(drag)
            transition.dragEnded(drag, velocity: 0)
        } else {
            transition.close()
        }
        var landedFrames = 0
        while transition.tick(1.0 / 120) {
            guard transition.isPresented && transition.progress == 0 else { continue }
            landedFrames += 1
            // Both names show on the same place.
            #expect(transition.titleFlies && !transition.titleLeftHome)
        }
        #expect(landedFrames == PlayerTransition.landingHold, "after a drag of \(drag) points")
        #expect(!transition.isPresented)
    }
}

/// The name flies only with a place on Home to fly from and without Reduce Motion. Home hides its copy only once the
/// flying copy has left it, so at 0, as on the frames that a close holds, both show on the same place.
@MainActor
@Test func theNameFliesOnlyFromAPlaceOnHome() {
    let title = CGRect(x: 24, y: 550, width: 117, height: 50)
    for (title, reduceMotion, flies) in [(title, false, true), (nil, false, false), (title, true, false)] {
        let transition = PlayerTransition()
        transition.reduceMotion = reduceMotion
        transition.open(from: CGRect(x: 0, y: 492, width: 402, height: 382), title: title)
        #expect(transition.titleFlies == flies)
        #expect(!transition.titleLeftHome)
        for _ in 0..<12 { transition.tick(1.0 / 120) }
        #expect(transition.titleFlies == flies)
        #expect(transition.titleLeftHome == flies)
        settle(transition)
        #expect(!transition.titleFlies)
    }
}
