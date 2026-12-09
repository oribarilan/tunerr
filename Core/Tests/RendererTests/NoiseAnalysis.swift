import AVFoundation
import Accelerate

@testable import Renderer

/// A complex FFT of a fixed power-of-two size, in place.
final class FFT {
    let size: Int
    private let log2Size: vDSP_Length
    private let setup: FFTSetupD

    init(log2Size: Int) {
        size = 1 << log2Size
        self.log2Size = vDSP_Length(log2Size)
        setup = vDSP_create_fftsetupD(self.log2Size, FFTRadix(kFFTRadix2))!
    }

    deinit { vDSP_destroy_fftsetupD(setup) }

    /// The inverse leaves out the 1 / size.
    func transform(real: inout [Double], imag: inout [Double], inverse: Bool = false) {
        real.withUnsafeMutableBufferPointer { real in
            imag.withUnsafeMutableBufferPointer { imag in
                var split = DSPDoubleSplitComplex(realp: real.baseAddress!, imagp: imag.baseAddress!)
                vDSP_fft_zipD(
                    setup, &split, 1, log2Size, FFTDirection(inverse ? kFFTDirection_Inverse : kFFTDirection_Forward))
            }
        }
    }

    /// The spectrum of real samples, zero-padded to the size.
    func spectrum(_ samples: some Collection<Double>) -> (real: [Double], imag: [Double]) {
        var real = Array(samples) + Array(repeating: 0, count: size - samples.count)
        var imag = [Double](repeating: 0, count: size)
        transform(real: &real, imag: &imag)
        return (real, imag)
    }
}

/// The power in each octave band, from `low` up to `low` times 2^bands. Each band adds up the bins in [f, 2f) of
/// the mean of Hann-windowed power spectra of 8192 samples that do not overlap. The factor of the window and the FFT
/// size is the same for every band and every sample rate, so it cancels in a ratio of band powers.
func octaveBandPowers(_ samples: [Float], rate: Double, from low: Double, bands: Int) -> [Double] {
    let fft = FFT(log2Size: 13)
    let window = (0..<fft.size).map { 0.5 - 0.5 * cos(2 * Double.pi * Double($0) / Double(fft.size)) }
    var power = [Double](repeating: 0, count: fft.size / 2)
    let starts = Array(stride(from: 0, through: samples.count - fft.size, by: fft.size))
    for start in starts {
        let (real, imag) = fft.spectrum(zip(samples[start..<(start + fft.size)], window).map { Double($0) * $1 })
        for bin in power.indices {
            power[bin] += (real[bin] * real[bin] + imag[bin] * imag[bin]) / Double(starts.count)
        }
    }
    let binHz = rate / Double(fft.size)
    return (0..<bands).map { band in
        let from = low * pow(2, Double(band))
        return power.indices.filter { Double($0) * binHz >= from && Double($0) * binHz < 2 * from }
            .map { power[$0] }.reduce(0, +)
    }
}

/// Looks for a repeat: the largest correlation between the signal's first `window` samples and any later stretch of
/// `window` samples, at every lag, by FFT cross-correlation (overlap-save).
///
/// It compares first differences, not the samples. Brown noise is mostly low end, so two unrelated 1 s stretches of it
/// share only about 60 independent values and correlate by chance by 0.1 or more. The difference whitens it, and a
/// repeat in the samples is a repeat in their differences.
final class RepeatSearch {
    private let window: Int
    private let fft = FFT(log2Size: 17)
    private var reference: (real: [Double], imag: [Double])?
    private var referenceNorm = 0.0
    private var previous: Float?
    /// The differences after the reference that are not searched yet.
    private var pending: [Double] = []
    private(set) var largest = 0.0

    init(window: Int) {
        precondition(window < fft.size / 2)
        self.window = window
    }

    func append(_ samples: UnsafeBufferPointer<Float>) {
        guard let last = samples.last else { return }
        // Each sample less the one before it. The very first sample has none before it and gives 0.
        let before = [previous ?? samples[0]] + samples.dropLast()
        pending += vDSP.floatToDouble(vDSP.subtract(samples, before))
        previous = last
        if reference == nil, pending.count >= window {
            let first = pending[..<window]
            referenceNorm = first.map { $0 * $0 }.reduce(0, +).squareRoot()
            reference = fft.spectrum(first)
            pending.removeFirst(window)
        }
        while reference != nil, pending.count >= fft.size {
            search(pending[..<fft.size])
            // The next segment starts at the first lag this one could not reach.
            pending.removeFirst(fft.size - window + 1)
        }
    }

    /// Searches the rest and returns the largest correlation.
    func finish() -> Double {
        if reference != nil, pending.count >= window { search(pending[...]) }
        pending = []
        return largest
    }

