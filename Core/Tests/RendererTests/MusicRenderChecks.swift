import AVFoundation
import Foundation
import Testing

@testable import Conductor
@testable import Renderer

// Offline render checks that every music Scene's tests share.

/// The repository's `Resources` folder.
let resources = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "Resources")

/// The folder of the bundled audio of the Scene `id`.
func audioFolder(of id: String) -> URL { resources.appending(path: "Audio/\(id)") }

/// The bundled Scene `id`, loaded as the app loads it, starting in the Section `start` when one is given.
func bundledScene(_ id: String, start: String? = nil) throws -> Scene {
    var scene = try Scene(file: resources.appending(path: "Scenes/\(id).json"), audioFolder: audioFolder(of: id))
    if let start { scene.start = start }
    return scene
}

/// Runs the conductor over `scene` and an offline renderer in 0.1 s ticks for `seconds`, as the player does, and
/// renders in 480-frame blocks. `tempo` sets the Tempo Dial and `amount` every Element's Amount. `keep` filters the
/// Commands the renderer gets. `beforeTick` can change the conductor before each tick, given the tick's time. Returns
/// the output, the plays that were kept and the renderer.
func render(
    _ scene: Scene, seconds: Double, seed: UInt64, purpose: Purpose = .relax, tempo: Double? = nil,
    amount: Double? = nil, keep: (Command) -> Bool = { _ in true },
    beforeTick: (inout SceneConductor<SeededGenerator>, Double) -> Void = { _, _ in }
) async throws -> (output: Output, plays: [EventPlay], renderer: SceneRenderer) {
    let renderer = try SceneRenderer(
        scene: scene, loadClip: { try SceneRenderer.decodeClip(at: audioFolder(of: scene.id).appending(path: $0)) },
        offlineSampleRate: outputRate)
    try await renderer.startEngine()
    var conductor = SceneConductor(scene: scene, startTime: 0, generator: SeededGenerator(seed: seed), purpose: purpose)
    if let tempo { conductor.userDials["tempo"] = tempo }
    if let amount { conductor.setAmounts(to: amount) }
    var output = Output()
    var plays: [EventPlay] = []
    for tick in 0..<Int((seconds * 10).rounded()) {
        beforeTick(&conductor, Double(tick) / 10)
        let commands = conductor.advance(to: Double(tick) / 10).filter(keep)
        plays += commands.plays
        await renderer.apply(commands)
        if commands.contains(where: { if case .crossfade = $0 { true } else { false } }) {
            await renderer.waitForBeds()
        }
        try await renderer.render(seconds: 0.1, into: &output)
    }
    return (output, plays, renderer)
}

/// Plays `scene` for 4 s, pauses it as the player does (the ticks go on through the fade, then the engine pauses),
/// plays it again and renders 4 s more, in 0.1 s ticks on the renderer's clock. Returns the audio before the pause
/// and after the second play.
func renderPauseAndPlay(_ scene: Scene, seed: UInt64) async throws -> (before: Output, after: Output) {
    let renderer = try SceneRenderer(
        scene: scene, loadClip: { try SceneRenderer.decodeClip(at: audioFolder(of: scene.id).appending(path: $0)) },
        offlineSampleRate: outputRate)
    var conductor = SceneConductor(scene: scene, startTime: 0, generator: SeededGenerator(seed: seed))
    func ticks(_ seconds: Double, into output: inout Output) async throws {
        for _ in 0..<Int((seconds * 10).rounded()) {
            await renderer.applyAndLoad(conductor.advance(to: await renderer.time))
            try await renderer.render(seconds: 0.1, into: &output)
        }
    }
    var before = Output()
    var fade = Output()
    var after = Output()
    try await renderer.play(fadeSeconds: 0)
    try await ticks(4, into: &before)
    await renderer.pause()
    try await ticks(1, into: &fade)
    await renderer.stepRamps()
    #expect(await !renderer.engine.isRunning)
    try await renderer.play()
    try await ticks(4, into: &after)
    return (before, after)
}

