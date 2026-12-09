import Foundation
import Testing

@testable import Conductor

@Test func withStaticSettingsEachLevelMovesWithinTwoAndAHalfDecibels() {
    let moves = levelMovesInDb(limit: 2.5)
    for (element, db) in moves {
        #expect(db.allSatisfy { abs($0) <= 2.5 + 1e-9 }, "\(element)")
        #expect(db.max()! - db.min()! > 1, "\(element) does not move")
    }
}

@Test func withTheSleepLimitEachLevelMovesWithinOneAndAHalfDecibels() {
    for (element, db) in levelMovesInDb(limit: 1.5) {
        #expect(db.allSatisfy { abs($0) <= 1.5 + 1e-9 }, "\(element)")
        #expect(db.max()! - db.min()! > 0.5, "\(element) does not move")
    }
}

@Test func noLevelMoveTakesLessThanFourSeconds() {
    for (element, db) in levelMovesInDb(limit: 2.5, seconds: 600) {
        // A stretch that only rises or only falls holds one or more moves. Skip the cut-off first and last.
        let steps = zip(db, db.dropFirst()).map { $1 - $0 }
        let rising = stretches(of: steps) { $0 > 0 }
        let falling = stretches(of: steps) { $0 < 0 }
        let moves = (rising.dropFirst().dropLast() + falling.dropFirst().dropLast()).map(\.count)
        #expect(moves.count > 20, "\(element)")
        // Each stretch counts its 100 ms steps.
        #expect(moves.allSatisfy { $0 >= 40 }, "\(element)")
    }
}

/// Each Element's level per tick, in dB from its Volume level, with the user changing nothing and steady wind.
private func levelMovesInDb(limit: Double, seconds: Double = 60) -> [String: [Double]] {
    let volumeLevels = ["wind": 0.55 * 0.55 * 1.6, "birds": 0.6 * 0.6]
    return volumeLevels.reduce(into: [:]) { result, entry in
        var conductor = conductor()
        conductor.levelMovementDb = limit
        conductor.controls["wind"]?.set(.swell, to: 0)
        result[entry.key] = conductor.levelsPerTick(of: entry.key, to: seconds).map { 20 * log10($0 / entry.value) }
    }
}
