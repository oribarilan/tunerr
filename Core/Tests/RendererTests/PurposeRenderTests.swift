import Foundation
import Testing

@testable import Conductor
@testable import Renderer

@Test func withSleepABirdCallRisesOverAtLeast200Milliseconds() async throws {
    let renderer = try await renderer(events: ["birds": TestClip(seconds: 1, signal: .constant(0.2))])
    await renderer.setPurpose(.sleep)
    await renderer.apply([.setLevel(element: "birds", level: 1)])
    var output = Output()
    try await renderer.render(seconds: 1.5, into: &output)
    await renderer.apply([event("birds", at: 1.605)])
    try await renderer.render(seconds: 1, into: &output)

    let full = output.left(at: 2.2)
    let reached = try #require(output.firstTime(above: full * 0.99, from: 1.5))
    #expect(reached >= 1.605 + 0.2)
    let midway = output.left(at: 1.705)
    #expect(midway > full * 0.3 && midway < full * 0.7)
}

@Test func withRelaxABirdCallStartsAtItsLevel() async throws {
    let renderer = try await renderer(events: ["birds": TestClip(seconds: 1, signal: .constant(0.2))])
    await renderer.apply([.setLevel(element: "birds", level: 1)])
    var output = Output()
    try await renderer.render(seconds: 0.1, into: &output)
    await renderer.apply([event("birds", at: 0.205)])
    try await renderer.render(seconds: 0.6, into: &output)

    let full = output.left(at: 0.6)
    let reached = try #require(output.firstTime(above: full * 0.99))
    #expect(reached < 0.205 + 0.01)
}

@Test func switchingToSleepMakesTheWholeSceneAboutFiveDecibelsQuieter() async throws {
    let renderer = try await renderer(beds: ["wind": [TestClip(seconds: 8, signal: .constant(0.2), channels: 2)]])
    await renderer.applyAndLoad([
        crossfade("wind", to: 0, at: 0, over: 0, startPoint: 0.5), .setLevel(element: "wind", level: 1),
    ])
    var output = Output()
    try await renderer.render(seconds: 0.5, into: &output)
    await renderer.setPurpose(.sleep)
    try await renderer.render(seconds: 1.5, into: &output)

    let db = 20 * log10(Double(output.left(at: 1.9) / output.left(at: 0.4)))
    #expect(abs(db - Purpose.sleep.sceneLevelDb) < 0.05)
    #expect(Purpose.sleep.sceneLevelDb == -5 && Purpose.sleep.eventFadeInSeconds >= 0.2)
}
