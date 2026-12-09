import Testing

@testable import Conductor

@Test func twoElementSceneHoldsItsElementsAndControls() {
    let scene = testScene()
    #expect(scene.elements.map(\.id) == ["wind", "birds"])

    let wind = scene.elements[0]
    guard case .continuous = wind.timing else {
        Issue.record("wind is not continuous")
        return
    }
    #expect(wind.controls.slots == [.volume, .swell])
    #expect(wind.controls.swell?.label == "Gusts")

    let birds = scene.elements[1]
    guard case .random(let timing) = birds.timing else {
        Issue.record("birds are not random")
        return
    }
    #expect(timing.runChance == 0.55)
    #expect(birds.controls.slots == [.volume, .amount, .distance])
    #expect(birds.controls.amount?.label == "How often")
    #expect(birds.sound.variants.count == 3)
}

@Test func controlStateStartsAtTheElementDefaultsWithEveryVariantOn() throws {
    let state = try #require(conductor().controls["birds"])
    #expect(state.values == [.volume: 0.6, .amount: 0.62, .distance: 0.35])
    #expect(state.variantsOn == [true, true, true])
}
