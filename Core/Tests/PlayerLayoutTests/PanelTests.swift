import Testing

@testable import PlayerLayout

@Test func whilePlayingTheControlsRestAfterFourSecondsWithoutATouch() {
    var panel = Panel(at: 0)
    panel.update(at: 3.9, playing: true, held: false)
    #expect(panel.height == .controls)
    panel.update(at: 4, playing: true, held: false)
    #expect(panel.isResting && panel.height == .home)
}

@Test func theFirstTouchAfterRestOnlyWakesTheControls() {
    var panel = Panel(at: 0)
    panel.update(at: 5, playing: true, held: false)
    let woke = panel.touch(at: 6)
    #expect(woke && panel.height == .controls)
    let wokeAgain = panel.touch(at: 7)
    #expect(!wokeAgain)
    // The 4 s count starts again at the last touch.
    panel.update(at: 10.9, playing: true, held: false)
    #expect(!panel.isResting)
    panel.update(at: 11, playing: true, held: false)
    #expect(panel.isResting)
}

@Test func aPausedSceneNeverRests() {
    var panel = Panel(at: 0)
    panel.update(at: 60, playing: false, held: false)
    #expect(!panel.isResting)
    panel.update(at: 5, playing: true, held: false)
    panel.update(at: 6, playing: false, held: false)
    #expect(!panel.isResting)
}

@Test func anOpenMenuOrTuneKeepsTheControlsUpAndTheCountStartsWhenItCloses() {
    var panel = Panel(at: 0)
    panel.update(at: 10, playing: true, held: true)
    #expect(!panel.isResting)
    panel.update(at: 13.9, playing: true, held: false)
    #expect(!panel.isResting)
    panel.update(at: 14, playing: true, held: false)
    #expect(panel.isResting)

    panel.setTuning(true, at: 20)
    panel.update(at: 60, playing: true, held: false)
    #expect(panel.height == .tune)
}

@Test func aDragUpPast130PointsOrAFlickOpensTuneAndAShorterDragSpringsBack() {
    var panel = Panel(at: 0)
    panel.endDrag(distance: -129, velocity: -100, at: 1)
    #expect(!panel.isTuning)
    panel.endDrag(distance: -131, velocity: 0, at: 1)
    #expect(panel.isTuning)

    var flicked = Panel(at: 0)
    flicked.endDrag(distance: -20, velocity: -700, at: 1)
    #expect(flicked.isTuning)
}

@Test func aDragDownOf200PointsClosesTuneAndAShortOneKeepsItOpen() {
    var panel = Panel(at: 0)
    panel.setTuning(true, at: 0)
    panel.endDrag(distance: 100, velocity: 200, at: 1)
    #expect(panel.isTuning)
    panel.endDrag(distance: 200, velocity: 0, at: 1)
    #expect(!panel.isTuning && panel.height == .controls)

    panel.setTuning(true, at: 2)
    panel.endDrag(distance: 30, velocity: 900, at: 3)
    #expect(!panel.isTuning)
}

@Test func aDragDownWithTuneClosedLeavesThePanelWhereItIs() {
    var panel = Panel(at: 0)
    panel.endDrag(distance: 300, velocity: 900, at: 1)
    #expect(panel.height == .controls)
}

@Test func thePanelRisesALittleForTheControlsAndHighForTune() {
    #expect(PanelLayout.lift(.home, screenHeight: 874) == 0)
    #expect(PanelLayout.lift(.controls, screenHeight: 874) == 108)
    #expect(PanelLayout.lift(.tune, screenHeight: 874) == 470)
    // On a short screen Tune leaves room for the sky, the name and the Section.
    #expect(PanelLayout.lift(.tune, screenHeight: 667) == 667 - 118 - 260)
}

@Test func aDragMovesThePanelWithTheFingerAndResistsPastItsEnds() {
    #expect(PanelLayout.dragLift(from: .controls, distance: -100, screenHeight: 874) == 208)
    #expect(PanelLayout.dragLift(from: .tune, distance: 200, screenHeight: 874) == 270)
    let below = PanelLayout.dragLift(from: .controls, distance: 100, screenHeight: 874)
    #expect(below < 108 && below > 108 - 100)
    let above = PanelLayout.dragLift(from: .tune, distance: -1000, screenHeight: 874)
    #expect(above > 470 && above < 470 + 200)
}
