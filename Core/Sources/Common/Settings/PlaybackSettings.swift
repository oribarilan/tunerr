import Foundation
import Observation
import Renderer

extension OtherAudioMode {
    /// The name that Settings shows.
    public var displayName: String {
        switch self {
        case .duck: "Duck under other audio"
        case .pause: "Pause other audio"
        case .alongside: "Play alongside"
        }
    }
}

/// The other-audio modes that an app offers, and the mode it uses until the listener picks one.
public struct OtherAudioChoices: Sendable {
    public let modes: [OtherAudioMode]
    public let defaultMode: OtherAudioMode

    /// Pause other audio by default: only that mode gets the lock screen, Control Center and headphone controls,
    /// because iOS gives them only to an app that does not mix with other audio.
    public static let iPhone = OtherAudioChoices(modes: OtherAudioMode.allCases, defaultMode: .pause)
    /// A Mac has no audio session, so Tunerr cannot pause other apps' audio there.
    public static let mac = OtherAudioChoices(modes: [.duck, .alongside], defaultMode: .duck)

    /// The choices of the platform that runs the app.
    public static var current: OtherAudioChoices {
        #if os(macOS)
            .mac
        #else
            .iPhone
        #endif
    }
}

/// The settings that Settings shows, stored in `UserDefaults`. The open Scene follows each change at once.
@MainActor @Observable
public final class PlaybackSettings {
    /// The settings the app uses.
    public static let shared = PlaybackSettings()
    static let otherAudioKey = "otherAudioMode"
    static let showTestPanelKey = "showTestPanel"
    static let sleepTimerKey = "sleepTimerMinutes"

    @ObservationIgnored private let defaults: UserDefaults

    /// The other-audio modes that Settings offers on this platform.
    public let otherAudioChoices: OtherAudioChoices

    /// How a Scene plays while another app plays audio. The platform's default mode until the listener picks another.
    public var otherAudio: OtherAudioMode {
        didSet { defaults.set(otherAudio.rawValue, forKey: Self.otherAudioKey) }
    }

    /// Whether the player shows a button that opens the test panel. Off until the listener turns it on.
    public var showTestPanel: Bool {
        didSet { defaults.set(showTestPanel, forKey: Self.showTestPanelKey) }
    }

    /// The listener's last timer choice with Sleep, in minutes, with 0 for Off. Nil until the listener picks one.
    public var sleepTimerMinutes: Int? {
        didSet { defaults.set(sleepTimerMinutes, forKey: Self.sleepTimerKey) }
    }

    /// A stored mode that `otherAudioChoices` does not offer gives way to the default mode.
    public init(defaults: UserDefaults = .standard, otherAudioChoices: OtherAudioChoices = .current) {
        self.defaults = defaults
        self.otherAudioChoices = otherAudioChoices
        let stored = defaults.string(forKey: Self.otherAudioKey).flatMap(OtherAudioMode.init(rawValue:))
        otherAudio = stored.flatMap { otherAudioChoices.modes.contains($0) ? $0 : nil } ?? otherAudioChoices.defaultMode
        showTestPanel = defaults.bool(forKey: Self.showTestPanelKey)
        sleepTimerMinutes = defaults.object(forKey: Self.sleepTimerKey) as? Int
    }
}
