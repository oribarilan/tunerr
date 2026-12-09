import AVFoundation
import Conductor

/// The scene bus of a music Scene. Every Element and the Space feed `input`, which goes through the tone (a low-pass
/// that the conductor moves), the compressor and the Scene's output level into the master. A delay, when the Scene
/// sets one, takes the sends of the voices with a delay send and returns into `input`, so the echoes are toned and
/// compressed with the rest.
final class MusicBus {
    /// The tone's cutoff when the Scene sets no range for it.
    static let openCutoff = 20000.0
    /// The tone glides to a new cutoff over this time, as the prototype's glide with its 0.8 s time constant
    /// (lofi.html:553) mostly does.
    static let toneGlideSeconds = 2.0

    let input = AVAudioMixerNode()
    let tone = AVAudioUnitEQ(numberOfBands: 1)
    let compressor: AVAudioUnitEffect?
    /// The Scene's output level, after the compressor.
    let outputLevel = AVAudioMixerNode()
    /// What the voices with a delay send feed. Nil when the Scene sets no delay.
    let delaySend: AVAudioMixerNode?
    private let delay: AVAudioUnitDelay?
    private var cutoff: Ramp
    /// The cutoffs still to come, by the time their glide starts. A glide waits here until its time comes, so a
    /// cutoff meant for a later bar line does not move the tone early. A new glide starts from the current cutoff.
    private var pendingTones: [(cutoff: Double, time: Double)] = []

    init(setup: MusicSetup, engine: AVAudioEngine, output: AVAudioMixerNode, format: AVAudioFormat) throws {
        cutoff = Ramp(setup.busTone?.upperBound ?? Self.openCutoff)
        let band = tone.bands[0]
        band.filterType = .lowPass
        band.bypass = false
        band.frequency = Float(cutoff.value(at: 0))
        compressor = setup.compressor.map(Self.compressor)
        engine.attach(input)
        engine.attach(tone)
        try engine.connectNode(input, to: tone, format: format)
        if let compressor {
            engine.attach(compressor)
            try engine.connectNode(tone, to: compressor, format: format)
        }
        engine.attach(outputLevel)
        try engine.connectNode(compressor ?? tone, to: outputLevel, format: format)
        try engine.connectNode(
            outputLevel, to: output, fromBus: 0, toBus: output.nextAvailableInputBus, format: format)
        outputLevel.outputVolume = Float(pow(10, setup.outputDb / 20))

        guard let echo = setup.delay else {
            delaySend = nil
            delay = nil
            return
        }
        let send = AVAudioMixerNode()
        let delay = AVAudioUnitDelay()
        delay.feedback = Float(echo.feedback * 100)
        delay.lowPassCutoff = Float(echo.cutoff)
        delay.wetDryMix = 100
        engine.attach(send)
        engine.attach(delay)
        try engine.connectNode(send, to: delay, format: format)
        try engine.connectNode(delay, to: input, fromBus: 0, toBus: input.nextAvailableInputBus, format: format)
        delaySend = send
        self.delay = delay
    }

    func setDelay(seconds: Double) {
        delay?.delayTime = seconds
    }

    /// Glides to the cutoff from `time`. It replaces the cutoffs still to come from that time on.
    func setTone(cutoff target: Double, at time: Double) {
        pendingTones.removeAll { $0.time >= time }
        pendingTones.append((target, time))
    }

    func step(at time: Double) {
        while let next = pendingTones.first, next.time <= time {
            pendingTones.removeFirst()
            cutoff.move(to: next.cutoff, at: next.time, over: Self.toneGlideSeconds)
        }
        tone.bands[0].frequency = Float(cutoff.value(at: time))
    }

    /// Apple's dynamics processor with the Scene's threshold, headroom, attack and release.
    private static func compressor(_ setup: CompressorSetup) -> AVAudioUnitEffect {
        let unit = AVAudioUnitEffect(
            audioComponentDescription: AudioComponentDescription(
                componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_DynamicsProcessor,
                componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))
        let values = [
            (kDynamicsProcessorParam_Threshold, setup.threshold), (kDynamicsProcessorParam_HeadRoom, setup.headroom),
            (kDynamicsProcessorParam_AttackTime, setup.attack), (kDynamicsProcessorParam_ReleaseTime, setup.release),
        ]
        for (parameter, value) in values {
            let status = unit.withAudioUnit {
                AudioUnitSetParameter($0, parameter, kAudioUnitScope_Global, 0, AudioUnitParameterValue(value), 0)
            }
            if status != noErr {
                SceneRenderer.log.error(
                    "Could not set compressor parameter \(parameter) to \(value): status \(status)")
            }
        }
        return unit
    }
}
