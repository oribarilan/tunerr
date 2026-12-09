import AVFoundation

/// The nodes of a continuous Element: two players for the crossfade into a mixer for the level, then a low-pass for
/// the tone. A bed with a Space send also feeds the Space through a mixer at the send level.
final class Bed {
    struct Slot {
        let player = AVAudioPlayerNode()
        var fade = Ramp(0)
        /// The loop the player plays. It is released when the player has faded out.
        var loop: AVAudioPCMBuffer?
    }

    /// The clip of each variant.
    let files: [String]
    var level = Ramp(0)
    var cutoff = Ramp(20000)
    private(set) var slots = [Slot(), Slot()]
    private(set) var active = 0
    /// Counts crossfade requests. A loop that finishes loading after a newer request does not start.
    var request = 0
    var loading: Task<Void, Never>?
    /// The variant the bed rotates to next.
    var prepared: PreparedLoop?
    private let mixer = AVAudioMixerNode()
    private let lowPass = AVAudioUnitEQ(numberOfBands: 1)
    private let band: AVAudioUnitEQFilterParameters

    init(
        files: [String], engine: AVAudioEngine, output: AVAudioMixerNode, space: AVAudioMixerNode, send: Double,
        format: AVAudioFormat
    ) throws {
        self.files = files
        band = lowPass.bands[0]
        band.filterType = .lowPass
        band.frequency = 20000
        // Only a bed with a bright swell gets tone commands, and the first one turns the low-pass on.
        band.bypass = true
        engine.attach(mixer)
        engine.attach(lowPass)
        for (bus, slot) in slots.enumerated() {
            engine.attach(slot.player)
            try engine.connectNode(slot.player, to: mixer, fromBus: 0, toBus: bus, format: format)
        }
        try engine.connectNode(mixer, to: lowPass, format: format)
        try engine.connectBed(lowPass, to: output, space: space, send: send, format: format)
    }

    func setTone(cutoff target: Double, at time: Double, over seconds: Double) {
        band.bypass = false
        cutoff.move(to: target, at: time, over: seconds)
    }

    /// Starts `loop` on the idle player. From `time`, it fades in while the playing one fades out.
    func start(_ loop: AVAudioPCMBuffer, fadeSeconds: Double, at time: Double, in engine: AVAudioEngine) throws {
        let next = 1 - active
        let player = slots[next].player
        player.stop()
        if player.outputFormat(forBus: 0) != loop.format {
            // A change of format upstream of a mixer is allowed while the engine runs.
            try engine.connectNode(player, to: mixer, fromBus: 0, toBus: next, format: loop.format)
        }
        player.volume = 0
        player.scheduleBuffer(loop, at: nil, options: .loops)
        try player.playAudio()
        slots[next].loop = loop
        slots[next].fade = Ramp(0)
        slots[next].fade.move(to: 1, at: time, over: fadeSeconds)
        slots[active].fade.move(to: 0, at: time, over: fadeSeconds)
        active = next
    }

    /// After the engine stopped and was reset, its players hold nothing. The playing loop starts again from its
    /// start and a loop that was fading out is dropped.
    func restart() throws {
        for index in slots.indices where slots[index].loop != nil {
            slots[index].player.stop()
            if index == active, let loop = slots[index].loop {
                slots[index].player.scheduleBuffer(loop, at: nil, options: .loops)
                try slots[index].player.playAudio()
            } else {
                slots[index].loop = nil
                slots[index].fade = Ramp(0)
            }
        }
    }

    func step(at time: Double) {
        mixer.outputVolume = Float(level.value(at: time))
        band.frequency = Float(cutoff.value(at: time))
        for index in slots.indices {
            let fade = slots[index].fade.value(at: time)
            slots[index].player.volume = Float(fade)
            if index != active, fade == 0, slots[index].loop != nil {
                slots[index].player.stop()
                slots[index].loop = nil
            }
        }
    }
}

/// A bed variant loaded ahead of its crossfade.
final class PreparedLoop {
    let variant: Int
    let startPoint: Double
    var loading: Task<Void, Never>?
    /// Nil until it has loaded, and if it could not load.
    var loop: AVAudioPCMBuffer?

    init(variant: Int, startPoint: Double) {
        self.variant = variant
        self.startPoint = startPoint
    }
}

extension AVAudioEngine {
    /// Connects the last node of a continuous Element to the output and, with a send above 0, also to the Space through
    /// a mixer at the send level.
    func connectBed(
        _ node: AVAudioNode, to output: AVAudioMixerNode, space: AVAudioMixerNode, send: Double, format: AVAudioFormat
    ) throws {
        guard send > 0 else {
            try connectNode(node, to: output, fromBus: 0, toBus: output.nextAvailableInputBus, format: format)
            return
        }
        let sendMixer = AVAudioMixerNode()
        attach(sendMixer)
        let outputPoint = AVAudioConnectionPoint(node: output, bus: output.nextAvailableInputBus)
        try connectNode(
            node, to: [outputPoint, AVAudioConnectionPoint(node: sendMixer, bus: 0)], fromBus: 0, format: format)
        try connectNode(sendMixer, to: space, fromBus: 0, toBus: space.nextAvailableInputBus, format: format)
        sendMixer.outputVolume = Float(send)
    }
}
