import Conductor
import Foundation

/// The level of a held note, from 0 to 1, as the prototype's `setTargetAtTime` curves. From the start the level rises
/// as `1 − e^(−3t/fadeIn)`. From the release it falls as `e^(−3t/fadeOut)` from the level reached, and it is 0 from
/// the release plus `1.8 × fadeOut`.
struct HoldEnvelope {
    /// The note is silent this many fade-outs after its release.
    static let fadeOutsToSilence = 1.8

    let start: Double
    let hold: Hold
    /// When the fade-out starts. Nil holds the note.
    private(set) var releaseTime: Double?

    init(start: Double, hold: Hold, release: Double?) {
        self.start = start
        self.hold = hold
        releaseTime = release
    }

    /// When the note is silent. Nil while it is not released.
    var end: Double? { releaseTime.map { $0 + Self.fadeOutsToSilence * hold.fadeOut } }

    /// Starts the fade-out at `time`. A release later than the one set changes nothing, so a note never lasts longer.
    mutating func release(at time: Double) {
        releaseTime = min(releaseTime ?? time, time)
    }

    func gain(at time: Double) -> Double {
        guard let releaseTime else { return rise(at: time) }
        if let end, time >= end { return 0 }
        if time < releaseTime { return rise(at: time) }
        return rise(at: releaseTime) * exp(-3 * (time - releaseTime) / hold.fadeOut)
    }

    private func rise(at time: Double) -> Double {
        if time < start { return 0 }
        return hold.fadeIn > 0 ? 1 - exp(-3 * (time - start) / hold.fadeIn) : 1
    }
}
