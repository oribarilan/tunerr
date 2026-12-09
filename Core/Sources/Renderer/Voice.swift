import AVFoundation
import Conductor

/// The nodes of a random or composed Element: its clips and a pool of voices.
final class EventVoices {
    static let defaultCount = 6

    var level = Ramp(0)
    var wobble = Wobble()
    /// The Element's dip under the notes of its source (see `SceneRenderer+Dips.swift`).
    var dip = DipEnvelope()
    /// By variant, then clip.
    let clips: [[AVAudioPCMBuffer]]
    let voices: [Voice]
    /// How many events were dropped: with every voice busy, or with a release too early for the fade.
    private(set) var dropped = 0
    /// Whether new events fade in when the Purpose asks for it. Composed notes do not, so that drum attacks stay sharp.
    let fadesIn: Bool
    /// A composed Element's Distance. Nil gives the event Distance.
    let musicDistance: MusicDistance?
    /// The latest time of a release of the Element's held notes (see `releaseHeld(at:)`). Only the latest is kept, so
    /// a held note that arrives after two releases ends at the later one.
    var latestHeldRelease = -Double.infinity
    /// The composer's tone and gains per voice name (see `EventVoices+Layer.swift`).
    var layer: LayerControls

    /// `variantVoices` holds the voice name of each variant.
    init(
        clips: [[AVAudioPCMBuffer]], variantVoices: [String?], count: Int, fadesIn: Bool, engine: AVAudioEngine,
        dry: AVAudioMixerNode, space: AVAudioMixerNode, delay: Voice.DelaySend? = nil,
        musicDistance: MusicDistance? = nil
    ) throws {
        self.clips = clips
        self.fadesIn = fadesIn
        self.musicDistance = musicDistance
        layer = LayerControls(variantVoices: variantVoices)
        let format = clips[0][0].format
        voices = try (0..<count).map { _ in
            try Voice(format: format, engine: engine, dry: dry, space: space, delay: delay)
        }
    }

    /// Plays the event on a free voice. With every voice busy, or with a release too early for the fade, the event
    /// is dropped.
    func play(_ event: EventPlay, fadeInSeconds: Double, clock: ClockReading) {
        let time = clock.seconds
        guard event.release.map({ $0 + Voice.releaseSeconds > event.time }) ?? true,
            let voice = voices.first(where: { $0.busyUntil <= time })
        else {
            dropped += 1
            return
        }
        voice.play(
            clips[event.variant][event.clip], event, fadeInSeconds: fadesIn ? fadeInSeconds : 0,
            musicDistance: musicDistance, clock: clock)
        releaseIfDue(voice, at: latestHeldRelease)
        voice.updateLowPass(tone: layer.tone?.value(at: time))
        voice.updateGain(of: self, at: time)
    }

    func step(at time: Double) {
        dip.prune(before: time)
        let tone = layer.tone?.value(at: time)
        for voice in voices {
            voice.updateLowPass(tone: tone)
            voice.updateGain(of: self, at: time)
        }
    }
}

/// Player → varispeed (pitch) → low-pass (distance and layer tone) → mixer (level), which sends to the dry bus, the
/// Space and, with a delay send, the music delay.
final class Voice {
    /// The music delay's input and the level a voice feeds it at Distance 0 and at Distance 1, in a straight line
    /// between.
    typealias DelaySend = (bus: AVAudioMixerNode, near: Double, far: Double)

    /// A released note fades to silence over this time.
    static let releaseSeconds = 0.03

    let player = AVAudioPlayerNode()
    private let varispeed = AVAudioUnitVarispeed()
    private let lowPass = AVAudioUnitEQ(numberOfBands: 1)
    private let band: AVAudioUnitEQFilterParameters
    private let mixer = AVAudioMixerNode()
    private let dry: AVAudioMixingDestination
    private let send: AVAudioMixingDestination
    private let delaySend: AVAudioMixingDestination?
    private let delayLevels: (near: Double, far: Double)
    /// The voice is free again from this time. A held note keeps it until its fade-out ends, and for ever until it
    /// is released.
    var busyUntil: Double { held.map { $0.envelope.end ?? .infinity } ?? noteEnd }
    /// When the short note ends.
    private var noteEnd = -Double.infinity
    /// The held note that the voice plays. It stays through `stop()`, so that `restartHeld(clock:)` can start its
    /// loop again.
    var held: HeldNote?
    private var start = 0.0
    private var fadeInSeconds = 0.0
    /// The faded copy of the clip that a released note plays. The voice holds it until the next note, so that its
    /// memory is freed on the actor and not on the render thread.
    private var releasedClip: AVAudioPCMBuffer?
    /// The event's gain on top of the Element level.
    private(set) var gain = 0.0
    /// The variant of the note, which names its voice.
    private(set) var variant = 0
    /// The low-pass cutoff of the note's Distance, and the cutoff last set on the low-pass: the lower of it and the
    /// layer tone (see `updateLowPass(tone:)`).
    private var distanceCutoff: Double
    private var cutoff: Float
    /// The mixer's output volume as last set. The ramps run every 10 ms for every voice, so an unchanged volume is
    /// not set again.
    private var volume: Float = 0

