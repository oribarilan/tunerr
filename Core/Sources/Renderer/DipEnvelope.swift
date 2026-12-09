import Conductor
import Foundation

/// The gain of an Element under the notes of its dip source (see `LevelDip`). With no setup or no trigger the gain is
/// exactly 1. Triggers arrive up to a second ahead of their time, so they stay sorted.
struct DipEnvelope {
    var setup: LevelDip?
    private var triggers: [Double] = []

    /// How many triggers are kept, for tests.
    var triggerCount: Int { triggers.count }

    mutating func trigger(at time: Double) {
        triggers.insert(time, at: triggers.firstIndex { $0 > time } ?? triggers.endIndex)
    }

    /// The gain from the latest trigger at or before `time`: `depth` while it holds, then back toward 1.
    func gain(at time: Double) -> Double {
        guard let setup, let trigger = triggers.last(where: { $0 <= time }) else { return 1 }
        let sinceHold = time - trigger - setup.hold
        if sinceHold <= 0 { return setup.depth }
        return 1 - (1 - setup.depth) * exp(-sinceHold / setup.recovery)
    }

    /// Drops every trigger before the latest one at or before `time`, which no later time reads.
    mutating func prune(before time: Double) {
        guard let latest = triggers.lastIndex(where: { $0 <= time }) else { return }
        triggers.removeFirst(latest)
    }

    mutating func clear() {
        triggers.removeAll()
    }
}
