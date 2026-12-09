import Testing

@testable import Conductor
@testable import Renderer

@Test func theConductorsSceneAtFullVolumeDoesNotClip() async throws {
    let loud = TestClip(seconds: 6, signal: .noise(amplitude: 1), channels: 2)
    let call = TestClip(seconds: 1, signal: .noise(amplitude: 1))
    let beds = ["stream": [loud, loud], "wind": [loud, loud]]
    let events = ["birds": call, "woodpecker": call]
    let renderer = try await renderer(beds: beds, events: events, wet: 1)
    var conductor = SceneConductor(
        scene: testScene(beds: beds, events: events), startTime: 0, generator: SeededGenerator(seed: 3))
    var output = Output()
    var plays = 0
    for _ in 0..<300 {
        let commands = conductor.advance(to: await renderer.time)
        plays += commands.plays.count
        await renderer.applyAndLoad(commands)
        try await renderer.render(seconds: 0.1, into: &output)
    }

    #expect(plays > 10)
    let peak = try #require(output.left.map(abs).max())
    #expect(peak <= 1)
    #expect(peak > 0.5)
}

extension [Command] {
    var plays: [EventPlay] {
        compactMap { if case .play(let play) = $0 { play } else { nil } }
    }
}
