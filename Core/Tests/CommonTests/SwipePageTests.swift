import Testing

@testable import Common

// The page that a Purpose change lands on: the anchor Scene's page, else the same index, clamped. Three small
// streams make each case easy to read: Relax has Tent and Library, Focus has neither, Sleep has Night but no Tent.
private let relax = ["forest", "rain", "tent", "night", "library"]
private let focus = ["forest", "rain", "ocean"]
private let sleep = ["rain", "night", "cafe", "train", "noise"]

@Test func aSwipeLandsOnTheAnchorWhenTheNewStreamHasIt() {
    #expect(ListenStream.swipePage(anchor: "rain", from: 1, in: sleep) == 0)
    #expect(ListenStream.swipePage(anchor: "night", from: 3, in: sleep) == 1)
}

@Test func aSwipeKeepsTheIndexWhenTheNewStreamHasNoAnchor() {
    #expect(ListenStream.swipePage(anchor: "tent", from: 2, in: sleep) == 2)
    #expect(ListenStream.swipePage(anchor: nil, from: 3, in: sleep) == 3)
}

@Test func aSwipeToAShorterStreamLandsOnItsLastPage() {
    #expect(ListenStream.swipePage(anchor: "library", from: 4, in: focus) == 2)
}

@Test func aSwipeBackLandsOnTheSceneItStartedOn() {
    let inFocus = ListenStream.swipePage(anchor: "tent", from: 2, in: focus)
    #expect(focus[inFocus] == "ocean")
    #expect(relax[ListenStream.swipePage(anchor: "tent", from: inFocus, in: relax)] == "tent")
}

@Test func aFullLoopLandsOnTheSceneItStartedOn() {
    // Relax on Library, the last of five pages: Focus clamps it to its third, Sleep keeps that index.
    let inFocus = ListenStream.swipePage(anchor: "library", from: 4, in: focus)
    let inSleep = ListenStream.swipePage(anchor: "library", from: inFocus, in: sleep)
    let backInRelax = ListenStream.swipePage(anchor: "library", from: inSleep, in: relax)
    #expect([inFocus, inSleep] == [2, 2])
    #expect(relax[backInRelax] == "library")
}

@Test func aPageMoveInTheOtherPurposeMakesItsSceneTheNewAnchor() {
    // Relax on Tent, swipe to Focus (no Tent), page to Rain in Focus, swipe back.
    let inFocus = ListenStream.swipePage(anchor: "tent", from: 2, in: focus)
    #expect(inFocus == 2)
    let anchor = focus[1]
    #expect(relax[ListenStream.swipePage(anchor: anchor, from: 1, in: relax)] == "rain")
    // With no Rain in Relax, the swipe back keeps Rain's index.
    #expect(ListenStream.swipePage(anchor: anchor, from: 1, in: ["forest", "tent", "night"]) == 1)
}

@Test func theIndexCountsInTheShownStreamsOfBothKinds() throws {
    let catalog = try SceneCatalog(folder: scenesFolder).scenes
    let ids = { (purpose: Purpose, kind: SceneKind) in
        ListenStream.shown(for: purpose, saved: kind, in: catalog).scenes.map(\.id)
    }
    // Techno fits Relax and not Sleep, so it maps by its index in the Music stream, clamped to Sleep's shorter one.
    let relaxMusic = ids(.relax, .music)
    let sleepMusic = ids(.sleep, .music)
    #expect(relaxMusic.firstIndex(of: "techno") == 5)
    #expect(sleepMusic.count == 5 && !sleepMusic.contains("techno"))
    #expect(ListenStream.swipePage(anchor: "techno", from: 5, in: sleepMusic) == 4)
    // Library in Relax's Urban stream: Focus's Urban stream has it, Sleep's has only Train ride.
    #expect(ids(.relax, .urban) == ["library"])
    #expect(
        ids(.focus, .urban)[ListenStream.swipePage(anchor: "library", from: 0, in: ids(.focus, .urban))] == "library")
    #expect(ListenStream.swipePage(anchor: "library", from: 0, in: ids(.sleep, .urban)) == 0)
    // From a Nature page to Music in the other Purpose: no Nature Scene there, so the index holds.
    #expect(ListenStream.swipePage(anchor: "ocean", from: 3, in: ids(.focus, .music)) == 3)
}

@Test func aStreamWithOnePageAlwaysLandsOnIt() {
    #expect(ListenStream.swipePage(anchor: "library", from: 4, in: ["noise"]) == 0)
    #expect(ListenStream.swipePage(anchor: "noise", from: 0, in: ["noise"]) == 0)
    #expect(ListenStream.swipePage(anchor: "noise", from: 0, in: relax) == 0)
    #expect(ListenStream.swipePage(anchor: "noise", from: 3, in: []) == 0)
}
