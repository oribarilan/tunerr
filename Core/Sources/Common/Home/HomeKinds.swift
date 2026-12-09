import Foundation
import Observation

/// The kind that each Purpose shows on Home, stored on the device in `UserDefaults` under `homeKind.<purpose>`. Nil
/// is All. A missing key, or a value that no `SceneKind` has, reads as All. In a debug build the launch argument
/// `-emptyStore` removes the keys, and `-homeKind.focus music` sets one, for the UI tests.
@MainActor @Observable
public final class HomeKinds {
    @ObservationIgnored private let defaults: UserDefaults
    private var kinds: [Purpose: SceneKind] = [:]

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        #if DEBUG
            if defaults == .standard { Self.emptyForTests }
        #endif
        for purpose in Purpose.allCases {
            kinds[purpose] = defaults.string(forKey: Self.key(purpose)).flatMap(SceneKind.init(rawValue:))
        }
    }

    /// The kind saved for `purpose`, or nil for All. Home shows it through `ListenStream.shownKind(_:for:in:)`.
    public func kind(for purpose: Purpose) -> SceneKind? {
        kinds[purpose]
    }

    /// Saves `kind` for `purpose`. Nil (All) removes the key.
    public func set(_ kind: SceneKind?, for purpose: Purpose) {
        kinds[purpose] = kind
        if let kind {
            defaults.set(kind.rawValue, forKey: Self.key(purpose))
        } else {
            defaults.removeObject(forKey: Self.key(purpose))
        }
    }

    /// What VoiceOver says after a kind change: "Music, 5 scenes. Jam."
    public nonisolated static func announcement(kind: SceneKind?, count: Int, scene: String) -> String {
        "\(kind?.title ?? SceneKind.allTitle), \(count) \(count == 1 ? "scene" : "scenes"). \(scene)."
    }

    #if DEBUG
        /// With `-emptyStore`, removes the stored kinds once per launch, however many stores the app makes.
        private static let emptyForTests: Void = {
            guard ProcessInfo.processInfo.arguments.contains("-emptyStore") else { return }
            for purpose in Purpose.allCases { UserDefaults.standard.removeObject(forKey: key(purpose)) }
        }()
    #endif

    private static func key(_ purpose: Purpose) -> String {
        "homeKind.\(purpose.storedName)"
    }
}
