import CoreGraphics
import Testing

@testable import Common

@MainActor
private func motion(on purpose: Purpose = .relax) -> ListenMotion {
    let motion = ListenMotion(purpose: purpose)
    motion.streams = [.relax: pageIDs("r", 8), .focus: pageIDs("f", 9), .sleep: pageIDs("s", 8)]
    motion.width = 400
    return motion
}

@MainActor
private func settle(_ motion: ListenMotion) {
    for _ in 0..<1200 where motion.tick(1.0 / 120) {}
}

@MainActor
@Test func aHalfDragChangesThePurposeAndTheSkyIsHalfwayDuringIt() {
    let motion = motion()
    motion.dragChanged(CGSize(width: -10, height: 0))
    motion.dragChanged(CGSize(width: -200, height: 0))
    #expect(motion.neighbor == .focus)
    #expect(motion.blend == 0.5)
    let relax = PurposeSky.home(.relax, look: .light)
    let focus = PurposeSky.home(.focus, look: .light)
    let mid = relax.blended(toward: focus, by: motion.blend, forward: motion.forward)
    #expect(mid.colors[0] == relax.colors[0].mixed(with: focus.colors[0], by: 0.5))
    #expect(mid.angle == 122.5)
    motion.dragEnded(CGSize(width: -200, height: 0), velocity: CGSize(width: -100, height: 0))
    settle(motion)
    #expect(motion.purpose == .focus)
    #expect(motion.swipe == 0)
}

@MainActor
@Test func aShortSlowDragKeepsThePurposeAndTheSkySpringsBack() {
    let motion = motion()
    motion.dragChanged(CGSize(width: -80, height: 0))
    #expect(motion.blend == 0.2)
    motion.dragEnded(CGSize(width: -80, height: 0), velocity: CGSize(width: -50, height: 0))
    settle(motion)
    #expect(motion.purpose == .relax)
    #expect(motion.blend == 0)
}

@MainActor
@Test func aFlickChangesThePurposeEvenWhenShort() {
    let motion = motion()
    motion.dragChanged(CGSize(width: 40, height: 0))
    motion.dragEnded(CGSize(width: 40, height: 0), velocity: CGSize(width: 900, height: 0))
    settle(motion)
    // A swipe to the right goes to the previous Purpose, which wraps from Relax to Sleep.
    #expect(motion.purpose == .sleep)
}

@MainActor
@Test func aSwipeLeftFromSleepWrapsToRelax() {
    let motion = motion(on: .sleep)
    motion.dragChanged(CGSize(width: -250, height: 0))
    motion.dragEnded(CGSize(width: -250, height: 0), velocity: .zero)
    settle(motion)
    #expect(motion.purpose == .relax)
}

@MainActor
@Test func theWordsShowTheCurrentPurposeInTheMiddleAndItsNeighboursAtTheSides() {
    let motion = motion()
    #expect(motion.wordPlace(of: .relax) == 0)
    #expect(motion.wordPlace(of: .focus) == 1)
    #expect(motion.wordPlace(of: .sleep) == -1)
    motion.dragChanged(CGSize(width: -200, height: 0))
    #expect(motion.wordPlace(of: .relax) == -0.5)
    #expect(motion.wordPlace(of: .focus) == 0.5)
}

@MainActor
@Test func tappingTheNextWordStepsToItsPurpose() {
    let motion = motion()
    motion.stepPurpose(1)
    settle(motion)
    #expect(motion.purpose == .focus)
    #expect(motion.hasSwiped)
    #expect(motion.entering == 0)
}

@MainActor
@Test func aPurposeWithoutTheSceneShowsTheSameIndexAndTheSwipeBackShowsTheScene() {
    let motion = motion()
    motion.show(page: 2)
    settle(motion)
    motion.stepPurpose(1)
    settle(motion)
    #expect(motion.page == 2)
    motion.stepPurpose(-1)
    settle(motion)
    #expect(motion.page == 2)
}

@Test(arguments: [(Purpose.relax, Purpose.focus), (.focus, .sleep), (.sleep, .relax), (.focus, .relax)])
func theTextOnTheSkyStaysReadableAtEveryPointOfASwipe(from: Purpose, to: Purpose) {
    for dark in [false, true] {
        let look: PlayerLook = dark ? .dark : .light
        let (skyA, skyB) = (PurposeSky.home(from, look: look).colors, PurposeSky.home(to, look: look).colors)
        let restA = HomeInk.contrast(HomeInk.home(from, dark: dark).ink, on: skyA)
        let restB = HomeInk.contrast(HomeInk.home(to, dark: dark).ink, on: skyB)
        for step in 0...20 {
            let blend = Double(step) / 20
            let ink = HomeInk.home(from, toward: to, blend: blend, dark: dark)
            let sky = zip(skyA, skyB).map { $0.mixed(with: $1, by: blend) }
            let contrast = HomeInk.contrast(ink.ink, on: sky)
            // Where the ink reads worse than on the worse resting sky, the halo in the inverse colour makes up the
            // difference, at full strength where it cannot make up all of it, as in the M2 mockup.
            let wanted = min(restA, restB, HomeInk.wantedContrast)
            #expect(
                contrast + ink.halo * 1.2 >= wanted - 1e-9 || ink.halo == 0.95,
                "\(from) to \(to) at \(blend), dark \(dark): \(contrast), halo \(ink.halo)")
            if blend == 0 || blend == 1 { #expect(ink.halo < 1e-9) }
        }
    }
}

/// At the end of a swipe the dock's inverse colour is the new Purpose's own, also where both Purposes share the ink,
/// so it does not jump when the new Purpose arrives.
@Test(arguments: [(Purpose.relax, Purpose.focus), (.focus, .sleep), (.sleep, .relax), (.focus, .relax)])
func theInverseColourEndsAtTheNewPurposes(from: Purpose, to: Purpose) {
    for dark in [false, true] {
        let end = HomeInk.home(from, toward: to, blend: 1, dark: dark).inverse
        #expect(end == HomeInk.home(to, dark: dark).inverse, "\(from) to \(to), dark \(dark)")
    }
}

/// The new Purpose arrives once the swipe looks done, not after the spring's slow last percent, so the old captions
/// never sit still on screen before the new ones come in.
@MainActor
@Test func theNewPurposeArrivesOnceTheSwipeLooksDone() {
    let motion = motion()
    motion.dragChanged(CGSize(width: -10, height: 0))
    motion.dragChanged(CGSize(width: -140, height: 0))
    motion.dragEnded(CGSize(width: -140, height: 0), velocity: CGSize(width: -300, height: 0))
    var seconds = 0.0
    while motion.purpose == .relax, seconds < 2 {
        motion.tick(1.0 / 120)
        seconds += 1.0 / 120
    }
    #expect(motion.purpose == .focus)
    #expect(seconds < 0.5, "the Purpose arrived after \(seconds) s")
}

/// Both sets of captions are fully gone at the seam between the two Purposes, so nothing shows halfway out.
@MainActor
@Test func captionsAreInvisibleAtTheSeamOfASwipe() {
    for swipe in [0.85, 0.99, 1.0] {
        #expect(ListenLayout.captionOpacity(offset: 0, swipe: swipe, entering: 0, reduceMotion: false) == 0)
        #expect(ListenLayout.captionOpacity(offset: 0, swipe: 0, entering: swipe, reduceMotion: false) == 0)
    }
    #expect(ListenLayout.captionOpacity(offset: 0, swipe: 0.4, entering: 0, reduceMotion: false) > 0.4)
}
