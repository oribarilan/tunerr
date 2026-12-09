/// The words of the Mac menu bar icon.
public enum MenuBarText {
    /// The time left beside the icon, in whole minutes, such as "24 min". Nil while no timer runs.
    public static func timer(minutes: Int?) -> String? {
        minutes.map { "\($0) min" }
    }

    /// What VoiceOver reads for the icon, such as "Tunerr, Campfire, playing, timer 24 minutes", or "Tunerr, paused"
    /// with no Scene.
    public static func label(scene: String?, playing: Bool, timerMinutes: Int?) -> String {
        let timer = timerMinutes.map { $0 == 1 ? "timer 1 minute" : "timer \($0) minutes" }
        return ["Tunerr", scene, playing ? "playing" : "paused", timer].compactMap { $0 }.joined(separator: ", ")
    }
}
