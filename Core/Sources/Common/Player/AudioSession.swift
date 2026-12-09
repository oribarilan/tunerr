import AVFoundation
import os

/// The app's audio session when no Scene plays. The renderer activates it when a Scene plays.
enum AudioSession {
    /// Ends the session after the last Scene stopped, so that audio which a Scene stopped in another app, as in
    /// Pause other audio, can resume. Only iOS has an audio session.
    static func deactivate() {
        #if os(iOS)
            do {
                try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            } catch {
                Logger(subsystem: "app.tunerr", category: "App").error(
                    "Could not end the audio session: \(error, privacy: .public)")
            }
        #endif
    }
}
