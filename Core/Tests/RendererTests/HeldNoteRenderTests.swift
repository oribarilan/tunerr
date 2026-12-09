import Foundation
import Testing

@testable import Conductor
@testable import Renderer

/// A sine with a whole number of cycles in the clip, so the clip itself loops with no seam, as the render tool makes
/// the loop files. The frequency is the nearest such one to `frequency`.
private func loopSine(seconds: Double, near frequency: Double) -> TestClip {
    TestClip(seconds: seconds, signal: .sine(frequency: (frequency * seconds).rounded() / seconds, amplitude: 0.2))
}

/// The largest step between two samples next to each other.
private func largestStep(_ samples: ArraySlice<Float>) -> Float {
    zip(samples, samples.dropFirst()).map { abs($1 - $0) }.max()!
}

private func held(
    _ element: String, at time: Double, hold: Hold, rate: Double = 1, release: Double? = nil
) -> Command {
    .play(
        EventPlay(
            element: element, variant: 0, clip: 0, time: time, pan: 0, distance: 0, rate: rate, level: 1,
            release: release, hold: hold))
}

private func db(_ ratio: Double) -> Double { 20 * log10(ratio) }

private func padRenderer(seconds: Double = 4, voices: Int = 6) async throws -> SceneRenderer {
    try await renderer(
        events: ["pad": loopSine(seconds: seconds, near: 200)], voices: ["pad": voices], composed: ["pad"],
        loops: ["pad"])
}

@Test func aHeldNoteLoopsPastItsClipLength() async throws {
    // At 30 Hz the sine's own largest sample step is under -60 dBFS, so a larger step is a click.
    let renderer = try await renderer(
        events: ["pad": loopSine(seconds: 4, near: 30)], composed: ["pad"], loops: ["pad"])
    await renderer.apply([
        .setLevel(element: "pad", level: 1), held("pad", at: 0.1, hold: Hold(fadeIn: 0.1, fadeOut: 1)),
    ])
    var output = Output()
    try await renderer.render(seconds: 10.2, into: &output)

    let early = rms(output.left(2, 3))
    #expect(early > 0.05)
    #expect(abs(db(rms(output.left(8, 9)) / early)) < 1)
    for seam in [4.1, 8.1] {
        let step = Double(largestStep(output.left(seam - 0.05, seam + 0.05)))
        #expect(step <= gain(db: -60), "step of \(db(step)) dBFS at \(seam) s")
    }
}

/// The loop is the whole file, as decoded: one period is the file's length, and the seam steps no more than the file.
@Test func aHeldNoteLoopsTheFileUnchangedAcrossTheSeam() async throws {
    let renderer = try await renderer(
        events: ["pad": TestClip(seconds: 4, signal: .sineSwell(frequency: 200, amplitude: 0.2))],
        composed: ["pad"], loops: ["pad"])
    await renderer.apply([
        .setLevel(element: "pad", level: 1), held("pad", at: 0.1, hold: Hold(fadeIn: 0.1, fadeOut: 1)),
    ])
    var output = Output()
    try await renderer.render(seconds: 9, into: &output)

    // The swell makes every place in the file different, so only a shift by the file's length matches.
    let first = output.left(2, 2.5)
    #expect(rms(first) > 0.02)
    for (one, later) in zip(first, output.left(6, 6.5)) {
        #expect(abs(one - later) <= 1e-4)
    }
    let inside = largestStep(output.left(0.5, 4))
    for seam in [4.1, 8.1] {
        #expect(largestStep(output.left(seam - 0.05, seam + 0.05)) <= inside, "seam at \(seam) s")
    }
}

/// At 212.5 Hz the head and the tail of a 4 s file are half a cycle apart where a bed loop folds them, so a fold
/// would silence the middle of it. The loop has no fold, so the level stays.
@Test func aLoopPlaysWithNoFold() async throws {
    let renderer = try await renderer(
        events: ["pad": TestClip(seconds: 4, signal: .sine(frequency: 212.5, amplitude: 0.2))], composed: ["pad"],
        loops: ["pad"])
    await renderer.apply([
        .setLevel(element: "pad", level: 1), held("pad", at: 0.1, hold: Hold(fadeIn: 0.1, fadeOut: 1)),
    ])
    var output = Output()
    try await renderer.render(seconds: 9.2, into: &output)

    // The RMS of each 40 ms block from 1 s to 9 s: 8.5 cycles (17 half-cycles) each.
    let blocks = stride(from: 1.0, to: 9, by: 0.04).map { rms(output.left($0, $0 + 0.04)) }
    #expect(blocks.min()! > 0.05)
    #expect(db(blocks.max()! / blocks.min()!) < 0.5)
}

