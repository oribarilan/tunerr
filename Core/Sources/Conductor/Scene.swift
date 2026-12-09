/// A soundscape: its Elements, the Dials they respond to, the Sections that move the Dials,
/// the Reactions between Elements and the shared Space.
public struct Scene: Sendable {
    public var id: String
    public var title: String
    /// The id of the first Section.
    public var start: String
    public var space = Space()
    public var dials: [Dial]
    public var sections: [Section]
    /// Seconds a Section lasts, picked at random in this range.
    public var sectionLength: ClosedRange<Double> = 60...150
    /// The Section ids each Purpose allows. A Purpose with no entry allows every Section.
    public var allowedSections: [Purpose: [String]] = [:]
    public var elements: [SceneElement]
    public var reactions: [Reaction] = []
    /// The clock and bus of a composed Scene. Nil for a Scene without composed Elements.
    public var music: MusicSetup?
}

/// The shared reverb that every Element sends to by an amount its distance sets.
public struct Space: Sendable {
    public var seconds = 2.8
    /// A higher value fades faster.
    public var decay = 3.0
    public var wet = 1.0
}

/// A named value from 0 to 1 that describes the Scene's current state, such as Wind.
public struct Dial: Sendable {
    public var id: String
    public var label: String
    /// The slider when the user sets this Dial. Sections then move the Dial around the user's value.
    public var user: Control?
}

/// A stretch of the Scene that sets a target for each Dial and lists which Sections can follow it.
public struct Section: Sendable {
    public var id: String
    public var label: String
    /// The plain-words line reported when the Section starts.
    public var note: String?
    /// Dial id to target value from 0 to 1.
    public var dialTargets: [String: Double]
    /// Ids of the Sections that can follow this one.
    public var next: [String]
    /// For a composed Scene: how many bars the Section lasts.
    public var bars: Int?
    /// For a composed Scene: from 0 to 1, how busy the music is.
    public var energy: Double?
}

/// One Element's event changes the same or another Element for a limited time.
public struct Reaction: Sendable {
    public enum Cue: Sendable {
        /// A swell of a continuous Element starts.
        case swell
        /// An event of a random Element plays.
        case event
    }

    public enum Effect: Sendable {
        /// The target plays no new events until `after` seconds past the end of the cue, then starts again.
        case hush
        /// The target plays once, `after` seconds past the end of the cue.
        case trigger
        /// The target gets `db` louder until the end of the cue, then returns over `release` seconds.
        case boost(db: Double, release: Double)
    }

    public var cue: Cue
    /// The id of the Element whose cue this Reaction watches.
    public var source: String
    /// When set, only this variant of the source fires the Reaction.
    public var variant: Int?
    /// From 0 to 1. A swell's strength is its size; an event's strength is 1 minus its distance.
    public var minStrength = 0.0
    public var effect: Effect
    /// The id of the Element the Reaction changes.
    public var target: String
    public var chance = 1.0
    /// Seconds past the end of the cue. Below 0 is before the end, but never before the cue starts.
    public var after: ClosedRange<Double>?
    /// The plain-words line reported when the Reaction happens.
    public var note: String?
}
