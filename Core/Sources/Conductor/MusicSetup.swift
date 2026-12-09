import Foundation

/// The clock and the bus of a composed Scene.
public struct MusicSetup: Sendable {
    /// The name of the composer that writes the notes, such as "lofi".
    public var composer: String
    /// Beats per minute at Dial 0 and at Dial 1. Without a `tempoDial`, one value: the fixed tempo.
    public var tempo: ClosedRange<Double>
    /// The id of the Dial with a user control that sets the tempo. Nil for a Scene with one fixed tempo.
    public var tempoDial: String?
    public var stepsPerBeat: Int
    public var beatsPerBar: Int
    /// From 0 to 1: how far odd steps are late (see `MusicClock`).
    public var swing: Double
    /// With Focus, a Section lasts at least this many bars.
    public var focusMinBars: Int?
    public var delay: DelaySetup?
    public var compressor: CompressorSetup?
    /// The low-pass cutoff of the music bus in Hz at its darkest and its brightest.
    public var busTone: ClosedRange<Double>?
    /// How the Distance of each composed Element sounds.
    public var distance: MusicDistance
    /// The level in dB at the end of the music bus, after the compressor, which sets how loud the Scene plays against
    /// the others. 0 or less.
    public var outputDb = 0.0
    /// A factor on the length of each Section without bars, by Purpose. A Purpose with no entry has the factor 1.
    public var sectionScale: [Purpose: Double] = [:]

    /// The tempo for a Dial value from 0 to 1, in a straight line across `tempo`.
    public func bpm(dialValue: Double) -> Double {
        tempo.lowerBound + (tempo.upperBound - tempo.lowerBound) * dialValue
    }
}

/// How the Distance of a composed Element sounds. Farther sends more to the Space and is duller. It is not quieter
/// unless `dryFarDb` says so.
public struct MusicDistance: Equatable, Sendable {
    /// The Space send at Distance 0 and at Distance 1, in a straight line between.
    public var sendNear: Double
    public var sendFar: Double
    /// The low-pass cutoff in Hz at Distance 0 and at Distance 1. Each step of Distance divides it by the same ratio.
    public var cutoffNear: Double
    public var cutoffFar: Double
    /// The dry level in dB at Distance 1, in a straight line in dB from 0 dB at Distance 0. 0 or less.
    public var dryFarDb = 0.0

    public init(sendNear: Double, sendFar: Double, cutoffNear: Double, cutoffFar: Double, dryFarDb: Double = 0) {
        self.dryFarDb = dryFarDb
        self.sendNear = sendNear
        self.sendFar = sendFar
        self.cutoffNear = cutoffNear
        self.cutoffFar = cutoffFar
    }

    public func send(at distance: Double) -> Double {
        sendNear + (sendFar - sendNear) * distance
    }

    public func cutoff(at distance: Double) -> Double {
        cutoffNear * pow(cutoffFar / cutoffNear, distance)
    }
}

/// The echo that Elements with a `delaySend` feed.
public struct DelaySetup: Equatable, Sendable {
    /// The delay time in steps.
    public var steps: Int
    public var feedback: Double
    /// The low-pass cutoff of the echo in Hz.
    public var cutoff: Double
}

/// The compressor on the music bus.
public struct CompressorSetup: Equatable, Sendable {
    /// dBFS.
    public var threshold: Double
    /// dB of level that the bus keeps free above its mean.
    public var headroom: Double
    /// Seconds.
    public var attack: Double
    /// Seconds.
    public var release: Double
}

/// A slow wobble of an Element's level.
public struct Tremolo: Equatable, Sendable {
    /// Hz.
    public var rate: Double
    /// From 0 to 1.
    public var depth: Double
}
