import AVFoundation
import Foundation
import TestSupport
import Testing

@testable import Conductor
@testable import Renderer

/// The bundled Lofi, loaded as the app loads it, starting in the groove Section.
private func lofi() throws -> Scene { try bundledScene("lofi", start: "groove") }

/// Each test renders a minute of audio in one go, which holds a thread of the shared pool. They run one at a time, and
/// never with a real-time test (see `ThreadPoolGate`).
@Suite(.serialized, .heavy)
struct LofiRenderTests {
    /// At 70, 80 and 90 BPM (Tempo Dial 0, 0.5 and 1).
    @Test(arguments: [Purpose.relax, .focus, .sleep], [0, 0.5, 1])
    func lofiVoicePoolsHoldEveryNoteForHalfAnHour(purpose: Purpose, tempo: Double) throws {
        var scene = try lofi()
        scene.start = "intro"
        for seed in UInt64(1)...3 {
            let most = voicesInUse(scene, purpose: purpose, tempo: tempo, seed: seed, seconds: 1800)
            for element in scene.elements where most[element.id] != nil {
                let pool = element.voices ?? EventVoices.defaultCount
                #expect(most[element.id]! <= pool, "\(element.id): \(most[element.id]!) of \(pool), seed \(seed)")
            }
        }
    }

    /// At 90 BPM, the busiest tempo, over more seeds: every pool keeps one voice spare, because real time can hold a
    /// voice a little longer than this count does.
    @Test(arguments: [Purpose.relax, .focus])
    func atNinetyBPMEveryLofiPoolKeepsAVoiceSpare(purpose: Purpose) throws {
        var scene = try lofi()
        scene.start = "intro"
        for seed in UInt64(1)...20 {
            let most = voicesInUse(scene, purpose: purpose, tempo: 1, seed: seed, seconds: 1800)
            for element in scene.elements where most[element.id] != nil {
                let pool = element.voices ?? EventVoices.defaultCount
                #expect(most[element.id]! < pool, "\(element.id): \(most[element.id]!) of \(pool), seed \(seed)")
            }
        }
    }

    @Test func sixtySecondsOfLofiRenderWithNoDroppedNotesAndNoClipping() async throws {
        let (output, plays, renderer) = try await render(try lofi(), seconds: 60, seed: 4)
        if let path = ProcessInfo.processInfo.environment["LOFI_WAV"] { try write(output, to: path) }

        #expect(plays.count > 300, "\(plays.count)")
        #expect(Set(plays.map(\.element)).isSuperset(of: ["drums", "hats", "keys", "bass", "vinyl"]))
        let dropped = await renderer.droppedEvents
        #expect(dropped.values.allSatisfy { $0 == 0 }, "\(dropped)")
        let peak = max(output.left.map(abs).max()!, output.right.map(abs).max()!)
        #expect(20 * log10(Double(peak)) < -0.3, "\(20 * log10(Double(peak))) dBFS")
        // It plays: the minute is far from silent.
        #expect(20 * log10(rms(output.left)) > -40)
    }

    /// The owner's report: after Pause and Play only the hiss played. The beds are left out, so only the notes sound.
    @Test func lofiNotesPlayAgainAfterPauseAndPlay() async throws {
        var scene = try lofi()
        scene.elements.removeAll { if case .continuous = $0.timing { true } else { false } }
        let (before, after) = try await renderPauseAndPlay(scene, seed: 4)

        let playing = 20 * log10(rms(before.left(2, 4)))
        let resumed = 20 * log10(rms(after.left(2, 4)))
        #expect(playing > -40, "\(playing) dB")
        #expect(resumed > playing - 10, "\(resumed) dB after Play, \(playing) dB before Pause")
    }

    /// Only the kicks play, with no Space. Every isolated kick starts within 1 ms of its note's time plus the chain's
    /// fixed delay: the limiter's and the bus compressor's look-ahead and the rate conversion, the same for every
    /// sound. The composer moves a kick up to 1.5 ms off its step, as the prototype does (lofi.html:456), so a kick
    /// starts within 2.5 ms of its step plus that delay.
    @Test func lofiKicksLandWithinOneMillisecondOfTheirSteps() async throws {
        var scene = try lofi()
        scene.space.wet = 0
        scene.elements.removeAll { $0.id != "drums" }
        let kick = try #require(scene.elements[0].sound.variants.firstIndex { $0.voice == "kick" })
        let (output, plays, _) = try await render(scene, seconds: 40, seed: 5) { command in
            if case .play(let play) = command { play.variant == kick } else { true }
        }
        // The conductor starts the clock one tick after its first advance at 0 s.
        let clock = MusicClock(bpm: 80, stepsPerBeat: 4, beatsPerBar: 4, swing: 0.5, startTime: 0.1)

        // Kicks scheduled for after the render are left out.
        let isolated = zip(plays, plays.dropFirst()).filter { $1.time - $0.time > 0.6 && $1.time < 39.5 }.map(\.1)
        #expect(isolated.count >= 10, "\(isolated.count)")
        let starts = try isolated.map { play in
            let from = output.index(play.time - 0.002)
            return Double(try #require(output.left[from...].firstIndex { abs($0) > 1e-5 })) / outputRate
        }
        let delays = zip(isolated, starts).map { $1 - $0.time }
        let delay = delays.sorted()[delays.count / 2]
        #expect(delay > 0 && delay < 0.01, "\(delay)")
        for (play, start) in zip(isolated, starts) {
            #expect(abs(start - delay - play.time) <= 0.001, "kick at \(play.time) starts at \(start)")
            let step = clock.step(atOrAfter: play.time - 0.01)
            let nearest = [step, step + 1].map { abs(clock.time(ofStep: $0) + delay - start) }.min()!
            #expect(nearest <= 0.0025, "kick at \(start) is \(nearest) s off its step")
        }
    }

    /// Lo-fi's groove plays about as loud as Forest, so that a switch between them keeps the level (the music bus's
    /// output level).
    @Test(.needsRecordings) func lofisGroovePlaysAsLoudAsForest() async throws {
        let lofi = try await loudness(of: "lofi", start: "groove")
        let forest = try await loudness(of: "forest")

        #expect(abs(lofi - forest) <= 2, "Lo-fi \(lofi) dB, Forest \(forest) dB")
    }
}
