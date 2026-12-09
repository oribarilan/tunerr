import AVFoundation
import Conductor
import os

/// Plays a Scene's Commands through AVAudioEngine.
///
/// Each bed is two players (for the crossfade) into a mixer and a low-pass. Each noise Element is a source node that
/// synthesizes the noise into a mixer, connected as a bed is. Each event Element has a pool of voices, six unless the
/// Scene sets another number, and each voice sends to the master and to the Space, the one reverb of the Scene. The
/// master holds the headroom and the Purpose level and feeds a peak limiter. In a music Scene the Elements and the Space
/// feed the music bus instead, which feeds the master (see `MusicBus`).
///
/// The renderer has its own clock, `time`. Give that clock to the conductor, so that Command times are times on it.
public actor SceneRenderer {
    /// One conductor tick, so the conductor's stream of targets gives a level with no corners.
    static let levelRampSeconds = 0.1
    static let rampStep = Duration.milliseconds(10)
    static let purposeFadeSeconds = 1.0
    /// Play fades the Scene in, and pause fades it out, over this time unless the caller gives another.
    public static let playFadeSeconds = 1.0
    /// With this master gain a bed at full Volume (gain 1.6) reaches the limiter at unity, as with the prototype's
    /// default master of 0.64. The limiter catches the peaks when several Elements are loud together.
    static let headroom = 1 / 1.6
    /// The limiter can pass a peak a hair above its ceiling, so the output sits 0.3 dB below full scale.
    static let limiterTrim = 0.966
    static let log = Logger(subsystem: "app.tunerr", category: "Renderer")

    let engine: AVAudioEngine
    let master: AVAudioMixerNode
    /// Plays nothing. Its timeline is the renderer's clock, the same in real-time and offline rendering.
    let clock: AVAudioPlayerNode
    private let loadClip: @Sendable (String) throws -> AVAudioPCMBuffer
    let beds: [String: Bed]
    let noises: [String: NoiseSource]
    let events: [String: EventVoices]
    /// Nil for a Scene without music, whose graph has no music nodes.
    let musicBus: MusicBus?
    private var purpose = Purpose.relax
    private var masterLevel = Ramp(headroom)
    /// The play and pause fade.
    var playLevel = Ramp(1)
    /// The overall volume.
    private var volumeLevel = Ramp(1)
    /// When the pause fade ends and the engine pauses. Nil when no pause is due.
    var pauseTime: Double?
    /// From `play()` until `pause()`, or until the system pauses the Scene.
    var playing = false {
        didSet {
            #if os(macOS)
                watchOtherAudio(playing)
            #endif
        }
    }
    /// The system paused the Scene for an interruption, such as a call, while it played.
    var interrupted = false
    var otherAudioMode = OtherAudioMode.duck
    /// The system hints that another app plays audio, such as a podcast, and that secondary audio should go quiet.
    var otherAudioPlays = false
    /// Whether the Scene plays quieter for other audio (see `SceneRenderer+OtherAudio.swift`).
    var ducked = false
    var duckLevel = Ramp(1)
    private(set) var started = false
    /// A test sets this to make the next engine start throw this error once.
    var engineStartError: Error?

    func set(engineStartError error: Error?) { engineStartError = error }
    #if os(macOS)
        /// The output device the engine played on when it last started (see `SceneRenderer+OutputDevice.swift`).
        var outputDevice: AudioDeviceID?
        /// Tells whether another app plays sound. Nil in offline rendering.
        var otherAudioWatcher: OtherAudioWatcher?
        /// Reads the watcher each second while the Scene plays (see `SceneRenderer+OtherAudio.swift`).
        var otherAudioTask: Task<Void, Never>?
    #endif
    private var steadyClock = SteadyClock()
    private(set) var rampTask: Task<Void, Never>?
    private(set) var watchTask: Task<Void, Never>?
    /// How the playback changed without the listener asking.
    public nonisolated let changes: AsyncStream<PlaybackChange>
    let changeContinuation: AsyncStream<PlaybackChange>.Continuation

    /// Builds the audio graph and decodes every event clip with `loadClip`, which gets a clip's file name. Bed
    /// clips are decoded later, in the background, when a bed starts or rotates.
    public init(scene: Scene, loadClip: @escaping @Sendable (String) throws -> AVAudioPCMBuffer) throws {
        try self.init(scene: scene, loadClip: loadClip, offlineSampleRate: nil)
    }

    /// With `offlineSampleRate`, the engine renders offline at that rate, for tests.
    init(
        scene: Scene, loadClip: @escaping @Sendable (String) throws -> AVAudioPCMBuffer, offlineSampleRate: Double?
    ) throws {
        let engine = AVAudioEngine()
        if let offlineSampleRate {
            try engine.enableManualRenderingMode(
                .offline, format: Self.stereo(offlineSampleRate), maximumFrameCount: 4096)
        }
        let format = Self.stereo(engine.outputNode.outputFormat(forBus: 0).sampleRate)
        let master = AVAudioMixerNode()
        let space = AVAudioMixerNode()
        let reverb = AVAudioUnitReverb()
        let limiter = AVAudioUnitEffect(
            audioComponentDescription: AudioComponentDescription(
                componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_PeakLimiter,
                componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))
        let clock = AVAudioPlayerNode()
        for node in [master, space, reverb, limiter, clock] {
            engine.attach(node)
        }
        try engine.connectNode(master, to: limiter, format: format)
        try engine.connectNode(limiter, to: engine.mainMixerNode, format: format)
        try engine.connectNode(space, to: reverb, format: format)
        let musicBus = try scene.music.map { try MusicBus(setup: $0, engine: engine, output: master, format: format) }
        let output = musicBus?.input ?? master
        try engine.connectNode(reverb, to: output, fromBus: 0, toBus: output.nextAvailableInputBus, format: format)
        try engine.connectNode(clock, to: master, fromBus: 0, toBus: master.nextAvailableInputBus, format: format)
        // Open question in the design: pick the preset by ear on the device. Space seconds and decay do not map to
        // a preset; the wet level does.
        reverb.loadFactoryPreset(.mediumHall)
        reverb.wetDryMix = 100
        space.outputVolume = Float(scene.space.wet)
        master.outputVolume = Float(Self.headroom)
        engine.mainMixerNode.outputVolume = Float(Self.limiterTrim)

        var beds: [String: Bed] = [:]
        var noises: [String: NoiseSource] = [:]
        var events: [String: EventVoices] = [:]
        for element in scene.elements {
            if let color = element.sound.noise {
                noises[element.id] = try NoiseSource(
                    color: color, engine: engine, output: output, space: space, send: element.placement.spaceSend,
                    format: format)
                continue
            }
            guard !element.sound.variants.isEmpty, element.sound.variants.allSatisfy({ !$0.clips.isEmpty }) else {
                throw RendererError.noClips(element: element.id)
            }
            switch element.timing {
            case .continuous:
                beds[element.id] = try Bed(
                    files: element.sound.variants.map { $0.clips[0].file }, engine: engine, output: output,
                    space: space, send: element.placement.spaceSend, format: format)
            case .random, .composed:
                // A loop variant plays as decoded: the render tool makes its file loop with no seam.
                let clips = try element.sound.variants.map { try $0.clips.map { try loadClip($0.file) } }
                guard Set(clips.joined().map(\.format)).count == 1 else {
                    throw RendererError.mixedFormats(element: element.id)
                }
                let random = if case .random = element.timing { true } else { false }
                let far = element.delaySendFar ?? element.delaySend
                let delay =
                    max(element.delaySend, far) > 0
                    ? musicBus?.delaySend.map { (bus: $0, near: element.delaySend, far: far) } : nil
                events[element.id] = try EventVoices(
                    clips: clips, variantVoices: element.sound.variants.map(\.voice),
                    count: element.voices ?? EventVoices.defaultCount, fadesIn: random, engine: engine,
                    dry: output, space: space, delay: delay, musicDistance: element.musicDistance)
                events[element.id]?.dip.setup = element.dip
            }
        }
        self.engine = engine
        self.master = master
        self.clock = clock
        self.loadClip = loadClip
        self.beds = beds
        self.noises = noises
        self.events = events
        self.musicBus = musicBus
        #if os(macOS)
            otherAudioWatcher = offlineSampleRate == nil ? OtherAudioWatcher() : nil
        #endif
        (changes, changeContinuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(8))
    }

    /// Seconds on the renderer's clock. It starts at 0 when the engine starts and does not jump (see `SteadyClock`).
    public var time: Double { readClock().seconds }

    /// How many events each event Element dropped, by Element id.
    var droppedEvents: [String: Int] { events.mapValues(\.dropped) }

    /// Reads the clock once. In real-time rendering the render thread moves each node's render time on its own,
    /// so every time in one batch of Commands comes from this one reading.
    func readClock() -> ClockReading {
        guard let node = clock.lastRenderTime, node.isSampleTimeValid, let player = clock.playerTime(forNodeTime: node)
        else { return ClockReading(seconds: steadyClock.seconds, hostTime: nil) }
        return ClockReading(
            seconds: steadyClock.read(Double(player.sampleTime) / player.sampleRate),
            hostTime: node.isHostTimeValid ? node.hostTime : nil)
    }

    /// Sets the audio session, starts the engine, the 10 ms level ramps and the watch on the audio session (see
    /// `SceneRenderer+Session.swift`). In offline rendering the tests step the ramps, so neither runs. A second call
    /// does nothing. If the session or the engine fails to start, the renderer stays not started and a new call
    /// starts again from the beginning.
    public func start() throws {
        guard !started else { return }
        try activateSession()
        try startEngine()
        started = true
        guard !engine.isInManualRenderingMode else { return }
        rampTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let renderer = self else { return }
                await renderer.stepRamps()
                try? await Task.sleep(for: Self.rampStep)
            }
        }
        watchTask = watchSession()
    }

    /// Starts the Scene, or resumes it after `pause()`, and fades it in.
    public func play(fadeSeconds: Double = playFadeSeconds) throws {
        if !started {
            try startSilent()
        } else if !engine.isRunning {
            try resumeEngine()
        }
        playing = true
        interrupted = false
        pauseTime = nil
        playLevel.move(to: 1, at: time, over: fadeSeconds)
        readOtherAudioHint()
    }

    /// Starts the engine and the clock with the Scene silent, so that Commands can load its bed loops before
    /// `play(fadeSeconds:)` fades it in. Does nothing once started.
    public func startSilent() throws {
        guard !started else { return }
        playLevel = Ramp(0)
        try start()
    }

    /// Waits until each bed has loaded its prepared loop and the loop of its last crossfade.
    public func waitForBeds() async {
        for bed in beds.values {
            await bed.prepared?.loading?.value
            await bed.loading?.value
        }
    }

    /// Fades the Scene out, then pauses the engine so that no audio plays.
    public func pause(fadeSeconds: Double = playFadeSeconds) {
        let now = time
        playing = false
        interrupted = false
        playLevel.move(to: 0, at: now, over: fadeSeconds)
        pauseTime = now + fadeSeconds
    }

    /// Fades a playing Scene out, then stops the engine and ends the level ramps and the watch on the audio session,
    /// so that nothing keeps the renderer alive. Call it when the Scene is done; the renderer does not play again.
    public func stop(fadeSeconds: Double = playFadeSeconds) async {
        if playing, engine.isRunning {
            pause(fadeSeconds: fadeSeconds)
            try? await Task.sleep(for: .seconds(fadeSeconds))
        }
        playing = false
        pauseTime = nil
        rampTask?.cancel()
        watchTask?.cancel()
        engine.stop()
    }

    /// The playback category keeps the Scene playing with the silent switch on and in the background. Its options
    /// follow the other-audio mode.
    func activateSession() throws {
        try setSessionCategory()
        #if os(iOS)
            try AVAudioSession.sharedInstance().setActive(true)
        #endif
    }

    func setSessionCategory() throws {
        #if os(iOS)
            try AVAudioSession.sharedInstance().setCategory(.playback, options: otherAudioMode.categoryOptions)
        #endif
    }

    /// Starts the stopped engine with the session active. Whether the engine was paused or stopped, it starts from a
    /// reset: the reverb and the limiter lose the tail from before, and each bed starts its loop again. The Scene is
    /// silent then, so the jump in the loops cannot be heard. After the reset a voice's player still says it plays but
    /// renders nothing it schedules, so each voice stops here and `startEngine` plays it again. A voice with a short
    /// note is then free for the next note. A voice with a held note stays busy, and the note starts its loop again,
    /// so it sounds at once.
    func resumeEngine() throws {
        try activateSession()
        engine.reset()
        for voice in events.values.flatMap(\.voices) {
            voice.stop()
        }
        clearDips()
        try startEngine()
        for bed in beds.values {
            try bed.restart()
        }
        let clock = readClock()
        for element in events.values {
            element.restartHeld(clock: clock)
        }
    }

    /// Sets the level of the whole Scene, from 0 to 1, with the square law of an Element's Volume. No Element's
    /// level changes.
    public func setOverallVolume(_ volume: Double) {
        let volume = min(max(volume, 0), 1)
        volumeLevel.move(to: volume * volume, at: time, over: Self.levelRampSeconds)
    }

    func startEngine() throws {
        if let error = engineStartError {
            engineStartError = nil
            throw error
        }
        try engine.start()
        #if os(macOS)
            outputDevice = currentOutputDevice
        #endif
        try clock.playAudio()
        for voice in events.values.flatMap(\.voices) {
            try voice.player.playAudio()
        }
    }

    /// With Sleep, each new event fades in and the whole Scene plays quieter.
    public func setPurpose(_ purpose: Purpose) {
        self.purpose = purpose
        masterLevel.move(
            to: Self.headroom * pow(10, purpose.sceneLevelDb / 20), at: time, over: Self.purposeFadeSeconds)
    }

    /// Commands for an Element the Scene lacks are ignored, and so is an event whose time has passed (after a
    /// pause, the conductor catches up with events in the past).
    public func apply(_ commands: [Command]) {
        apply(commands, at: readClock())
    }

    func apply(_ commands: [Command], at clock: ClockReading) {
        let now = clock.seconds
        for command in commands {
            switch command {
            case .setLevel(let element, let level):
                beds[element]?.level.move(to: level, at: now, over: Self.levelRampSeconds)
                noises[element]?.level.move(to: level, at: now, over: Self.levelRampSeconds)
                events[element]?.level.move(to: level, at: now, over: Self.levelRampSeconds)
            case .setTone(let element, let cutoff):
                beds[element]?.setTone(cutoff: cutoff, at: now, over: Self.levelRampSeconds)
                events[element]?.setTone(cutoff: cutoff, at: now, over: Self.levelRampSeconds)
            case .play(let event):
                guard event.time >= now else { continue }
                triggerDips(for: event)
                events[event.element]?.play(event, fadeInSeconds: purpose.eventFadeInSeconds, clock: clock)
            case .crossfade(let fade):
                crossfade(fade, at: now)
            case .prepare(let element, let variant, let startPoint):
                prepare(element, variant: variant, startPoint: startPoint)
            case .setWobble(let element, let rate, let depth):
                events[element]?.wobble = Wobble(rate: rate, depth: depth)
            case .setBusTone(let cutoff, let time):
                musicBus?.setTone(cutoff: cutoff, at: max(time, now))
            case .setDelay(let seconds):
                musicBus?.setDelay(seconds: seconds)
            case .releaseHeld(let element, let time):
                events[element]?.releaseHeld(at: time)
            case .setNoteGain(let element, let voice, let gain):
                events[element]?.setNoteGain(gain, voice: voice, at: now, over: Self.levelRampSeconds)
            case .setHeldDistance(let element, let distance):
                events[element]?.setHeldDistance(distance, at: now)
            case .report:
                break
            }
        }
    }

    /// Loads the variant in the background, ready for its crossfade.
    private func prepare(_ element: String, variant: Int, startPoint: Double) {
        guard let bed = beds[element] else { return }
        let next = PreparedLoop(variant: variant, startPoint: startPoint)
        let file = bed.files[variant]
        next.loading = Task {
            do {
                next.loop = try await Self.loadLoop(file, startPoint: startPoint, using: loadClip)
            } catch {
                Self.log.error("Could not load bed clip \(file, privacy: .public): \(error, privacy: .public)")
            }
        }
        bed.prepared = next
    }

    /// Fades to the prepared loop at the commanded time. A variant that was not prepared, such as the first one,
    /// loads in the background and fades in once it is ready.
    private func crossfade(_ fade: BedCrossfade, at now: Double) {
        guard let bed = beds[fade.element] else { return }
        bed.request += 1
        let request = bed.request
        let prepared = bed.prepared.flatMap {
            $0.variant == fade.variant && $0.startPoint == fade.startPoint ? $0 : nil
        }
        bed.prepared = nil
        let file = bed.files[fade.variant]
        bed.loading = Task {
            do {
                await prepared?.loading?.value
                let loop =
                    if let ready = prepared?.loop { ready } else {
                        try await Self.loadLoop(file, startPoint: fade.startPoint, using: loadClip)
                    }
                guard bed.request == request else { return }
                try bed.start(loop, fadeSeconds: fade.duration, at: max(fade.time, time), in: engine)
            } catch {
                Self.log.error("Could not play bed clip \(file, privacy: .public): \(error, privacy: .public)")
            }
        }
    }

    @concurrent
    private static func loadLoop(
        _ file: String, startPoint: Double, using loadClip: @Sendable (String) throws -> AVAudioPCMBuffer
    ) async throws -> sending AVAudioPCMBuffer {
        try seamlessLoop(loadClip(file), startPoint: startPoint, clip: file)
    }

    /// Moves every level, fade and tone one step along its ramp. The timer calls it every 10 ms.
    func stepRamps() {
        let now = time
        master.outputVolume = Float(
            masterLevel.value(at: now) * playLevel.value(at: now) * volumeLevel.value(at: now)
                * duckLevel.value(at: now))
        if let pauseTime, now >= pauseTime {
            self.pauseTime = nil
            engine.pause()
        }
        for bed in beds.values {
            bed.step(at: now)
        }
        for noise in noises.values {
            noise.step(at: now)
        }
        for element in events.values {
            element.step(at: now)
        }
        musicBus?.step(at: now)
    }

    private static func stereo(_ sampleRate: Double) -> AVAudioFormat {
        // Standard formats with two channels and a positive rate always exist.
        AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
    }
}

/// The renderer's clock without jumps. The clock player's time starts again at 0 when the engine restarts, and it
/// can jump ahead after a pause or while the app is suspended. The steady clock goes on from its last time instead, so
/// that the ramps, the voices and the conductor never see a jump and the conductor never catches up with a burst of
/// past ticks.
struct SteadyClock {
    /// A step between two readings larger than this, or a step back, is a jump. The ramps read the clock every 10 ms.
    static let largestStep = 0.5

    /// The last time read. 0 before the first reading.
    private(set) var seconds = 0.0
    private var offset = 0.0
    private var lastRaw: Double?

    /// The steady time for a reading of the clock player's time.
    mutating func read(_ raw: Double) -> Double {
        if let lastRaw, raw < lastRaw || raw - lastRaw > Self.largestStep {
            offset += lastRaw - raw
        }
        lastRaw = raw
        seconds = raw + offset
        return seconds
    }
}

/// One reading of the renderer's clock.
struct ClockReading {
    var seconds: Double
    /// Nil in offline rendering, where the renders and the actor take turns and cannot overlap.
    var hostTime: UInt64?
}
