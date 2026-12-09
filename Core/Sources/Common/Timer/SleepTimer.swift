/// A timer that pauses the Scene when it ends. It counts on the renderer's clock, which stands still while the Scene
/// is paused, so a pause stops the timer and playing again continues it. The values come from the sleep timer
/// defaults in `research/reports/Listening targets and tuning defaults.md`.
struct SleepTimer: Equatable, Sendable {
    /// The lengths the Timer button offers, in minutes.
    static let presets = [15, 30, 45, 60, 90]
    /// The length of a Sleep session's timer while the listener has saved no Sleep timer choice.
    static let sleepDefaultMinutes = 45
    /// The lengths a custom time can have, in minutes.
    static let customMinutes = 5...600

    let minutes: Int
    /// When the timer started, in seconds on the renderer's clock.
    let start: Double

    var seconds: Double { Double(minutes) * 60 }

    func secondsLeft(at time: Double) -> Double {
        max(0, start + seconds - time)
    }

    /// The whole minutes left, rounded up, as the Timer button shows them.
    func minutesLeft(at time: Double) -> Int {
        Int((secondsLeft(at: time) / 60).rounded(.up))
    }

    /// The fade lasts the last 10 minutes, or the second half of a timer shorter than 20 minutes.
    var fadeSeconds: Double { min(600, seconds / 2) }

    /// From 0 to 1: how far the fade at the end has gone, in a straight line.
    func fade(at time: Double) -> Double {
        min(max((time - (start + seconds - fadeSeconds)) / fadeSeconds, 0), 1)
    }

    func isOver(at time: Double) -> Bool {
        secondsLeft(at: time) == 0
    }

    /// The length a Sleep session starts its timer with: the listener's saved Sleep choice, or the default while
    /// there is none. Nil when the saved choice is Off, stored as 0.
    static func sleepStart(savedChoice: Int?) -> Int? {
        let minutes = savedChoice ?? sleepDefaultMinutes
        return minutes > 0 ? minutes : nil
    }
}