    /// The correlation at each lag where the whole window lies inside `segment`.
    private func search(_ segment: ArraySlice<Double>) {
        guard let reference else { return }
        let samples = Array(segment)
        let lags = samples.count - window + 1
        var (real, imag) = fft.spectrum(samples)
        // The conjugate of the reference's spectrum times the segment's gives the cross-correlation.
        reference.real.withUnsafeBufferPointer { referenceReal in
            reference.imag.withUnsafeBufferPointer { referenceImag in
                real.withUnsafeMutableBufferPointer { real in
                    imag.withUnsafeMutableBufferPointer { imag in
                        var a = DSPDoubleSplitComplex(
                            realp: UnsafeMutablePointer(mutating: referenceReal.baseAddress!),
                            imagp: UnsafeMutablePointer(mutating: referenceImag.baseAddress!))
                        var b = DSPDoubleSplitComplex(realp: real.baseAddress!, imagp: imag.baseAddress!)
                        vDSP_zvmulD(&a, 1, &b, 1, &b, 1, vDSP_Length(fft.size), -1)
                    }
                }
            }
        }
        fft.transform(real: &real, imag: &imag, inverse: true)
        // The energy of the window at each lag, for the norm.
        var energy = [Double](repeating: 0, count: lags)
        vDSP_vswsumD(vDSP.square(samples), 1, &energy, 1, vDSP_Length(lags), vDSP_Length(window))
        let norms = vDSP.multiply(referenceNorm * Double(fft.size), vForce.sqrt(energy))
        largest = max(largest, vDSP.maximumMagnitude(vDSP.divide(real[..<lags], norms)))
    }
}

/// The K-weighting of ITU-R BS.1770, a high shelf and then a high-pass, designed for any sample rate. The design is
/// Brecht De Man's derivation of the 48 kHz coefficients that the standard gives.
enum KWeighting {
    /// Each section as b0, b1, b2, a1, a2, with a0 = 1.
    static func coefficients(rate: Double) -> (shelf: [Double], highPass: [Double]) {
        var k = tan(Double.pi * 1681.974450955533 / rate)
        let shelfQ = 0.7071752369554196
        let high = pow(10, 3.999843853973347 / 20)
        let band = pow(high, 0.4996667741545416)
        var a0 = 1 + k / shelfQ + k * k
        let shelf = [
            (high + band * k / shelfQ + k * k) / a0, 2 * (k * k - high) / a0, (high - band * k / shelfQ + k * k) / a0,
            2 * (k * k - 1) / a0, (1 - k / shelfQ + k * k) / a0,
        ]
        k = tan(Double.pi * 38.13547087602444 / rate)
        let passQ = 0.5003270373238773
        a0 = 1 + k / passQ + k * k
        let highPass = [1, -2, 1, 2 * (k * k - 1) / a0, (1 - k / passQ + k * k) / a0]
        return (shelf, highPass)
    }
}

/// The loudness of a steady sound, in LUFS: BS.1770 integrated loudness without gating, for left and right.
struct LoudnessMeter {
    private var filters: [vDSP.Biquad<Float>]
    /// The sum of each channel's squared K-weighted samples.
    private var sums: [Double]
    private var frames = 0

    init(rate: Double, channels: Int = 2) {
        let (shelf, highPass) = KWeighting.coefficients(rate: rate)
        let filter = vDSP.Biquad(coefficients: shelf + highPass, channelCount: 1, sectionCount: 2, ofType: Float.self)!
        filters = Array(repeating: filter, count: channels)
        sums = Array(repeating: 0, count: channels)
    }

    mutating func add(_ buffer: AVAudioPCMBuffer) {
        for channel in sums.indices {
            let samples = UnsafeBufferPointer(start: buffer.floatChannelData![channel], count: Int(buffer.frameLength))
            sums[channel] += Double(vDSP.sumOfSquares(filters[channel].apply(input: samples)))
        }
        frames += Int(buffer.frameLength)
    }

    /// The power that the loudness comes from: the sum over the channels of each one's mean square.
    var power: Double { sums.map { $0 / Double(frames) }.reduce(0, +) }

    static func lufs(power: Double) -> Double { -0.691 + 10 * log10(power) }
}

extension SceneRenderer {
    /// Renders `settle` seconds, then `seconds` more, and returns the K-weighted power of the second part (see
    /// `LoudnessMeter`). It steps the ramps before each block.
    func loudnessPower(seconds: Double, settle: Double = 0.5) throws -> Double {
        let rate = engine.manualRenderingFormat.sampleRate
        var meter = LoudnessMeter(rate: rate)
        let block = engine.manualRenderingMaximumFrameCount
        let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: block)!
        var done: AVAudioFramePosition = 0
        let total = AVAudioFramePosition(((settle + seconds) * rate).rounded())
        while done < total {
            stepRamps()
            let frames = AVAudioFrameCount(min(AVAudioFramePosition(block), total - done))
            let status = try engine.renderOffline(frames, to: buffer)
            precondition(status == .success, "Offline render failed: \(status)")
            if Double(done) >= settle * rate { meter.add(buffer) }
            done += AVAudioFramePosition(frames)
        }
        return meter.power
    }

    /// Renders `settle` seconds, then returns the left channel of `seconds` more. It steps the ramps before each block.
    func renderLeft(seconds: Double, settle: Double = 0.5) throws -> [Float] {
        let rate = engine.manualRenderingFormat.sampleRate
        let block = engine.manualRenderingMaximumFrameCount
        let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: block)!
        var left: [Float] = []
        let skip = Int((settle * rate).rounded())
        let total = skip + Int((seconds * rate).rounded())
        while left.count < total {
            stepRamps()
            let frames = AVAudioFrameCount(min(Int(block), total - left.count))
            let status = try engine.renderOffline(frames, to: buffer)
            precondition(status == .success, "Offline render failed: \(status)")
            left += UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(frames))
        }
        return Array(left[skip...])
    }
}
