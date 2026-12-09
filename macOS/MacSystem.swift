import AppKit
import Common

/// The Mac's own events: the Scene pauses when the Mac goes to sleep, with its timer, and stays paused when it wakes.
/// The tuning is saved when the app quits for any reason, such as a log out.
@MainActor
final class MacSystem {
    private var observers: [(center: NotificationCenter, token: any NSObjectProtocol)] = []

    init(playback: ScenePlayback) {
        observe(NSWorkspace.willSleepNotification, in: NSWorkspace.shared.notificationCenter) { playback.pause() }
        observe(NSApplication.willTerminateNotification, in: .default) { playback.saveNow() }
    }

    private func observe(
        _ name: Notification.Name, in center: NotificationCenter, perform: @escaping @MainActor () -> Void
    ) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { perform() }
        }
        observers.append((center, token))
    }
}
