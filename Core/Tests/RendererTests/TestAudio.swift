import AVFoundation
import Synchronization

@testable import Conductor
@testable import Renderer

/// The rate the tests render at, as an iPhone does. The test clips are at 44.1 kHz, as the Forest clips are.
let outputRate = 48000.0

/// The gain from a bed at level 1 to the output, with Relax.
let outputGain = SceneRenderer.headroom * SceneRenderer.limiterTrim

/// A generated clip, so the tests need no audio files.
struct TestClip: Sendable {
    enum Signal: Sendable {
        case constant(Float)
        /// A sine with a rise from 0 to 0.5 over the clip, so its end does not meet its start.
        case sineOnRise
        /// The position in the clip, from 0 to 1.
        case position
        case noise(amplitude: Float)
        case sine(frequency: Double, amplitude: Float)
        /// A sine whose level swells and falls back once over the clip, so that no two places in the clip match.
        case sineSwell(frequency: Double, amplitude: Float)
    }

    var seconds: Double
    var signal: Signal
    var channels: AVAudioChannelCount = 1

    func buffer() -> AVAudioPCMBuffer {
        let rate = 44100.0
        let count = Int(seconds * rate)
        let buffer = AVAudioPCMBuffer(
            pcmFormat: AVAudioFormat(standardFormatWithSampleRate: rate, channels: channels)!,
            frameCapacity: AVAudioFrameCount(count))!
        buffer.frameLength = AVAudioFrameCount(count)
        var generator = SeededGenerator(seed: 7)
        for frame in 0..<count {
            let value: Float =
                switch signal {
                case .constant(let value): value
                case .sineOnRise:
                    Float(0.3 * sin(2 * .pi * 441.3 * Double(frame) / rate) + 0.5 * Double(frame) / Double(count))
                case .position: Float(frame) / Float(count)
                case .noise(let amplitude): .random(in: -amplitude...amplitude, using: &generator)
                case .sine(let frequency, let amplitude):
                    amplitude * Float(sin(2 * .pi * frequency * Double(frame) / rate))
                case .sineSwell(let frequency, let amplitude):
                    amplitude * Float(0.75 + 0.25 * sin(2 * .pi * Double(frame) / Double(count)))
                        * Float(sin(2 * .pi * frequency * Double(frame) / rate))
                }
            for channel in 0..<Int(channels) {
                buffer.floatChannelData![channel][frame] = value
            }
        }
        return buffer
    }
}

/// A Scene with one variant per event Element. Each variant's clip is named "<element>-<variant>".
func testScene(beds: [String: [TestClip]] = [:], events: [String: TestClip] = [:]) -> Scene {
    func element(_ id: String, variants: Int, timing: Timing) -> SceneElement {
        SceneElement(
            id: id, name: id,
            sound: Sound(
                variants: (0..<variants).map { Variant(source: id, clips: [Clip(file: "\(id)-\($0)", duration: 1)]) }),
            timing: timing,
            // Every Control at its loudest, busiest and nearest.
            controls: Controls(
                volume: Control(label: "Volume", initial: 1), amount: Control(label: "Amount", initial: 1),
                distance: Control(label: "Distance", initial: 0)))
    }
    var scene = Scene(
        id: "test", title: "Test", start: "calm", dials: [],
        sections: [Section(id: "calm", label: "Calm", dialTargets: [:], next: ["calm"])],
        elements: beds.keys.sorted().map { element($0, variants: beds[$0]!.count, timing: .continuous) }
            + events.keys.sorted().map { element($0, variants: 1, timing: .random(RandomTiming())) })
    // No reverb unless a test asks for it, so levels and onsets are plain to read.
    scene.space.wet = 0
    return scene
}

/// A renderer for the test Scene that renders offline, with its engine started. `sends` gives a bed's Space send,
/// `voices` an event Element's pool size, `composed` the event Elements that are composed instead of random, `music`
/// the Scene's music block, `delaySends` an Element's delay send (`delaySendFars` at Distance 1) and `musicDistances` a
/// composed Element's Distance and `dips` an Element's level dip. The clips of an Element in `loops` are seamless
/// loops, which a held note plays.
func renderer(
    beds: [String: [TestClip]] = [:], events: [String: TestClip] = [:], wet: Double = 0, sends: [String: Double] = [:],
    voices: [String: Int] = [:], composed: Set<String> = [], music: MusicSetup? = nil,
    delaySends: [String: Double] = [:], delaySendFars: [String: Double] = [:],
    musicDistances: [String: MusicDistance] = [:], loops: Set<String> = [], dips: [String: LevelDip] = [:]
) async throws -> SceneRenderer {
    var clips: [String: TestClip] = [:]
    for (id, variants) in beds {
        for (index, clip) in variants.enumerated() { clips["\(id)-\(index)"] = clip }
    }
    for (id, clip) in events { clips["\(id)-0"] = clip }
    var scene = testScene(beds: beds, events: events)
    scene.space.wet = wet
    scene.music = music
    for index in scene.elements.indices {
        let id = scene.elements[index].id
        scene.elements[index].placement.spaceSend = sends[id] ?? 0
        scene.elements[index].delaySend = delaySends[id] ?? 0
        scene.elements[index].delaySendFar = delaySendFars[id]
        scene.elements[index].voices = voices[id]
        scene.elements[index].musicDistance = musicDistances[id]
        scene.elements[index].dip = dips[id]
        if composed.contains(id) { scene.elements[index].timing = .composed }
        if loops.contains(id) { scene.elements[index].sound.variants[0].loop = true }
    }
    let found = clips
    let renderer = try SceneRenderer(scene: scene, loadClip: { found[$0]!.buffer() }, offlineSampleRate: outputRate)
    try await renderer.startEngine()
    return renderer
}

