import Testing

@testable import Conductor
@testable import Renderer

@Test func anEventStartsAtItsCommandedSampleTime() async throws {
    let renderer = try await renderer(events: ["birds": TestClip(seconds: 0.5, signal: .constant(0.2))])
    await renderer.apply([.setLevel(element: "birds", level: 1)])
    var output = Output()
    try await renderer.render(seconds: 0.1, into: &output)
    await renderer.apply([event("birds", at: 0.25), event("birds", at: 0.401_3)])
    try await renderer.render(seconds: 0.9, into: &output)

    let one = output.left(at: 0.35)
    let first = try #require(output.firstTime(above: one / 2))
    let second = try #require(output.firstTime(above: one * 1.5, from: 0.39))
    // Never early, and late only by the fixed delay of the chain (the limiter's 2 ms look-ahead, the varispeed
    // and the rate conversion). The same delay for both shows they are scheduled on the sample.
    #expect(first >= 0.25 && first < 0.255)
    #expect(second >= 0.401_3 && second < 0.406_3)
    #expect(abs((second - 0.401_3) - (first - 0.25)) <= 2 / outputRate)
}

@Test func whenAllSixVoicesAreBusyASeventhEventIsDropped() async throws {
    let renderer = try await renderer(events: ["birds": TestClip(seconds: 1, signal: .constant(0.1))])
    await renderer.apply([.setLevel(element: "birds", level: 1)])
    var output = Output()
    try await renderer.render(seconds: 0.1, into: &output)
    await renderer.apply((0..<7).map { event("birds", at: 0.2 + Double($0) * 0.01) })
    try await renderer.render(seconds: 1.1, into: &output)
    await renderer.apply([event("birds", at: 1.4)])
    try await renderer.render(seconds: 0.3, into: &output)

    let one = output.left(at: 0.205)
    #expect(abs(output.left(at: 0.5) / one - 6) < 0.1)
    // The voices are free again once their clips end.
    #expect(output.left(at: 1.3) < one * 0.05)
    #expect(abs(output.left(at: 1.45) / one - 1) < 0.05)
}

@Test func anEventWhoseTimeHasPassedDoesNotPlay() async throws {
    let renderer = try await renderer(events: ["birds": TestClip(seconds: 0.5, signal: .constant(0.2))])
    await renderer.apply([.setLevel(element: "birds", level: 1)])
    var output = Output()
    try await renderer.render(seconds: 0.5, into: &output)
    await renderer.apply([event("birds", at: 0.3)])
    try await renderer.render(seconds: 0.5, into: &output)

    #expect(output.left.allSatisfy { $0 == 0 })
}

@Test func aFartherEventPlaysQuieterDullerAndWithMoreReverb() async throws {
    let renderer = try await renderer(events: ["birds": TestClip(seconds: 0.5, signal: .noise(amplitude: 0.5))], wet: 1)
    await renderer.apply([
        .setLevel(element: "birds", level: 1), event("birds", at: 0.1), event("birds", at: 3.1, distance: 1),
    ])
    var output = Output()
    try await renderer.render(seconds: 6, into: &output)

    let near = output.left(0.15, 0.6)
    let far = output.left(3.15, 3.6)
    #expect(rms(far) < rms(near) * gain(db: -15))
    #expect(brightness(far) < brightness(near) * 0.5)
    let nearTail = rms(output.left(0.7, 2)) / rms(near)
    let farTail = rms(output.left(3.7, 5)) / rms(far)
    #expect(farTail > nearTail * 3)
}

@Test func anEventPlaysOnItsSide() async throws {
    let renderer = try await renderer(events: ["birds": TestClip(seconds: 0.5, signal: .noise(amplitude: 0.5))])
    await renderer.apply([.setLevel(element: "birds", level: 1), event("birds", at: 0.1, pan: -0.8)])
    var output = Output()
    try await renderer.render(seconds: 0.7, into: &output)

    let range = output.index(0.15)..<output.index(0.6)
    #expect(rms(output.left[range]) > rms(output.right[range]) * 3)
}

@Test func anElementWithNoClipsIsAClearError() throws {
    for timing in [Timing.continuous, .random(RandomTiming())] {
        var scene = testScene()
        scene.elements = [
            SceneElement(
                id: "empty", name: "Empty", sound: Sound(variants: [Variant(source: "none", clips: [])]),
                timing: timing,
                controls: Controls(volume: Control(label: "Volume", initial: 1)))
        ]
        #expect(throws: RendererError.noClips(element: "empty")) {
            try SceneRenderer(scene: scene, loadClip: { _ in TestClip(seconds: 1, signal: .constant(0)).buffer() })
        }
    }
}
