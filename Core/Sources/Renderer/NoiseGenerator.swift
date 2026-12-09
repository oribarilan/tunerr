import AudioToolbox
import Conductor
import Foundation

/// Synthesizes one noise color on the render thread, with its own state for each output channel, so that the
/// channels are independent and the noise sounds wide. Nothing repeats: there is no loop, only a random generator with
/// a period of 2^64 - 1 samples.
///
/// `render` runs on the real-time audio thread. It allocates nothing, takes no locks and makes no Swift runtime
/// call: it only reads `let` properties and changes the channel states through an unsafe pointer.
final class NoiseGenerator: @unchecked Sendable {
    /// The gain on each color's raw samples at 48 kHz. Each color at one Volume has the same K-weighted loudness, and
    /// the Noise Scene at its defaults is as loud as the Forest's beds at theirs.
    // Loudness is ITU-R BS.1770 integrated loudness without gating, from offline renders at 48 kHz (the test
    // `theNoiseSceneAtItsDefaultsIsAsLoudAsTheForestBedsAtTheirs` checks it). The Forest's wind and stream at their
    // default Volumes (levels 0.484 and 0.1, no level movement, Dial or gust) measure -34.96 LUFS, the power mean of
    // its three variant pairs: -35.48, -34.71 and -34.74 LUFS. The Noise defaults (Brown 60% and Pink 25%: levels 0.576
    // and 0.1) have 0.342 times the power of one color at level 1, so each color needs -34.96 + 4.66 = -30.30 LUFS at
    // level 1. With the earlier gains of 0.0221, 0.00725 and 0.0221, white, pink and brown measured -36.12, -39.60 and
    // -46.09 LUFS at level 1, so each gain grows by the difference: 0.0432, 0.0212 and 0.136.
    static func gain(_ color: NoiseColor) -> Float {
        switch color {
        case .white: 0.0432
        case .pink: 0.0212
        case .brown: 0.136
        }
    }

    /// The corner that the brown integrator's leak sets, below hearing. Without a leak the sum would wander without
    /// limit.
    static let brownCornerHz = 20.0

    private let color: NoiseColor
    private let gain: Float
    private let leak: Float
    /// Keeps the brown noise at the RMS of the white noise it integrates: √(1 - leak²).
    private let leakCorrection: Float
    private let channelCount: Int
    private let channels: UnsafeMutablePointer<Channel>

    init(color: NoiseColor, sampleRate: Double, channels count: Int) {
        self.color = color
        // White spreads its power evenly up to half the sample rate. At a higher rate the same samples put less of it
        // in the band we hear, about 3 dB less at 96 kHz, so the gain grows with the rate. Pink and brown keep their
        // power where we hear it at any rate.
        gain = Self.gain(color) * (color == .white ? Float((sampleRate / 48000).squareRoot()) : 1)
        let leak = exp(-2 * Double.pi * Self.brownCornerHz / sampleRate)
        self.leak = Float(leak)
        leakCorrection = Float((1 - leak * leak).squareRoot())
        channelCount = count
        channels = .allocate(capacity: count)
        var seeds = SystemRandomNumberGenerator()
        // Xorshift needs a state other than 0.
        channels.initialize(repeating: Channel(random: 1), count: count)
        for index in 0..<count {
            channels[index].random = seeds.next() | 1
        }
    }

    deinit {
        channels.deinitialize(count: channelCount)
        channels.deallocate()
    }

    /// Fills each buffer of the list with `frames` samples of noise. A buffer beyond the channels gets silence.
    func render(frames: Int, into list: UnsafeMutablePointer<AudioBufferList>) {
        // The buffers follow one another to the end of the list, so the first one is one buffer before the end of a
        // one-buffer list. Plain pointer math: `UnsafeMutableAudioBufferListPointer` goes through calls into
        // CoreAudio's overlay that the compiler cannot see into.
        let buffers = UnsafeMutableRawPointer(list + 1).assumingMemoryBound(to: AudioBuffer.self) - 1
        for index in 0..<Int(list.pointee.mNumberBuffers) {
            guard let samples = buffers[index].mData?.assumingMemoryBound(to: Float.self) else { continue }
            if index < channelCount {
                fill(samples, frames: frames, from: channels + index)
            } else {
                samples.update(repeating: 0, count: frames)
            }
        }
    }

    private func fill(_ samples: UnsafeMutablePointer<Float>, frames: Int, from channel: UnsafeMutablePointer<Channel>)
    {
        switch color {
        case .white:
            for frame in 0..<frames {
                samples[frame] = gain * channel.pointee.nextWhite()
            }
        case .pink:
            for frame in 0..<frames {
                samples[frame] = gain * channel.pointee.nextPink()
            }
        case .brown:
            for frame in 0..<frames {
                samples[frame] = gain * channel.pointee.nextBrown(leak: leak, correction: leakCorrection)
            }
        }
    }

    /// The state of one channel.
    struct Channel {
        var random: UInt64
        var pinkFilter = PinkFilter()
        /// The brown integrator's output.
        var brownSum: Float = 0

        /// A uniform sample in [-1, 1) from xorshift64*.
        mutating func nextWhite() -> Float {
            random ^= random &>> 12
            random ^= random &<< 25
            random ^= random &>> 27
            // The high bits of the product are the well-mixed ones.
            return Float(Int32(truncatingIfNeeded: (random &* 0x2545_F491_4F6C_DD1D) &>> 32)) * 0x1p-31
        }

        mutating func nextPink() -> Float {
            pinkFilter.next(nextWhite())
        }

        /// White noise through a leaky integrator: -6 dB per octave above the corner.
        mutating func nextBrown(leak: Float, correction: Float) -> Float {
            brownSum = leak * brownSum + correction * nextWhite()
            return brownSum
        }
    }

    /// Paul Kellet's refined pink filter: a fixed bank of first-order low-passes on white noise, within 0.05 dB of
    /// -3 dB per octave above 9.2 Hz at 44.1 kHz. At another sample rate the response only slides along the
    /// frequency axis, which keeps the slope.
    struct PinkFilter {
        var b0: Float = 0
        var b1: Float = 0
        var b2: Float = 0
        var b3: Float = 0
        var b4: Float = 0
        var b5: Float = 0
        var b6: Float = 0

        mutating func next(_ white: Float) -> Float {
            b0 = 0.99886 * b0 + white * 0.055_517_9
            b1 = 0.99332 * b1 + white * 0.075_075_9
            b2 = 0.96900 * b2 + white * 0.153_852_0
            b3 = 0.86650 * b3 + white * 0.310_485_6
            b4 = 0.55000 * b4 + white * 0.532_952_2
            b5 = -0.7616 * b5 - white * 0.016_898_0
            let pink = b0 + b1 + b2 + b3 + b4 + b5 + b6 + white * 0.5362
            b6 = white * 0.115_926
            return pink
        }
    }
}