@Test func aReleasedHeldNoteGoesSilentAndFreesItsVoice() async throws {
    let renderer = try await padRenderer(voices: 1)
    await renderer.apply([
        .setLevel(element: "pad", level: 1), held("pad", at: 0.1, hold: Hold(fadeIn: 0.1, fadeOut: 0.505)),
    ])
    var output = Output()
    try await renderer.render(seconds: 1, into: &output)
    await renderer.apply([.releaseHeld(element: "pad", time: 1.5)])
    try await renderer.render(seconds: 1.4, into: &output)
    // The voice is busy until the fade-out ends, at 1.5 + 1.8 × 0.505 = 2.409 s.
    await renderer.apply([event("pad", at: 2.5)])
    #expect(await renderer.droppedEvents["pad"] == 1)
    // The last ramp step was at 2.4 s, before the end, and the clock is now past it.
    try await renderer.render(seconds: 0.01, into: &output)
    await renderer.apply([event("pad", at: 2.6)])
    try await renderer.render(seconds: 0.5, into: &output)

    #expect(await renderer.droppedEvents["pad"] == 1)
    let full = rms(output.left(0.8, 1.4))
    #expect(full > 0.05)
    // One fade-out after the release, the level is e^-3 of its level at the release.
    #expect(abs(db(rms(output.left(1.995, 2.025)) / full / exp(-3))) < 1)
    #expect(rms(output.left(2.42, 2.59)) < gain(db: -60))
    // The next note plays on the freed voice, at its time.
    let next = try #require(output.firstTime(above: Float(full) / 10, from: 2.42))
    #expect(next >= 2.6 && next < 2.605, "\(next)")
}

/// A held note that starts at the release time, or after it, keeps playing.
@Test func releaseHeldEndsTheElementsHeldNotesStartedBeforeItsTime() async throws {
    let renderer = try await padRenderer()
    let hold = Hold(fadeIn: 0.05, fadeOut: 0.2)
    // The note at 2 s plays at another pitch, so its power adds to the power of the other note.
    await renderer.apply([
        .setLevel(element: "pad", level: 1), held("pad", at: 0.1, hold: hold),
        held("pad", at: 2, hold: hold, rate: 1.5),
    ])
    var output = Output()
    try await renderer.render(seconds: 1, into: &output)
    // As the conductor sends them: the release before the new note at the same time.
    await renderer.apply([.releaseHeld(element: "pad", time: 1.2), held("pad", at: 1.2, hold: hold)])
    try await renderer.render(seconds: 2, into: &output)

    let one = rms(output.left(0.5, 0.9))
    #expect(one > 0.05)
    // The first note is silent from 1.2 + 1.8 × 0.2 = 1.56 s; the note that started at 1.2 s plays on.
    #expect(abs(db(rms(output.left(1.7, 1.95)) / one)) < 0.5)
    #expect(abs(db(rms(output.left(2.3, 2.9)) / one) - db(2.squareRoot())) < 0.5)
}

/// Review Focus 1: the held notes sound again at once after Play, and do not wait for a new note.
@Test func heldNotesSoundAgainRightAfterPauseAndPlay() async throws {
    let renderer = try await padRenderer()
    await renderer.apply([
        .setLevel(element: "pad", level: 1), held("pad", at: 0.1, hold: Hold(fadeIn: 0.1, fadeOut: 1)),
    ])
    try await renderer.play(fadeSeconds: 0)
    var before = Output()
    try await renderer.render(seconds: 1, into: &before)
    await renderer.pause(fadeSeconds: 0.1)
    try await renderer.render(seconds: 0.1, into: &before)
    await renderer.stepRamps()
    #expect(await !renderer.engine.isRunning)
    try await renderer.play(fadeSeconds: 0)
    var after = Output()
    try await renderer.render(seconds: 0.5, into: &after)

    let playing = rms(before.left(0.5, 0.9))
    #expect(playing > 0.05)
    #expect(abs(db(rms(after.left(0, 0.5)) / playing)) <= 3)
}