    init(
        format: AVAudioFormat, engine: AVAudioEngine, dry dryBus: AVAudioMixerNode, space: AVAudioMixerNode,
        delay: DelaySend? = nil
    ) throws {
        band = lowPass.bands[0]
        band.filterType = .lowPass
        band.bypass = false
        cutoff = band.frequency
        distanceCutoff = Double(cutoff)
        for node in [player, varispeed, lowPass, mixer] {
            engine.attach(node)
        }
        try engine.connectNode(player, to: varispeed, format: format)
        try engine.connectNode(varispeed, to: lowPass, format: format)
        try engine.connectNode(lowPass, to: mixer, format: format)
        let dryPoint = AVAudioConnectionPoint(node: dryBus, bus: dryBus.nextAvailableInputBus)
        let spacePoint = AVAudioConnectionPoint(node: space, bus: space.nextAvailableInputBus)
        let delayPoint = delay.map { AVAudioConnectionPoint(node: $0.bus, bus: $0.bus.nextAvailableInputBus) }
        try engine.connectNode(
            mixer, to: [dryPoint, spacePoint] + [delayPoint].compactMap { $0 }, fromBus: 0, format: format)
        // The mixer was just connected to each, so each destination exists.
        dry = mixer.destination(forMixer: dryBus, bus: dryPoint.bus)!
        send = mixer.destination(forMixer: space, bus: spacePoint.bus)!
        delaySend = delayPoint.map { [mixer] in mixer.destination(forMixer: $0.node!, bus: $0.bus)! }
        delayLevels = delay.map { ($0.near, $0.far) } ?? (0, 0)
        mixer.outputVolume = 0
    }

    /// Schedules the clip at the event's time as a sample time on the player's timeline. The player is always
    /// playing; behind the varispeed its timeline runs at the clip's rate times the playback rate. The player's
    /// place comes from the same clock reading as `clock.seconds`: in real time through its host time, offline from
    /// the last render, which the actor waits for. A `musicDistance` places a composed note (see `place(at:_:)`), and
    /// leaves its level. The caller then sets the low-pass with `updateLowPass(tone:)`.
    func play(
        _ clip: AVAudioPCMBuffer, _ event: EventPlay, fadeInSeconds: Double, musicDistance: MusicDistance?,
        clock: ClockReading
    ) {
        // A held note that ended after the last ramp step still loops, so it ends here.
        if held != nil { endHeld() }
        let clipRate = clip.format.sampleRate
        let distance = event.distance
        if let musicDistance {
            place(at: distance, musicDistance)
            gain = event.level
        } else {
            // Distance as in the prototype: up to 20 dB quieter, the low-pass falls from 16 kHz to 1.6 kHz and the
            // Space send rises from 0.06 to 0.61.
            distanceCutoff = 16000 * pow(0.1, distance)
            send.volume = Float(0.06 + 0.55 * distance)
            gain = event.level * pow(0.1, distance)
            setDelaySend(at: distance)
        }
        variant = event.variant
        dry.pan = Float(event.pan)
        send.pan = Float(event.pan)
        delaySend?.pan = Float(event.pan)
        varispeed.rate = Float(event.rate)
        start = event.time
        self.fadeInSeconds = fadeInSeconds
        held = event.hold.map {
            HeldNote(
                envelope: HoldEnvelope(start: event.time, hold: $0, release: event.release), loop: clip,
                rate: event.rate)
        }
        // A released note plays a copy of the clip that fades to silence and ends there, so that the player holds
        // no rest of it when the voice takes the next note. A held note loops the clip and fades by its envelope.
        releasedClip = event.release.flatMap {
            guard held == nil else { return nil }
            let framesPerSecond = clipRate * event.rate
            return clip.released(
                at: max(0, ($0 - event.time) * framesPerSecond), fadeFrames: Self.releaseSeconds * framesPerSecond)
        }
        let clip = releasedClip ?? clip
        noteEnd = held == nil ? event.time + Double(clip.frameLength) / clipRate / event.rate : -.infinity
        let now =
            clock.hostTime.flatMap { player.playerTime(forNodeTime: AVAudioTime(hostTime: $0)) }?.sampleTime
            ?? player.sampleTime
        let ahead = AVAudioFramePosition(((event.time - clock.seconds) * clipRate * event.rate).rounded())
        player.scheduleBuffer(
            clip, at: AVAudioTime(sampleTime: now + ahead, atRate: clipRate), options: held == nil ? [] : .loops)
    }

