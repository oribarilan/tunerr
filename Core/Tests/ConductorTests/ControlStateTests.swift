import Testing

@testable import Conductor

@Test func turningOffTheLastVariantLeavesItOn() throws {
    var state = try #require(conductor().controls["birds"])
    state.setVariant(0, on: false)
    state.setVariant(2, on: false)
    #expect(state.enabledVariants == [1])

    state.setVariant(1, on: false)
    #expect(state.enabledVariants == [1])
}

@Test func onlyEnabledVariantsPlay() {
    var conductor = conductor()
    conductor.controls["birds"]?.setVariant(1, on: false)
    let whileOff = conductor.run(to: 600).plays
    #expect(!whileOff.isEmpty)
    #expect(!whileOff.contains { $0.variant == 1 })

    conductor.controls["birds"]?.setVariant(1, on: true)
    #expect(conductor.run(from: 600.1, to: 1200).plays.contains { $0.variant == 1 })
}

@Test func bedLeavesAVariantTheUserTurnsOff() throws {
    var conductor = conductor()
    let playing = try #require(conductor.advance(to: 0).crossfades.first?.variant)
    conductor.controls["wind"]?.setVariant(playing, on: false)

    let fades = conductor.advance(to: 0.1).crossfades
    #expect(fades.count == 1)
    #expect(fades.first?.variant != playing)
    #expect(fades.first?.time == 0.1)
}

@Test func volumeAtZeroSilencesTheElementAndPlaysNoNewEvents() {
    var conductor = conductor()
    #expect(!conductor.run(to: 300).plays.isEmpty)

    conductor.controls["birds"]?.set(.volume, to: 0)
    let silent = conductor.run(from: 300.1, to: 900)
    #expect(silent.levels(of: "birds") == [0])
    #expect(silent.plays.isEmpty)

    conductor.controls["birds"]?.set(.volume, to: 0.6)
    #expect(!conductor.run(from: 900.1, to: 1500).plays.isEmpty)
}

@Test func afterVolumeReturnsFromZeroTheFirstEventStartsANewRun() throws {
    var scene = testScene()
    // Every event continues the run, so only a cleared run changes the side.
    scene.elements[1].timing = .random(RandomTiming(runChance: 1))
    var conductor = conductor(scene: scene)
    let before = try #require(conductor.run(to: 300).plays.last)

    conductor.controls["birds"]?.set(.volume, to: 0)
    _ = conductor.run(from: 300.1, to: 310)
    conductor.controls["birds"]?.set(.volume, to: 0.6)
    let after = try #require(conductor.run(from: 310.1, to: 600).plays.first)
    #expect(after.pan != before.pan)
}
