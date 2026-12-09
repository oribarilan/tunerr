/// What the conductor outputs: what the renderer does, and the lines the player shows.
/// Times are seconds on the clock the conductor is given.
public enum Command: Equatable, Sendable {
    case play(EventPlay)
    /// Ramp the Element's level (linear gain) toward this target. The level holds the Volume, the level movement
    /// and any swell, and the conductor sends a new one on each tick it changes.
    case setLevel(element: String, level: Double)
    /// Ramp the low-pass cutoff (hertz) of an Element toward this target: an Element with a bright swell, or a
    /// composed Element, whose layer tone this sets.
    case setTone(element: String, cutoff: Double)
    case crossfade(BedCrossfade)
    /// Load a bed variant ahead of its crossfade. It comes at least 30 s before the crossfade, which names the same
    /// variant and start point.
    case prepare(element: String, variant: Int, startPoint: Double)
    /// A line in plain words about a Section change or a Reaction, for the time it happens. The renderer ignores it.
    case report(line: String, time: Double)
    /// Glide the low-pass cutoff (hertz) of the music bus toward this target from `time`, the line of the bar it
    /// belongs to. A time that has passed starts the glide at once.
    case setBusTone(cutoff: Double, time: Double)
    /// Set the music delay's time.
    case setDelay(seconds: Double)
    /// Wobble the Element's level by `1 + depth × sin(2π × rate × t)`, with the rate in hertz.
    case setWobble(element: String, rate: Double, depth: Double)
    /// Fade out every held note of the Element that starts before `time`, each over its own fade-out.
    case releaseHeld(element: String, time: Double)
    /// Multiply the level of the Element's notes of this voice by `gain`. The gain of a whole Element is in
    /// `setLevel`.
    case setNoteGain(element: String, voice: String, gain: Double)
    /// The held notes of the Element, sounding or scheduled and not yet sounding, take this Distance, from 0 to 1.
    /// A held note takes the Element's Distance exactly: its `distanceOffset` applies only at its start.
    case setHeldDistance(element: String, distance: Double)
}

/// Play one clip of an Element's variant.
public struct EventPlay: Equatable, Sendable {
    public var element: String
    public var variant: Int
    public var clip: Int
    public var time: Double
    /// From -1 (left) to 1 (right).
    public var pan: Double
    /// From 0 (near) to 1 (far). Farther is quieter, duller and has more reverb.
    public var distance: Double
    /// Playback rate. 1 is the recorded pitch.
    public var rate: Double
    /// Linear gain of this event on top of the Element's level.
    public var level: Double
    /// When the event fades out. Nil lets it play to its end.
    public var release: Double? = nil
    /// Set for a held note: it plays a looped clip, and `release` is when its fade-out starts.
    public var hold: Hold? = nil
}

/// Fade a bed over to a variant that starts at a point in its recording.
public struct BedCrossfade: Equatable, Sendable {
    public var element: String
    public var variant: Int
    public var time: Double
    public var duration: Double
    /// Where in the recording to start, as a fraction of its length from 0 up to 1.
    public var startPoint: Double
}