    /// Stops the player, with nothing scheduled. A short note frees the voice. A held note keeps it, for
    /// `restartHeld(clock:)` to start its loop again.
    func stop() {
        player.stop()
        noteEnd = -.infinity
        releasedClip = nil
        volume = 0
        mixer.outputVolume = 0
    }

    /// Sets the mixer to the note's gain from `element` (see `EventVoices.noteGain(of:at:)`).
    func updateGain(of element: EventVoices, at time: Double) {
        if let end = held?.envelope.end, time >= end { endHeld() }
        let target = time < busyUntil ? Float(element.noteGain(of: self, at: time)) : 0
        guard target != volume else { return }
        volume = target
        mixer.outputVolume = target
    }

    /// The fade-in of a new event, from 0 to 1.
    func fadeIn(at time: Double) -> Double {
        fadeInSeconds > 0 ? min(max((time - start) / fadeInSeconds, 0), 1) : 1
    }

    /// Sets the Distance of a composed note: its low-pass cutoff, which `updateLowPass(tone:)` then sets, its Space
    /// send, its delay send and its dry level.
    func place(at distance: Double, _ musicDistance: MusicDistance) {
        distanceCutoff = musicDistance.cutoff(at: distance)
        send.volume = Float(musicDistance.send(at: distance))
        dry.volume = Float(musicDistance.dryGain(at: distance))
        setDelaySend(at: distance)
    }

    /// Sets the low-pass to the lower of the Distance cutoff and the layer `tone`, only when that changes.
    func updateLowPass(tone: Double?) {
        let lower = Float(min(distanceCutoff, tone ?? .infinity))
        guard lower != cutoff else { return }
        cutoff = lower
        band.frequency = lower
    }

    private func setDelaySend(at distance: Double) {
        delaySend?.volume = Float(delayLevels.near + (delayLevels.far - delayLevels.near) * distance)
    }

    /// Stops the held note's loop and frees the voice. The player plays again at once, ready for the next note; with
    /// the engine stopped, the engine's start plays it.
    private func endHeld() {
        held = nil
        noteEnd = -.infinity
        player.stop()
        guard player.engine?.isRunning == true else { return }
        do {
            try player.playAudio()
        } catch {
            SceneRenderer.log.error("Could not play a voice after its held note: \(error, privacy: .public)")
        }
    }
}

extension AVAudioPCMBuffer {
    /// A copy that fades in a straight line from 1 at frame `fadeStart` to 0 over `fadeFrames`, and ends there. If
    /// the buffer ends sooner, the fade is over the frames that are left. Nil when the buffer ends before the fade
    /// starts. For float audio, as the decoded clips are.
    func released(at fadeStart: Double, fadeFrames: Double) -> AVAudioPCMBuffer? {
        let start = Int(fadeStart.rounded())
        let length = min(Int(frameLength), start + max(Int(fadeFrames.rounded()), 1))
        guard start < length, let source = floatChannelData,
            let copy = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(length)),
            let target = copy.floatChannelData
        else { return nil }
        copy.frameLength = AVAudioFrameCount(length)
        let fade = length - start
        for channel in 0..<Int(format.channelCount) {
            target[channel].update(from: source[channel], count: length)
            for frame in start..<length {
                target[channel][frame] *= Float(length - 1 - frame) / Float(max(fade - 1, 1))
            }
        }
        return copy
    }
}

extension AVAudioPlayerNode {
    /// Where the player is on its own timeline, as of the last render. 0 before the first render.
    var sampleTime: AVAudioFramePosition {
        guard let node = lastRenderTime, node.isSampleTimeValid, let player = playerTime(forNodeTime: node) else {
            return 0
        }
        return player.sampleTime
    }
}
