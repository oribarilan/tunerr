import Foundation

/// "Resume after update": set when Tunerr fades a playing Scene out to relaunch for an update. A launch less than 2
/// minutes later plays the last Scene again. A launch without a fresh mark opens it paused, as always.
public struct ResumeMark {
    static let key = "resumeAfterUpdate"
    static let lifetime: TimeInterval = 2 * 60

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func set(at now: Date = .now) {
        defaults.set(now, forKey: Self.key)
    }

    /// Deletes the mark, as when an install failed and no relaunch comes.
    public func clear() {
        defaults.removeObject(forKey: Self.key)
    }

    /// True when the mark is younger than 2 minutes, and not dated in the future. It deletes the mark, so it works
    /// once.
    public func take(at now: Date = .now) -> Bool {
        guard let marked = defaults.object(forKey: Self.key) as? Date else { return false }
        defaults.removeObject(forKey: Self.key)
        let age = now.timeIntervalSince(marked)
        return age >= 0 && age < Self.lifetime
    }
}