/// Writes rendered audio as a 16-bit stereo WAV file.
func write(_ output: Output, to path: String) throws {
    let format = AVAudioFormat(standardFormatWithSampleRate: outputRate, channels: 2)!
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(output.left.count))!
    buffer.frameLength = AVAudioFrameCount(output.left.count)
    buffer.floatChannelData![0].update(from: output.left, count: output.left.count)
    buffer.floatChannelData![1].update(from: output.right, count: output.right.count)
    let settings: [String: Any] = [
        AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: outputRate, AVNumberOfChannelsKey: 2,
        AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false,
    ]
    let file = try AVAudioFile(
        forWriting: URL(filePath: path), settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
    try file.write(from: buffer)
}

/// The conductor's plays against the renderer's rule for a free voice: a voice is busy from the tick that schedules
/// a note until the note, or its release fade, ends, at the Tempo Dial's `tempo` and, when given, every Amount at
/// `amount`. Returns the most voices each Element had
/// busy at once.
func voicesInUse(
    _ scene: Scene, purpose: Purpose, tempo: Double, amount: Double? = nil, seed: UInt64, seconds: Double
) -> [String: Int] {
    var conductor = SceneConductor(scene: scene, startTime: 0, generator: SeededGenerator(seed: seed), purpose: purpose)
    conductor.userDials["tempo"] = tempo
    if let amount { conductor.setAmounts(to: amount) }
    var voices = BusyVoices(scene: scene)
    for tick in 0...Int(seconds * 10) {
        let now = Double(tick) / 10
        voices.note(conductor.advance(to: now), at: now)
    }
    return voices.most
}

/// The voices that each Element has busy, by the renderer's rule for a free voice. A short note is busy from the tick
/// that schedules it until the note, or its release fade, ends. A held note is busy until its release plus its fade
/// to silence, and for ever while it has no release. A `releaseHeld` releases the Element's held notes that start
/// before its time, also one that comes later, as the renderer does.
struct BusyVoices {
    private struct Busy {
        var start: Double
        var end: Double
        /// Nil for a short note.
        var fadeOut: Double?
    }

    private let elements: [String: SceneElement]
    private var busy: [String: [Busy]] = [:]
    private var latestRelease: [String: Double] = [:]
    /// The most voices each Element had busy at once.
    private(set) var most: [String: Int] = [:]
    /// The held notes that start before a release of their Element that the conductor sent before them.
    private(set) var heldBeforeSentRelease: [EventPlay] = []

    init(scene: Scene) {
        elements = Dictionary(uniqueKeysWithValues: scene.elements.map { ($0.id, $0) })
    }

    /// Takes the Commands of the tick at `now`, in their order.
    mutating func note(_ commands: [Command], at now: Double) {
        for command in commands {
            switch command {
            case .releaseHeld(let element, let time):
                latestRelease[element] = max(latestRelease[element] ?? -.infinity, time)
                busy[element] = busy[element]?.map { release($0, at: time) }
            case .play(let play):
                busy[play.element, default: []].removeAll { $0.end <= now }
                busy[play.element, default: []].append(voice(of: play))
                most[play.element] = max(most[play.element] ?? 0, busy[play.element]!.count)
            default:
                break
            }
        }
    }

    /// How many voices of the Element are busy at `time`. `heldOnly` counts only held notes.
    func count(_ element: String, at time: Double, heldOnly: Bool = false) -> Int {
        (busy[element] ?? []).filter { $0.end > time && (!heldOnly || $0.fadeOut != nil) }.count
    }

    private mutating func voice(of play: EventPlay) -> Busy {
        guard let hold = play.hold else {
            let length = elements[play.element]!.sound.variants[play.variant].clips[play.clip].duration / play.rate
            return Busy(
                start: play.time, end: min(play.time + length, (play.release ?? .infinity) + Voice.releaseSeconds))
        }
        var held = Busy(start: play.time, end: .infinity, fadeOut: hold.fadeOut)
        if let release = play.release { held = self.release(held, at: release) }
        if let sent = latestRelease[play.element], play.time < sent {
            heldBeforeSentRelease.append(play)
            held = release(held, at: sent)
        }
        return held
    }

    /// A held note that starts before `time` fades out from `time`, unless an earlier release ends it sooner.
    private func release(_ voice: Busy, at time: Double) -> Busy {
        guard let fadeOut = voice.fadeOut, voice.start < time else { return voice }
        var released = voice
        released.end = min(voice.end, time + HoldEnvelope.fadeOutsToSilence * fadeOut)
        return released
    }
}

