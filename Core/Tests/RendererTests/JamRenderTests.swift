import AVFoundation
import Foundation
import TestSupport
import Testing

@testable import Conductor
@testable import Renderer

/// The bundled Jam, loaded as the app loads it, starting in the Section `start`.
private func jam(start: String = "groove") throws -> Scene { try bundledScene("jam", start: start) }

/// Each test renders a minute of audio in one go, which holds a thread of the shared pool. They run one at a time, and
/// never with a real-time test (see `ThreadPoolGate`).
@Suite(.serialized, .heavy)
struct JamRenderTests {
    /// At 92, 102 and 112 BPM (Tempo Dial 0, 0.5 and 1), at the default Amounts, and at 112 BPM also with every
    /// Amount at 1.
    @Test(arguments: [Purpose.relax, .focus, .sleep], [0, 0.5, 1])
    func jamVoicePoolsHoldEveryNoteForHalfAnHour(purpose: Purpose, tempo: Double) throws {
        let scene = try jam()
        let amounts: [Double?] = tempo == 1 ? [nil, 1] : [nil]
        for amount in amounts {
            for seed in UInt64(1)...3 {
                let most = voicesInUse(scene, purpose: purpose, tempo: tempo, amount: amount, seed: seed, seconds: 1800)
                for element in scene.elements where most[element.id] != nil {
                    let pool = element.voices ?? EventVoices.defaultCount
                    #expect(
                        most[element.id]! <= pool,
                        "\(element.id): \(most[element.id]!) of \(pool), seed \(seed), amount \(amount ?? -1)")
                }
            }
        }
    }

    /// At 112 BPM, the busiest tempo, at the default Amounts and with every Amount at 1, over more seeds: every pool
    /// keeps one voice spare, because real time can hold a voice a little longer than this count does.
    @Test(arguments: [Purpose.relax, .focus], [nil, 1] as [Double?])
    func atOneHundredTwelveBPMEveryJamPoolKeepsAVoiceSpare(purpose: Purpose, amount: Double?) throws {
        let scene = try jam()
        for seed in UInt64(1)...12 {
            let most = voicesInUse(scene, purpose: purpose, tempo: 1, amount: amount, seed: seed, seconds: 1800)
            for element in scene.elements where most[element.id] != nil {
                let pool = element.voices ?? EventVoices.defaultCount
                #expect(most[element.id]! < pool, "\(element.id): \(most[element.id]!) of \(pool), seed \(seed)")
            }
        }
    }

    @Test func sixtySecondsOfJamRenderWithNoDroppedNotesAndNoClipping() async throws {
        let (output, plays, renderer) = try await render(try jam(), seconds: 60, seed: 1)
        if let path = ProcessInfo.processInfo.environment["JAM_WAV"] { try write(output, to: path) }

        #expect(plays.count > 300, "\(plays.count)")
        #expect(Set(plays.map(\.element)) == Set(JamLayer.allCases.map(\.rawValue)))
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
    @Test func jamNotesLandWithinOneMillisecondOfTheirTimes() async throws {
        var scene = try jam()
        scene.space.wet = 0
        scene.elements.removeAll { $0.id != "drums" }
        let kick = try #require(scene.elements[0].sound.variants.firstIndex { $0.voice == "kick" })
        let (output, plays, _) = try await render(scene, seconds: 40, seed: 5) { command in
            if case .play(let play) = command { play.variant == kick } else { true }
        }

        // Kicks scheduled for after the render are left out.
        let isolated = zip(plays, plays.dropFirst()).filter { $1.time - $0.time > 0.5 && $1.time < 39.5 }.map(\.1)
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

    /// The guitar's echo comes 3 steps after each note (jam.html:388, 724), 0.45 s at 100 BPM. Only guitar notes
    /// at least 1.5 s apart play, with no Space and no compressor, so that the render with the echo minus the same
    /// render without it is the echo alone. Each echo starts within 5 ms of 3 steps after its note.
    @Test func theJamGuitarEchoesAfterThreeSteps() async throws {
        var scene = try jam(start: "trade")
        scene.space.wet = 0
        scene.music?.compressor = nil
        scene.elements.removeAll { $0.id != "guitar" }
        func guitar(echo: Bool) async throws -> (output: Output, plays: [EventPlay]) {
            var scene = scene
            if !echo { (scene.elements[0].delaySend, scene.elements[0].delaySendFar) = (0, 0) }
            var last = -Double.infinity
            let (output, plays, _) = try await render(scene, seconds: 40, seed: 2) { command in
                guard case .play(let play) = command else { return true }
                guard play.time - last >= 1.5 else { return false }
                last = play.time
                return true
            }
            return (output, plays)
        }
        let (wet, plays) = try await guitar(echo: true)
        let (dry, _) = try await guitar(echo: false)
        let echo = Output(left: zip(wet.left, dry.left).map { $0 - $1 }, right: [])
        // The time at which the left channel first reaches a tenth of its peak in a window.
        func onset(_ output: Output, _ from: Double, _ to: Double) throws -> Double {
            let window = output.left(from, to)
            let peak = try #require(window.map(abs).max())
            return Double(try #require(window.firstIndex { abs($0) >= peak / 10 })) / outputRate
        }

        let step = 60.0 / 100 / 4
        let notes = plays.filter { $0.time < 39 }
        #expect(notes.count >= 5, "\(notes.count)")
        #expect(echo.left(0, notes[0].time).allSatisfy { $0 == 0 })
        for note in notes {
            let start = try onset(dry, note.time - 0.005, note.time + 0.2)
            let echoStart = try onset(echo, note.time + 0.3, note.time + 0.7)
            #expect(abs(echoStart - start - 3 * step) <= 0.005, "note at \(note.time): echo \(echoStart - start) s")
        }
    }

    /// Jam's groove plays about as loud as Forest, so that a switch between them keeps the level (the music bus's
    /// output level). The window lies inside the first groove, which lasts 38.4 s at 100 BPM.
    @Test(.needsRecordings) func jamsGroovePlaysAsLoudAsForest() async throws {
        let jam = try await loudness(of: "jam", start: "groove", window: 8...36)
        let forest = try await loudness(of: "forest")

        #expect(abs(jam - forest) <= 2, "Jam \(jam) dB, Forest \(forest) dB")
    }
}
