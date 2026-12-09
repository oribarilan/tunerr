import AVFoundation
import Foundation
import TestSupport
import Testing

@testable import Conductor
@testable import Renderer

/// The bundled Lounge, loaded as the app loads it, starting in the verse.
private func lounge() throws -> Scene { try bundledScene("lounge", start: "verse") }

/// Each test renders a minute of audio in one go, which holds a thread of the shared pool. They run one at a time, and
/// never with a real-time test (see `ThreadPoolGate`).
@Suite(.serialized, .heavy)
struct LoungeRenderTests {
    /// At 110, 125 and 140 BPM (Tempo Dial 0, 0.5 and 1).
    @Test(arguments: [Purpose.relax, .focus, .sleep], [0, 0.5, 1])
    func loungeVoicePoolsHoldEveryNoteForHalfAnHour(purpose: Purpose, tempo: Double) throws {
        var scene = try lounge()
        scene.start = "intro"
        for seed in UInt64(1)...3 {
            let most = voicesInUse(scene, purpose: purpose, tempo: tempo, seed: seed, seconds: 1800)
            for element in scene.elements where most[element.id] != nil {
                let pool = element.voices ?? EventVoices.defaultCount
                #expect(most[element.id]! <= pool, "\(element.id): \(most[element.id]!) of \(pool), seed \(seed)")
            }
        }
    }

    /// At 140 BPM, the busiest tempo, over more seeds: every pool keeps one voice spare, because real time can hold a
    /// voice a little longer than this count does.
    @Test(arguments: [Purpose.relax, .focus])
    func atOneHundredFortyBPMEveryLoungePoolKeepsAVoiceSpare(purpose: Purpose) throws {
        var scene = try lounge()
        scene.start = "intro"
        for seed in UInt64(1)...12 {
            let most = voicesInUse(scene, purpose: purpose, tempo: 1, seed: seed, seconds: 1800)
            for element in scene.elements where most[element.id] != nil {
                let pool = element.voices ?? EventVoices.defaultCount
                #expect(most[element.id]! < pool, "\(element.id): \(most[element.id]!) of \(pool), seed \(seed)")
            }
        }
    }

    @Test func sixtySecondsOfLoungeRenderWithNoDroppedNotesAndNoClipping() async throws {
        let (output, plays, renderer) = try await render(try lounge(), seconds: 60, seed: 4)
        if let path = ProcessInfo.processInfo.environment["LOUNGE_WAV"] { try write(output, to: path) }

        #expect(plays.count > 300, "\(plays.count)")
        #expect(Set(plays.map(\.element)) == ["brushes", "rim", "guitar", "bass", "vibes"])
        let dropped = await renderer.droppedEvents
        #expect(dropped.values.allSatisfy { $0 == 0 }, "\(dropped)")
        let peak = max(output.left.map(abs).max()!, output.right.map(abs).max()!)
        #expect(20 * log10(Double(peak)) < -0.3, "\(20 * log10(Double(peak))) dBFS")
        // It plays: the minute is far from silent.
        #expect(20 * log10(rms(output.left)) > -40)
    }

    /// Only the kicks play, with no Space. Every isolated kick starts within 1 ms of its note's time plus the chain's
    /// fixed delay: the limiter's and the bus compressor's look-ahead and the rate conversion, the same for every
    /// sound.
    @Test func loungeNotesLandWithinOneMillisecondOfTheirTimes() async throws {
        var scene = try lounge()
        scene.space.wet = 0
        scene.elements.removeAll { $0.id != "brushes" }
        let kick = try #require(scene.elements[0].sound.variants.firstIndex { $0.voice == "kick" })
        let (output, plays, _) = try await render(scene, seconds: 40, seed: 5) { command in
            if case .play(let play) = command { play.variant == kick } else { true }
        }

        // Kicks scheduled for after the render are left out.
        let isolated = zip(plays, plays.dropFirst()).filter { $1.time - $0.time > 0.6 && $1.time < 39.5 }.map(\.1)
        #expect(isolated.count >= 8, "\(isolated.count)")
        let starts = try isolated.map { play in
            let from = output.index(play.time - 0.002)
            return Double(try #require(output.left[from...].firstIndex { abs($0) > 1e-5 })) / outputRate
        }
        let delays = zip(isolated, starts).map { $1 - $0.time }
        let delay = delays.sorted()[delays.count / 2]
        #expect(delay > 0 && delay < 0.01, "\(delay)")
        for (play, start) in zip(isolated, starts) {
            #expect(abs(start - delay - play.time) <= 0.001, "kick at \(play.time) starts at \(start)")
        }
    }

    /// Lounge's verse plays about as loud as Forest, so that a switch between them keeps the level (the music bus's
    /// output level). The window from 8 to 44 s stays inside the verse: the solo starts at 46.6 s with this seed.
    @Test(.needsRecordings) func loungesVersePlaysAsLoudAsForest() async throws {
        let lounge = try await loudness(of: "lounge", start: "verse", window: 8...44)
        let forest = try await loudness(of: "forest")

        #expect(abs(lounge - forest) <= 2, "Lounge \(lounge) dB, Forest \(forest) dB")
    }
}