/// After Pause and Play a held note goes on from where its fade-in was, with no new start.
@Test func aHeldNoteGoesOnWithItsFadeInAfterPauseAndPlay() async throws {
    let renderer = try await padRenderer()
    await renderer.apply([
        .setLevel(element: "pad", level: 1), held("pad", at: 0.1, hold: Hold(fadeIn: 4, fadeOut: 1)),
    ])
    try await renderer.play(fadeSeconds: 0)
    var before = Output()
    try await renderer.render(seconds: 1, into: &before)
    await renderer.pause(fadeSeconds: 0.1)
    try await renderer.render(seconds: 0.1, into: &before)
    await renderer.stepRamps()
    try await renderer.play(fadeSeconds: 0)
    var after = Output()
    try await renderer.render(seconds: 0.1, into: &after)

    // The fade-in reaches 0.45 of full at 0.9 s and 0.53 at 1.1 s, where the clock stood during the pause.
    let paused = rms(before.left(0.85, 0.95))
    #expect(paused > 0.02)
    #expect(abs(db(rms(after.left(0.01, 0.06)) / paused) - db(0.53 / 0.45)) < 1)
}

/// The conductor sends a held note up to 1 s ahead and does not send it again, so a note that had not started at the
/// pause starts after Play at the same place as the same note sent after Play.
@Test func aHeldNoteScheduledBeforePauseStartsAtItsTimeAfterPlay() async throws {
    /// Where the note at 1.5 s starts in the audio after Play.
    func onset(sentBeforePause: Bool) async throws -> Double {
        let renderer = try await padRenderer()
        let note = held("pad", at: 1.5, hold: Hold(fadeIn: 0, fadeOut: 1))
        await renderer.apply([.setLevel(element: "pad", level: 1)] + (sentBeforePause ? [note] : []))
        try await renderer.play(fadeSeconds: 0)
        var before = Output()
        try await renderer.render(seconds: 1, into: &before)
        await renderer.pause(fadeSeconds: 0.1)
        try await renderer.render(seconds: 0.1, into: &before)
        await renderer.stepRamps()
        try await renderer.play(fadeSeconds: 0)
        var after = Output()
        try await renderer.render(seconds: 0.1, into: &after)
        if !sentBeforePause { await renderer.apply([note]) }
        try await renderer.render(seconds: 0.9, into: &after)
        #expect(before.left.allSatisfy { $0 == 0 })
        return try #require(after.firstTime(above: 0.01))
    }
    let restarted = try await onset(sentBeforePause: true)
    let sent = try await onset(sentBeforePause: false)
    #expect(abs(restarted - sent) < 0.002, "restarted at \(restarted) s, sent at \(sent) s")
}

@Test func aHeldNoteStaysThroughVolumeZero() async throws {
    let renderer = try await padRenderer(voices: 1)
    await renderer.apply([
        .setLevel(element: "pad", level: 1), held("pad", at: 0.1, hold: Hold(fadeIn: 0.1, fadeOut: 1)),
    ])
    var output = Output()
    try await renderer.render(seconds: 1, into: &output)
    await renderer.apply([.setLevel(element: "pad", level: 0)])
    try await renderer.render(seconds: 1, into: &output)
    await renderer.apply([.setLevel(element: "pad", level: 1)])
    try await renderer.render(seconds: 0.5, into: &output)

    let full = rms(output.left(0.5, 0.9))
    #expect(full > 0.05)
    #expect(rms(output.left(1.3, 1.9)) < gain(db: -60))
    #expect(abs(db(rms(output.left(2.2, 2.5)) / full)) < 0.5)
}

