import Foundation

/// When an update that Sparkle downloaded in the background may install and relaunch Tunerr: after 15 minutes with no
/// Scene playing and the Tunerr menu closed. A menu bar app may run for weeks without a quit, so it cannot wait for
/// the quit. The time counts from the last change of either, or from when the update was ready.
public struct QuietTime: Sendable {
    public static let length: TimeInterval = 15 * 60

    private var playing: Bool
    private var menuOpen: Bool
    private var since: Date

    public init(playing: Bool, menuOpen: Bool, at now: Date) {
        self.playing = playing
        self.menuOpen = menuOpen
        since = now
    }

    public mutating func playingChanged(_ playing: Bool, at now: Date) {
        self.playing = playing
        since = now
    }

    public mutating func menuChanged(open: Bool, at now: Date) {
        menuOpen = open
        since = now
    }

    public func allowsInstall(at now: Date) -> Bool {
        !playing && !menuOpen && now.timeIntervalSince(since) >= Self.length
    }
}
