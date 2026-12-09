/// The sleep timer's fade at its end. It works like the Sleep settle: the Scene gets quieter, plays fewer events and
/// its swells get weaker, until it is near silent and plays no events at 1.
extension SceneConductor {
    /// How much quieter every Element is at the end of the fade. Near silence, so the pause that follows is no step.
    public static var timerFadeDb: Double { 40 }

    /// The fade follows a rise of `timerFade` at once, because the timer sends a smooth value. When the timer goes off
    /// during the fade, the fade eases back down as the settle does when Sleep ends.
    mutating func advanceTimerFade() {
        let target = min(max(timerFade, 0), 1)
        appliedTimerFade =
            target >= appliedTimerFade
            ? target : max(target, appliedTimerFade - Self.tickSeconds / Purpose.Settle.undoSeconds)
    }

    func applyTimerFade(to effect: inout DialEffect) {
        effect.levelDb -= Self.timerFadeDb * appliedTimerFade
        effect.rate *= 1 - appliedTimerFade
        effect.swell *= 1 - appliedTimerFade
    }
}
