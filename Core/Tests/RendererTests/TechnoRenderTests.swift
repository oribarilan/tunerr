import AVFoundation
import Foundation
import TestSupport
import Testing

@testable import Conductor
@testable import Renderer

/// The bundled Techno, loaded as the app loads it, starting in the groove Section.
private func techno(start: String = "groove") throws -> Scene { try bundledScene("techno", start: start) }

/// Each test renders a minute of audio in one go, which holds a thread of the shared pool. They run one at a time, and
/// never with a real-time test (see `ThreadPoolGate`).
@Suite(.serialized, .heavy)
struct TechnoRenderTests {
    /// At 112, 127 and 142 BPM (Tempo Dial 0, 0.5 and 1), with every Amount at 1.
    @Test(arguments: [Purpose.relax, .focus], [0, 0.5, 1])
    func technoVoicePoolsHoldEveryNoteForHalfAnHour(purpose: Purpose, tempo: Double) throws {
        let scene = try techno(start: "intro")
        var buildPlayed = false
        defer { #expect(purpose != .relax || buildPlayed, "the build never played in Relax") }
        for seed in UInt64(1)...3 {
            let most = voicesInUse(scene, purpose: purpose, tempo: tempo, amount: 1, seed: seed, seconds: 1800)
            buildPlayed = buildPlayed || most["build"] != nil
            for element in scene.elements where most[element.id] != nil {
                let pool = element.voices ?? EventVoices.defaultCount
                #expect(most[element.id]! <= pool, "\(element.id): \(most[element.id]!) of \(pool), seed \(seed)")
            }
        }
    }

    /// At 142 BPM, the busiest tempo, with every Amount at 1, over more seeds: every pool keeps one voice spare,
    /// because real time can hold a voice a little longer than this count does. The build Element (crash and risers)
    /// counts too.
    @Test(arguments: [Purpose.relax, .focus])
    func at142BPMEveryTechnoPoolKeepsAVoiceSpare(purpose: Purpose) throws {
        let scene = try techno(start: "intro")
        var buildPlayed = false
        defer { #expect(purpose != .relax || buildPlayed, "the build never played in Relax") }
        for seed in UInt64(1)...12 {
            let most = voicesInUse(scene, purpose: purpose, tempo: 1, amount: 1, seed: seed, seconds: 1800)
            buildPlayed = buildPlayed || most["build"] != nil
            for element in scene.elements where most[element.id] != nil {
                let pool = element.voices ?? EventVoices.defaultCount
                #expect(most[element.id]! < pool, "\(element.id): \(most[element.id]!) of \(pool), seed \(seed)")
            }
        }
    }

    /// Review Focus 1: 142 BPM in Peak with every Amount at 1 drops no note and does not clip.
    @Test func sixtySecondsOfTechnoPeakRenderWithNoDroppedNotesAndNoClipping() async throws {
        let (output, plays, renderer) = try await render(
            try techno(start: "peak"), seconds: 60, seed: 4, tempo: 1, amount: 1)
        if let path = ProcessInfo.processInfo.environment["TECHNO_WAV"] { try write(output, to: path) }

        #expect(plays.count > 800, "\(plays.count)")
        #expect(Set(plays.map(\.element)).isSuperset(of: ["kick", "hats", "clap", "perc", "bass", "stab", "acid"]))
        let dropped = await renderer.droppedEvents
        #expect(dropped.values.allSatisfy { $0 == 0 }, "\(dropped)")
        let peak = max(output.left.map(abs).max()!, output.right.map(abs).max()!)
        #expect(20 * log10(Double(peak)) < -0.3, "\(20 * log10(Double(peak))) dBFS")
        // It plays: the minute is far from silent.
        #expect(20 * log10(rms(output.left)) > -40)
    }

    /// Only the kicks play, with no Space. Only a kick with no other kick in the 0.4 s before it is checked, because
    /// the tail of an earlier kick (the ghost kicks sit between the beats, 0.12 s apart from a main kick) would move the
    /// onset. Its onset is the first sample over 1 % of its peak. Every such kick starts within 1 ms of its step plus
    /// the chain's fixed delay: the limiter's and the bus compressor's look-ahead and the rate conversion, the same
    /// for every sound. The composer does not move a kick off its step. Seed 5 has no ghost kick; seeds 11, 13 and 16 have 32, 14 and 32 kicks within 0.4 s of another.
    @Test(arguments: [5, 11, 13, 16] as [UInt64])
    func technoKicksLandWithinOneMillisecondOfTheirSteps(seed: UInt64) async throws {
        var scene = try techno()
        scene.space.wet = 0
        scene.elements.removeAll { $0.id != "kick" }
        let (output, plays, _) = try await render(scene, seconds: 40, seed: seed)
        // The conductor starts the clock one tick after its first advance at 0 s.
        let music = try #require(scene.music)
        let dial = try #require(scene.dials.first { $0.id == music.tempoDial }?.user).initial
        let clock = MusicClock(
            bpm: music.bpm(dialValue: dial), stepsPerBeat: 4, beatsPerBar: 4, swing: 0.12, startTime: 0.1)

        // Kicks scheduled for after the render are left out.
        let kicks = zip([nil] + plays.map(\.time), plays).filter { previous, play in
            play.time < 39.5 && play.time - (previous ?? -1) > 0.4
        }.map(\.1)
        #expect(kicks.count >= 50, "\(kicks.count)")
        let starts = try kicks.map { play in
            let from = output.index(play.time - 0.002)
            let top = try #require(output.left[output.index(play.time)..<output.index(play.time + 0.05)].map(abs).max())
            return Double(try #require(output.left[from...].firstIndex { abs($0) > 0.01 * top })) / outputRate
        }
        let delays = zip(kicks, starts).map { $1 - $0.time }
        let delay = delays.sorted()[delays.count / 2]
        #expect(delay > 0 && delay < 0.01, "\(delay)")
        for (play, start) in zip(kicks, starts) {
            let step = clock.step(atOrAfter: play.time - 0.01)
            let nearest = [step, step + 1].map { abs(clock.time(ofStep: $0) + delay - start) }.min()!
            #expect(abs(start - delay - play.time) <= 0.001, "kick at \(play.time) starts at \(start)")
            #expect(nearest <= 0.001, "kick at \(start) is \(nearest) s off its step")
        }
    }

    /// Techno's compressor, from the bundled Scene: a sine 12 dB over the threshold loses 6 to 10 dB (the prototype's
    /// ratio 4 gives about 9 dB), and one 6 dB under it changes by less than 0.5 dB.
    @Test func technosCompressorLowersALoudSine() async throws {
        let music = try #require(try techno().music)
        let threshold = try #require(music.compressor).threshold
        let loud = try await compressorLevels(music: music, overThreshold: 12)
        #expect(abs(loud.input - (threshold + 12)) < 0.5)
        #expect((6...10).contains(loud.input - loud.output), "\(loud.input - loud.output) dB")
        let quiet = try await compressorLevels(music: music, overThreshold: -6)
        #expect(abs(quiet.input - (threshold - 6)) < 0.5)
        #expect(abs(quiet.input - quiet.output) < 0.5, "\(quiet.input - quiet.output) dB")
    }

    /// Techno's groove plays about as loud as Forest, so that a switch between them keeps the level (the music bus's
    /// output level). The groove lasts 16 bars, 30.5 s at the default 126 BPM, so the minute is measured inside it.
    @Test(.needsRecordings) func technosGroovePlaysAsLoudAsForest() async throws {
        let techno = try await loudness(of: "techno", start: "groove", window: 5...28)
        let forest = try await loudness(of: "forest")

        #expect(abs(techno - forest) <= 2, "Techno \(techno) dB, Forest \(forest) dB")
    }
}
