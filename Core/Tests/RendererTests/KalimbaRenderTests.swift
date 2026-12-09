import AVFoundation
import Foundation
import TestSupport
import Testing

@testable import Conductor
@testable import Renderer

/// The bundled Kalimba, loaded as the app loads it, starting in the Section `start` when one is given.
private func kalimba(start: String? = nil) throws -> Scene { try bundledScene("kalimba", start: start) }

/// Each test renders a minute of audio in one go, which holds a thread of the shared pool. They run one at a time, and
/// never with a real-time test (see `ThreadPoolGate`).
@Suite(.serialized, .heavy)
struct KalimbaRenderTests {
    @Test func sixtySecondsOfKalimbaRenderWithNoDroppedNotesAndNoClipping() async throws {
        let (output, plays, renderer) = try await render(try kalimba(start: "flowing"), seconds: 60, seed: 4)
        if let path = ProcessInfo.processInfo.environment["KALIMBA_WAV"] { try write(output, to: path) }

        #expect(plays.count > 40, "\(plays.count)")
        #expect(Set(plays.map(\.element)) == ["kalimba", "answer", "low", "pad"])
        let dropped = await renderer.droppedEvents
        #expect(dropped.values.allSatisfy { $0 == 0 }, "\(dropped)")
        let peak = max(output.left.map(abs).max()!, output.right.map(abs).max()!)
        #expect(20 * log10(Double(peak)) < -0.3, "\(20 * log10(Double(peak))) dBFS")
        // It plays: the minute is far from silent. Kalimba is sparse and as loud as Forest, about −42 dBFS here.
        #expect(20 * log10(rms(output.left)) > -50, "\(20 * log10(rms(output.left))) dBFS")
    }

    /// Every Amount at 1 and 78 BPM, from Layered, the busiest Section, for 10 minutes: every pool keeps one voice
    /// spare, because real time can hold a voice a little longer than this count does.
    @Test func noKalimbaNoteIsDroppedAtTheBusiestSetting() throws {
        let scene = try kalimba(start: "layered")
        for seed in UInt64(1)...8 {
            let most = voicesInUse(scene, purpose: .relax, tempo: 1, amount: 1, seed: seed, seconds: 600)
            #expect(Set(most.keys) == ["kalimba", "answer", "low", "pad"], "seed \(seed)")
            for element in scene.elements {
                let pool = try #require(element.voices, "\(element.id)")
                #expect(
                    most[element.id, default: 0] < pool, "\(element.id): \(most[element.id]!) of \(pool), seed \(seed)")
            }
        }
    }

    /// Review Focus 4: Section changes, a Purpose change every 5 minutes and two Remixes over 30 minutes. No held note
    /// starts before a release of its layer that was already sent, so none is cut at its start, no pool runs out, and
    /// at the end at most two pad stacks, 8 held notes, still sound.
    @Test(arguments: UInt64(1)...4)
    func thirtyMinutesOfKalimbaLeaveNoHeldNoteLooping(seed: UInt64) throws {
        let scene = try kalimba()
        var conductor = SceneConductor(scene: scene, startTime: 0, generator: SeededGenerator(seed: seed))
        let purposes = [Purpose.relax, .focus, .sleep, .relax, .focus, .sleep]
        var voices = BusyVoices(scene: scene)
        var releases = 0
        for tick in 0...18000 {
            let now = Double(tick) / 10
            if tick % 3000 == 0 { conductor.purpose = purposes[tick / 3000 % purposes.count] }
            if tick == 4500 || tick == 13500 { _ = conductor.remix() }
            let commands = conductor.advance(to: now)
            releases += commands.filter { if case .releaseHeld = $0 { true } else { false } }.count
            voices.note(commands, at: now)
        }

        #expect(releases >= 5, "\(releases) pad changes")
        #expect(voices.heldBeforeSentRelease.isEmpty, "\(voices.heldBeforeSentRelease)")
        for element in scene.elements {
            let pool = try #require(element.voices, "\(element.id)")
            #expect(voices.most[element.id, default: 0] < pool, "\(element.id): \(voices.most[element.id]!) of \(pool)")
        }
        #expect(voices.count("pad", at: 1800, heldOnly: true) <= 8)
    }

    /// Kalimba's Flowing plays about as loud as Forest, so that a switch between them keeps the level (the music bus's
    /// output level).
    @Test(.needsRecordings) func kalimbaPlaysAsLoudAsForest() async throws {
        let kalimba = try await loudness(of: "kalimba", start: "flowing")
        let forest = try await loudness(of: "forest")

        #expect(abs(kalimba - forest) <= 2, "Kalimba \(kalimba) dB, Forest \(forest) dB")
    }

    /// The renderer decodes each Element's clips for its own voices, so a clip that two Elements play counts twice.
    @Test func kalimbasDecodedClipsFitIn64MB() throws {
        let scene = try kalimba()
        var bytes = 0
        for element in scene.elements {
            for clip in element.sound.variants.flatMap(\.clips) {
                let buffer = try SceneRenderer.decodeClip(at: audioFolder(of: "kalimba").appending(path: clip.file))
                bytes += Int(buffer.frameLength) * Int(buffer.format.channelCount) * MemoryLayout<Float>.size
            }
        }

        #expect(bytes <= 64 * 1024 * 1024, "\(Double(bytes) / 1024 / 1024) MB")
    }
}
