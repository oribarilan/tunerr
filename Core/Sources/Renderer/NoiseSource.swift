import AVFoundation
import Conductor

/// The nodes of a noise Element: a source node that synthesizes the noise into a mixer for the level, connected where
/// a bed's low-pass would be.
final class NoiseSource {
    var level = Ramp(0)
    private let mixer = AVAudioMixerNode()
    private let source: AVAudioSourceNode

    init(
        color: NoiseColor, engine: AVAudioEngine, output: AVAudioMixerNode, space: AVAudioMixerNode, send: Double,
        format: AVAudioFormat
    ) throws {
        // The generator writes one buffer of 32-bit floats per channel.
        precondition(
            format.commonFormat == .pcmFormatFloat32 && !format.isInterleaved,
            "Noise needs deinterleaved 32-bit float audio, not \(format)")
        let generator = NoiseGenerator(
            color: color, sampleRate: format.sampleRate, channels: Int(format.channelCount))
        source = AVAudioSourceNode(format: format) { _, _, frames, buffers in
            generator.render(frames: Int(frames), into: buffers)
            return noErr
        }
        engine.attach(source)
        engine.attach(mixer)
        try engine.connectNode(source, to: mixer, format: format)
        try engine.connectBed(mixer, to: output, space: space, send: send, format: format)
        mixer.outputVolume = 0
    }

    func step(at time: Double) {
        mixer.outputVolume = Float(level.value(at: time))
    }
}
