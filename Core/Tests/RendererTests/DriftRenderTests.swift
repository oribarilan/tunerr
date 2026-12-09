import AVFoundation
import Foundation
import TestSupport
import Testing

@testable import Conductor
@testable import Renderer

/// The bundled Drift, loaded as the app loads it, starting in the Section `start` when one is given.
private func drift(start: String? = nil) throws -> Scene { try bundledScene("drift", start: start) }

/// Each test renders a minute or more of audio in one go, which holds a thread of the shared pool. They run one at a
/// time, and never with a real-time test (see `ThreadPoolGate`).
@Suite(.serialized, .heavy)
struct DriftRenderTests {
    @Test func ninetySecondsOfDriftRenderWithNoDroppedNotesAndNoClipping() async throws {
        let (output, plays, renderer) = try await render(try drift(start: "open"), seconds: 90, seed: 4)
        if let path = ProcessInfo.processInfo.environment["DRIFT_WAV"] { try write(output, to: path) }

        #expect(Set(plays.map(\.element)) == ["pad", "drone", "bells", "shimmer"])
        let dropped = await renderer.droppedEvents
        #expect(dropped.values.allSatisfy { $0 == 0 }, "\(dropped)")
        let peak = max(output.left.map(abs).max()!, output.right.map(abs).max()!)
        #expect(20 * log10(Double(peak)) < -0.3, "\(20 * log10(Double(peak))) dBFS")
        // It plays: the 90 s are far from silent.
        #expect(20 * log10(rms(output.left)) > -40, "\(20 * log10(rms(output.left))) dBFS")
    }

