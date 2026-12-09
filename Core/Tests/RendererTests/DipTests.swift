import Foundation
import Testing

@testable import Conductor
@testable import Renderer

private let bassDip = LevelDip(source: "kick", depth: 0.35, hold: 0.02, recovery: 0.07)

@Test func aDipHoldsThenRecoversWithItsTimeConstant() {
    var dip = DipEnvelope()
    dip.setup = bassDip
    dip.trigger(at: 1.0)
    #expect(dip.gain(at: 0.99) == 1)
    #expect(dip.gain(at: 1.01) == 0.35)
    #expect(abs(dip.gain(at: 1.09) - (1 - 0.65 * exp(-1))) < 1e-9)
}

@Test func aLaterKickRestartsTheDip() {
    var dip = DipEnvelope()
    dip.setup = bassDip
    dip.trigger(at: 1.05)
    dip.trigger(at: 1.0)
    #expect(dip.gain(at: 1.06) == 0.35)
    #expect(dip.gain(at: 1.04) > 0.35)
}

@Test func aDipWithNoSetupOrNoKickLeavesTheGainAtOne() {
    var dip = DipEnvelope()
    dip.trigger(at: 1.0)
    #expect(dip.gain(at: 1.01) == 1)
    dip.setup = bassDip
    dip.clear()
    #expect(dip.gain(at: 1.01) == 1)
}

@Test func pruningDropsTheTriggersBeforeTheOneThatTheTimeReads() {
    var dip = DipEnvelope()
    dip.setup = bassDip
    for time in [1.0, 1.5, 2.0] { dip.trigger(at: time) }
    dip.prune(before: 1.6)
    #expect(dip.triggerCount == 2)
    #expect(dip.gain(at: 1.51) == 0.35)
    #expect(dip.gain(at: 2.01) == 0.35)
}

private func db(_ ratio: Double) -> Double { 20 * log10(ratio) }

/// A bass that plays a steady tone from 0.5 s and a kick of silence; the bass dips under the kick. A `held` bass is a
/// loop that a held note plays.
private func dippedBass(held: Bool = false) async throws -> SceneRenderer {
    let renderer = try await renderer(
        events: [
            "bass": TestClip(seconds: 4, signal: .sine(frequency: 100, amplitude: 0.5)),
            "kick": TestClip(seconds: 1, signal: .constant(0)), "hats": TestClip(seconds: 1, signal: .constant(0)),
        ],
        composed: ["bass", "kick", "hats"], loops: held ? ["bass"] : [], dips: ["bass": bassDip])
    let note =
        held
        ? Command.play(
            EventPlay(
                element: "bass", variant: 0, clip: 0, time: 0.5, pan: 0, distance: 0, rate: 1, level: 1,
                release: nil, hold: Hold(fadeIn: 0.01, fadeOut: 0.1)))
        : event("bass", at: 0.5)
    await renderer.apply([.setLevel(element: "bass", level: 1), note])
    try await renderer.play(fadeSeconds: 0)
    return renderer
}

@Test func aKickDipsTheBassByAbout9dBAndItRecovers() async throws {
    let renderer = try await dippedBass()
    await renderer.apply([event("kick", at: 1.0)])
    var output = Output()
    try await renderer.render(seconds: 1.5, into: &output)

    let before = rms(output.left(0.9, 0.98))
    #expect(before > 0.05)
    #expect(db(rms(output.left(1.01, 1.02)) / before) <= -8)
    #expect(abs(db(rms(output.left(1.25, 1.27)) / before)) < 0.5)
}

@Test func aDipFollowsOnlyItsSource() async throws {
    let renderer = try await dippedBass()
    await renderer.apply([event("hats", at: 1.0)])
    var output = Output()
    try await renderer.render(seconds: 1.5, into: &output)

    #expect(abs(db(rms(output.left(1.01, 1.02)) / rms(output.left(0.9, 0.98)))) < 0.1)
}

/// A kick that was scheduled before the pause and falls after Play leaves the bass at full level, and a kick after Play
/// dips it. Play stops the short notes, so a short bass plays a new note after it. A held note starts again with Play.
@Test(arguments: [false, true]) func playAfterPauseStartsWithNoDip(held: Bool) async throws {
    let renderer = try await dippedBass(held: held)
    await renderer.apply([event("kick", at: 1.5)])
    var output = Output()
    try await renderer.render(seconds: 1.0, into: &output)
    await renderer.pause(fadeSeconds: 0.1)
    try await renderer.render(seconds: 0.1, into: &output)
    await renderer.stepRamps()
    try await renderer.play(fadeSeconds: 0)
    var after = Output()
    try await renderer.render(seconds: 0.1, into: &after)
    let now = await renderer.time
    #expect(now < 1.3)
    // `after` starts 0.1 s before `now`, so a time t is at t - now + 0.1 in it.
    if !held { await renderer.apply([event("bass", at: now + 0.1)]) }
    let newKick = 1.8
    await renderer.apply([event("kick", at: newKick)])
    try await renderer.render(seconds: 2.0 - now, into: &after)

    let before = rms(after.left(0.3, 0.38))
    #expect(before > 0.05)
    #expect(abs(db(rms(after.left(1.6 - now, 1.7 - now)) / before)) < 0.5)
    let dipped = newKick - now + 0.1
    #expect(db(rms(after.left(dipped + 0.01, dipped + 0.02)) / before) <= -8)
}