/// Renders the bundled Scene `id` in Relax with seed 3 in 0.1 s ticks up to the end of `window`, as the player does,
/// and returns the RMS in dBFS of its left channel in `window` (seconds) after two one-pole high-passes at 150 Hz, a
/// rough stand-in for the low cut of a loudness meter. The Scene starts in the Section `start` when one is given.
func loudness(of id: String, start: String? = nil, window: ClosedRange<Double> = 20...60) async throws -> Double {
    let scene = try bundledScene(id, start: start)
    let renderer = try SceneRenderer(
        scene: scene, loadClip: { try SceneRenderer.decodeClip(at: audioFolder(of: id).appending(path: $0)) },
        offlineSampleRate: outputRate)
    try await renderer.startEngine()
    var conductor = SceneConductor(scene: scene, startTime: 0, generator: SeededGenerator(seed: 3))
    var output = Output()
    for tick in 0..<Int((window.upperBound * 10).rounded()) {
        await renderer.applyAndLoad(conductor.advance(to: Double(tick) / 10))
        try await renderer.render(seconds: 0.1, into: &output)
    }
    let a = Float(exp(-2 * Double.pi * 150 / outputRate))
    func highPass(_ x: [Float]) -> [Float] {
        var (lastX, lastY): (Float, Float) = (0, 0)
        return x.map { sample in
            lastY = a * (lastY + sample - lastX)
            lastX = sample
            return lastY
        }
    }
    return 20 * log10(rms(highPass(highPass(Array(output.left(window.lowerBound, window.upperBound))))))
}

/// Collects the left channel of a node's output with a tap.
final class Tap: @unchecked Sendable {
    private let lock = NSLock()
    private var left: [Float] = []

    init(_ node: AVAudioNode) throws {
        try node.installAudioTap(onBus: 0, bufferSize: 480, format: nil) { [self] tapped, _ in
            let buffer = AVAudioPCMBuffer(copying: tapped)
            let samples = UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))
            lock.withLock { left += samples }
        }
    }

    /// The RMS level in dB of the left channel from one time up to another, on the tap's own timeline.
    func level(_ from: Double, _ to: Double) -> Double {
        lock.withLock { 20 * log10(rms(left[Int(from * outputRate)..<Int(to * outputRate)])) }
    }
}

/// The RMS levels in dB at the compressor's input and output for a 1 kHz sine at `db` over the threshold of the
/// compressor in `music`.
func compressorLevels(music: MusicSetup, overThreshold db: Double) async throws -> (input: Double, output: Double) {
    let threshold = try #require(music.compressor).threshold
    let amplitude = Float(gain(db: threshold + db) * 2.squareRoot())
    let renderer = try await renderer(
        events: ["bed": TestClip(seconds: 3, signal: .sine(frequency: 1000, amplitude: amplitude), channels: 2)],
        music: music)
    let (input, output) = try #require(try await renderer.compressorTaps())
    await renderer.apply([.setLevel(element: "bed", level: 1), event("bed", at: 0)])
    var rendered = Output()
    try await renderer.render(seconds: 2.5, into: &rendered)
    return (input.level(1, 2), output.level(1, 2))
}

extension SceneRenderer {
    /// Taps on the compressor's input (the tone's output) and on its output. Nil without a compressor.
    func compressorTaps() throws -> (input: Tap, output: Tap)? {
        guard let bus = musicBus, let compressor = bus.compressor else { return nil }
        return (try Tap(bus.tone), try Tap(compressor))
    }

    var toneFeedsCompressor: Bool {
        guard let bus = musicBus, let compressor = bus.compressor else { return false }
        return engine.outputConnectionPoints(for: bus.tone, outputBus: 0).map(\.node) == [compressor]
    }

    var compressorFeedsTheOutputLevelIntoMaster: Bool {
        guard let bus = musicBus, let compressor = bus.compressor else { return false }
        return engine.outputConnectionPoints(for: compressor, outputBus: 0).map(\.node) == [bus.outputLevel]
            && engine.outputConnectionPoints(for: bus.outputLevel, outputBus: 0).map(\.node) == [master]
    }
}

extension SceneConductor {
    /// Sets the Amount of every Element that has one.
    mutating func setAmounts(to amount: Double) {
        for id in controls.keys where controls[id]?[.amount] != nil { controls[id]?.set(.amount, to: amount) }
    }
}
