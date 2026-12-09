import Observation

/// The gentle reminder of the Mac updater: a scheduled check that finds an update opens no window, and the menus show
/// the new version instead, until the update session ends. The Mac app's Sparkle user driver delegate forwards each
/// callback here under the same name, with Sparkle's values, so the tests of this type check the whole mapping.
@MainActor @Observable
public final class UpdateNotice {
    /// `supportsGentleScheduledUpdateReminders`: Tunerr shows scheduled updates itself.
    public static let supportsGentleReminders = true
    /// `standardUserDriverShouldHandleShowingScheduledUpdate`: never, also in immediate focus. Tunerr often starts at
    /// login, and a window then is the interruption the owner wants gone.
    public static let sparkleShowsScheduledUpdates = false

    /// The version that a scheduled check found, while its session lasts. Nil otherwise.
    public private(set) var version: String?

    public init() {}

    /// The update item of the menu bar icon's right-click menu.
    public var menuTitle: String {
        version.map { "Update to Tunerr \($0)…" } ?? "Check for Updates…"
    }

    /// `standardUserDriverWillHandleShowingUpdate`: `sparkleShowsIt` is Sparkle's `handleShowingUpdate`. It is true
    /// for a check the user started, which opens Sparkle's window, and false for a scheduled check.
    public func willShowUpdate(version: String, sparkleShowsIt: Bool) {
        if !sparkleShowsIt { self.version = version }
    }

    /// `standardUserDriverDidReceiveUserAttentionForUpdate`: the user opened the update, so Sparkle's window shows it.
    public func didReceiveUserAttention() {
        version = nil
    }

    /// `standardUserDriverWillFinishUpdateSession`: the user installed the update, skipped the version or closed the
    /// window.
    public func willFinishUpdateSession() {
        version = nil
    }
}
