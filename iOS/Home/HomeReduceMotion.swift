import SwiftUI

/// Reduce Motion as Home reads it: the system setting, or in a debug build the launch argument `-reduceMotion YES`,
/// for the UI tests.
@propertyWrapper
struct HomeReduceMotion: DynamicProperty {
    @Environment(\.accessibilityReduceMotion) private var system

    var wrappedValue: Bool { system || Self.forced }

    private static let forced: Bool = {
        #if DEBUG
            UserDefaults.standard.bool(forKey: "reduceMotion")
        #else
            false
        #endif
    }()
}