/// Lo-fi's music Distance (lofi.html:350-351).
let lofiDistance = MusicDistance(sendNear: 0.03, sendFar: 0.53, cutoffNear: 18000, cutoffFar: 1800)

/// The left and right channels of rendered audio.
struct Output {
    var left: [Float] = []
    var right: [Float] = []

    func index(_ seconds: Double) -> Int { Int((seconds * outputRate).rounded()) }

    func left(at seconds: Double) -> Float { left[index(seconds)] }

    /// The left channel from one time up to another.
    func left(_ from: Double, _ to: Double) -> ArraySlice<Float> { left[index(from)..<index(to)] }

    /// The first time at or after `from` when the left channel is above `threshold`.
    func firstTime(above threshold: Float, from: Double = 0) -> Double? {
        left[index(from)...].firstIndex { $0 > threshold }.map { Double($0) / outputRate }
    }
}

func rms(_ samples: some Collection<Float>) -> Double {
    (samples.map { Double($0 * $0) }.reduce(0, +) / Double(samples.count)).squareRoot()
}

/// How bright a sound is: the size of its sample steps against its size.
func brightness(_ samples: ArraySlice<Float>) -> Double {
    rms(zip(samples, samples.dropFirst()).map { $1 - $0 }) / rms(samples)
}

func gain(db: Double) -> Double { pow(10, db / 20) }

/// The real time to wait for new schedules before a render. On a loaded machine that runs the tests on its slow cores,
/// 100 µs still let a few notes in 3000 come late and 500 µs let none; this is twice that.
private let scheduleWaitSeconds = 0.001

private struct ScheduleMark: Equatable {
    var ends: [Double]
    var sampleTime: AVAudioFramePosition
}

/// The mark after each renderer's last render.
private let scheduleMarks = Mutex<[ObjectIdentifier: ScheduleMark]>([:])

extension SceneRenderer {
    /// Renders in 10 ms blocks, and steps the ramps before each block as the timer does. With `stepEvery` above 1,
    /// the ramps step only before every that many blocks, as a late timer does in real time.
    func render(seconds: Double, into output: inout Output, stepEvery: Int = 1) throws {
        waitForNewSchedules()
        let block = AVAudioFrameCount(outputRate / 100)
        let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: block)!
        for index in 0..<Int((seconds * 100).rounded()) {
            if index.isMultiple(of: stepEvery) { stepRamps() }
            let status = try engine.renderOffline(block, to: buffer)
            precondition(status == .success, "Offline render failed: \(status)")
            output.left += UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(block))
            output.right += UnsafeBufferPointer(start: buffer.floatChannelData![1], count: Int(block))
        }
        scheduleMarks.withLock { $0[ObjectIdentifier(self)] = scheduleMark }
    }

    /// A buffer scheduled on a playing player goes to the render side through a background queue of AVFoundation, a
    /// short real time later. Offline renders run far faster than real time, so a render could pass the note's time
    /// first and play the note late or not at all. When something was scheduled since the last render, this waits
    /// the real time that the queue needs, as real-time playback gives it with its lookahead.
    private func waitForNewSchedules() {
        guard scheduleMarks.withLock({ $0[ObjectIdentifier(self)] }) != scheduleMark else { return }
        Thread.sleep(forTimeInterval: scheduleWaitSeconds)
    }

    /// Each schedule changes the end of its voice. A restart of the engine, after which the held notes are scheduled
    /// again, sets the engine's sample time back to 0.
    private var scheduleMark: ScheduleMark {
        ScheduleMark(
            ends: events.keys.sorted().flatMap { events[$0]!.voices.map(\.busyUntil) },
            sampleTime: engine.manualRenderingSampleTime)
    }

    /// How many loops the bed holds in memory.
    func loopsHeld(by bed: String) -> Int {
        beds[bed]!.slots.filter { $0.loop != nil }.count
    }

    /// Whether the bed's prepared variant has loaded.
    func preparedLoaded(for bed: String) -> Bool {
        beds[bed]!.prepared?.loop != nil
    }

    /// Applies the Commands and waits for any bed loop they load.
    func applyAndLoad(_ commands: [Command]) async {
        apply(commands)
        await waitForBeds()
    }
}

func event(
    _ element: String, at time: Double, pan: Double = 0, distance: Double = 0, rate: Double = 1, release: Double? = nil
) -> Command {
    .play(
        EventPlay(
            element: element, variant: 0, clip: 0, time: time, pan: pan, distance: distance, rate: rate, level: 1,
            release: release))
}

func crossfade(_ element: String, to variant: Int, at time: Double, over duration: Double, startPoint: Double)
    -> Command
{
    .crossfade(BedCrossfade(element: element, variant: variant, time: time, duration: duration, startPoint: startPoint))
}