/// A note with no hold plays the loop clip once, and its voice is free after it.
@Test func aShortNoteOfALoopElementStillPlaysOnce() async throws {
    let renderer = try await padRenderer(voices: 1)
    await renderer.apply([.setLevel(element: "pad", level: 1), event("pad", at: 0.1)])
    var output = Output()
    try await renderer.render(seconds: 4.5, into: &output)
    await renderer.apply([event("pad", at: 4.6)])
    try await renderer.render(seconds: 0.3, into: &output)

    #expect(rms(output.left(0.5, 3.5)) > 0.05)
    #expect(rms(output.left(4.12, 4.55)) < gain(db: -60))
    #expect(rms(output.left(4.7, 4.8)) > 0.05)
    #expect(await renderer.droppedEvents["pad"] == 0)
}

/// The spec's fade-out: fade-out 5 s, released at 1 s. At 6 s the level is e^-3 of its level at the release, and the
/// voice is free from 10 s.
@Test func aHeldNoteFadesOutAsTheSpecSetsAndFreesItsVoice() async throws {
    let renderer = try await padRenderer(voices: 1)
    await renderer.apply([
        .setLevel(element: "pad", level: 1), held("pad", at: 0.1, hold: Hold(fadeIn: 0.1, fadeOut: 5), release: 1),
    ])
    var output = Output()
    try await renderer.render(seconds: 10, into: &output)
    await renderer.apply([event("pad", at: 10.1)])
    try await renderer.render(seconds: 0.3, into: &output)

    // 20 ms blocks hold 4 cycles of the 200 Hz sine; the level moves by about 0.10 dB in each.
    let atRelease = rms(output.left(0.97, 0.99))
    #expect(atRelease > 0.05)
    #expect(abs(db(rms(output.left(5.99, 6.01)) / atRelease / exp(-3))) < 0.5)
    #expect(rms(output.left(10.01, 10.09)) < gain(db: -60))
    #expect(await renderer.droppedEvents["pad"] == 0)
    #expect(rms(output.left(10.2, 10.3)) > 0.05)
}

/// A held note whose release comes before its start plays nothing, and its voice is free after the fade-out time.
@Test func aHeldNoteReleasedBeforeItsStartPlaysNothing() async throws {
    let renderer = try await padRenderer(voices: 1)
    await renderer.apply([
        .setLevel(element: "pad", level: 1),
        held("pad", at: 0.2, hold: Hold(fadeIn: 0.1, fadeOut: 0.1), release: 0.19),
    ])
    var output = Output()
    try await renderer.render(seconds: 0.5, into: &output)
    // Free from 0.19 + 1.8 × 0.1 = 0.37 s.
    await renderer.apply([event("pad", at: 0.6)])
    try await renderer.render(seconds: 0.3, into: &output)

    #expect(output.left(0, 0.55).allSatisfy { $0 == 0 })
    #expect(await renderer.droppedEvents["pad"] == 0)
    #expect(rms(output.left(0.65, 0.8)) > 0.05)
}

/// The conductor sends every release before the plays, and does not hold a release back to its window. A held note
/// that starts before a release it came after is still released.
@Test(arguments: [false, true]) func aHeldNoteThatComesAfterItsReleaseIsReleased(inNextBatch: Bool) async throws {
    let renderer = try await padRenderer(voices: 1)
    let note = held("pad", at: 39.7, hold: Hold(fadeIn: 0.1, fadeOut: 0.5))
    let release = Command.releaseHeld(element: "pad", time: 40)
    var output = Output()
    if inNextBatch {
        await renderer.apply([.setLevel(element: "pad", level: 1), release])
        try await renderer.render(seconds: 0.1, into: &output)
        await renderer.apply([note])
    } else {
        await renderer.apply([.setLevel(element: "pad", level: 1), release, note])
    }
    try await renderer.render(seconds: 41 - output.left.count.seconds, into: &output)
    // Free from 40 + 1.8 × 0.5 = 40.9 s.
    await renderer.apply([event("pad", at: 41.2)])
    try await renderer.render(seconds: 0.4, into: &output)

    #expect(rms(output.left(39.85, 39.95)) > 0.05)
    #expect(rms(output.left(40.92, 41.15)) < gain(db: -60))
    #expect(await renderer.droppedEvents["pad"] == 0)
    #expect(rms(output.left(41.25, 41.35)) > 0.05)
}

extension Int {
    /// A count of output samples, in seconds.
    fileprivate var seconds: Double { Double(self) / outputRate }
}