    /// A chord change, forced at 30 s, fades the old pads and drone out while the new ones fade in over the same time
    /// (drift.html:363-372). Only the pads and the drone play, because the bells and the shimmer's glints come and go
    /// on their own. No 1 s stretch of the change is more than 6 dB below the softer of the two chords: the old one
    /// before the change, and the new one after the drone's fade-in of up to 33.8 s.
    @Test func aDriftChordChangeCrossfadesWithNoGap() async throws {
        let forcedAt = 30.0
        var releases: [(element: String, time: Double)] = []
        let (output, _, _) = try await render(
            try drift(), seconds: forcedAt + 46, seed: 2,
            keep: { command in
                switch command {
                case .play(let play): return ["pad", "drone"].contains(play.element)
                case .releaseHeld(let element, let time):
                    releases.append((element, time))
                    return true
                default: return true
                }
            },
            beforeTick: { conductor, now in
                // The first window has started the first chord; its change now comes at `forcedAt`.
                guard now == 0.1, var composer = conductor.musicState?.composer as? DriftComposer else { return }
                composer.chordAt = forcedAt
                conductor.musicState?.composer = composer
            })

        // The change comes on the first 0.25 s control step past its time, and moves the root, so the drone changes too.
        let change = try #require(releases.first { $0.element == "pad" }).time
        #expect(change > forcedAt && change <= forcedAt + 0.25)
        #expect(releases.contains { $0.element == "drone" && $0.time == change })
        let level = { (from: Double, to: Double) in 20 * log10(rms(output.left(from, to))) }
        let old = level(change - 8, change)
        let new = level(change + 36, change + 44)
        let floor = min(old, new) - 6
        for second in stride(from: change - 5, to: change + 36, by: 1) {
            #expect(
                level(second, second + 1) > floor,
                "\(second) s: \(level(second, second + 1)) dB, old \(old), new \(new)")
        }
    }

    /// Review Focus 4: Section changes, a Purpose change every 5 minutes, two Remixes and the Pads at Volume 0 and back
    /// over 30 minutes. A released held note holds its voice until its release plus 1.8 fade-outs, as the renderer
    /// frees it. No held note starts before a release of its layer that was already sent, though a release goes out up
    /// to 1 s ahead, so none is cut at its start and none sounds for ever; no pool runs out; and at the end only the
    /// sounding chord and the one fading out still hold pad and drone voices.
    @Test(arguments: UInt64(1)...4)
    func thirtyMinutesOfDriftLeaveNoHeldNoteLooping(seed: UInt64) throws {
        let scene = try drift()
        var conductor = SceneConductor(scene: scene, startTime: 0, generator: SeededGenerator(seed: seed))
        let purposes = [Purpose.relax, .focus, .sleep, .relax, .focus, .sleep]
        var voices = BusyVoices(scene: scene)
        var changes = 0
        for tick in 0...18000 {
            let now = Double(tick) / 10
            if tick % 3000 == 0 { conductor.purpose = purposes[tick / 3000 % purposes.count] }
            if tick == 4500 || tick == 13500 { _ = conductor.remix() }
            if tick == 6000 { conductor.controls["pad"]?.set(.volume, to: 0) }
            if tick == 7200 { conductor.controls["pad"]?.set(.volume, to: 0.6) }
            let commands = conductor.advance(to: now)
            changes += commands.filter { if case .releaseHeld("pad", _) = $0 { true } else { false } }.count
            voices.note(commands, at: now)
        }

        #expect(changes >= 5, "\(changes) chord changes")
        #expect(voices.heldBeforeSentRelease.isEmpty, "\(voices.heldBeforeSentRelease)")
        for element in scene.elements {
            let pool = try #require(element.voices, "\(element.id)")
            #expect(voices.most[element.id, default: 0] < pool, "\(element.id): \(voices.most[element.id]!) of \(pool)")
        }
        // Two pad stacks of 5 and two drone pairs at most.
        #expect(voices.count("pad", at: 1800, heldOnly: true) <= 10)
        #expect(voices.count("drone", at: 1800, heldOnly: true) <= 4)
    }

    /// Review Focus 1: the Pads, held notes that started before the pause, sound again as soon as Play's 1 s fade-in
    /// ends, at least as loud as before the pause less 3 dB. They are still fading in from their start, so they come
    /// back a little louder.
    @Test func driftPadsSoundAgainRightAfterPauseAndPlay() async throws {
        var scene = try drift()
        scene.elements.removeAll { $0.id != "pad" }
        let (before, after) = try await renderPauseAndPlay(scene, seed: 4)

        let playing = 20 * log10(rms(before.left(3, 4)))
        let resumed = 20 * log10(rms(after.left(SceneRenderer.playFadeSeconds, SceneRenderer.playFadeSeconds + 1)))
        #expect(playing > -50, "\(playing) dB")
        #expect(resumed > playing - 3, "\(resumed) dB after Play, \(playing) dB before Pause")
    }

    /// Drift's Rising plays about as loud as Forest, so that a switch between them keeps the level (the music bus's
    /// output level).
    @Test(.needsRecordings) func driftPlaysAsLoudAsForest() async throws {
        let drift = try await loudness(of: "drift", start: "rising")
        let forest = try await loudness(of: "forest")

        #expect(abs(drift - forest) <= 2, "Drift \(drift) dB, Forest \(forest) dB")
    }

    /// The renderer decodes each Element's clips for its own voices. Drift's budget is 68 MiB, not 64: its 23 loops and
    /// 18 bells are all needed to cover the pitch range (design.md, decision on long sounds).
    @Test func driftsDecodedClipsFitIn68MB() throws {
        let scene = try drift()
        var bytes = 0
        for element in scene.elements {
            for clip in element.sound.variants.flatMap(\.clips) {
                let buffer = try SceneRenderer.decodeClip(at: audioFolder(of: "drift").appending(path: clip.file))
                bytes += Int(buffer.frameLength) * Int(buffer.format.channelCount) * MemoryLayout<Float>.size
            }
        }

        #expect(bytes <= 68 * 1024 * 1024, "\(Double(bytes) / 1024 / 1024) MiB")
    }
}
