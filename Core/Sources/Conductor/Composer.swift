/// One note that a composer writes for a composed Element.
public struct Note: Equatable, Sendable {
    /// The id of the Element that plays the note.
    public var layer: String
    /// Matches `Variant.voice`, such as "kick" or "keys".
    public var voice: String
    /// Nil for an unpitched voice.
    public var midi: Int?
    /// Linear gain on top of the Element's level, mostly from 0 to 1. An accent can be above 1; the bus compressor and
    /// limiter handle the sum.
    public var velocity: Double
    /// Seconds on the conductor's clock.
    public var time: Double
    /// When the note fades out. Nil lets it ring out.
    public var release: Double?
    public var pan: Double = 0
    /// Plays a looped clip that fades in and out, instead of a short note. `release` is then when the fade-out starts;
    /// nil holds the note until a `HeldRelease`.
    public var hold: Hold? = nil
    /// Added to the Element's Distance for this note, which is then clamped to 0...1. It applies only at the start of
    /// the note: a held note takes the Element's Distance exactly when that Distance changes.
    public var distanceOffset = 0.0
}

/// How a held note fades.
public struct Hold: Equatable, Sendable {
    /// Seconds. The level rises as `1 − e^(−3t/fadeIn)`, the prototype's `setTargetAtTime(1, t, fadeIn / 3)`.
    public var fadeIn: Double
    /// Seconds. From the release the level falls as `e^(−3t/fadeOut)`, and the note is silent at the release plus
    /// `1.8 × fadeOut`.
    public var fadeOut: Double
}

/// A gain on the notes of a layer, or on one voice of it. 1 leaves the notes as they are.
public struct LayerGain: Equatable, Sendable {
    public var layer: String
    /// Nil sets the gain of every note of the layer.
    public var voice: String?
    /// Linear.
    public var gain: Double
}

/// Releases every held note of a layer that starts before `time`; each fades out over its own `Hold.fadeOut`.
public struct HeldRelease: Equatable, Sendable {
    public var layer: String
    public var time: Double
}

/// What a composer knows when it writes the notes of one window.
public struct ComposerContext: Sendable {
    public var clock: MusicClock
    /// The composer writes the notes that start in this window.
    public var window: Range<Double>
    public var section: Section
    /// The bar on whose line the current Section ends. `Int.max` when the Section has no length in bars.
    public var sectionEndBar: Int
    public var nextSection: Section
    public var purpose: Purpose
    /// From 0 to 1: how far the Scene has settled with Sleep.
    public var settle: Double
    /// The Amount control of each composed Element, by Element id, from 0 to 1. An Element without an Amount has 0.
    public var amounts: [String: Double]
    /// The Purpose's factor on the length of a Section without bars (`MusicSetup.sectionScale`), 1 when it has none.
    public var sectionScale = 1.0
}

public struct ComposerOutput: Sendable {
    public var notes: [Note]
    /// The low-pass cutoff of the music bus in Hz. Nil keeps the last one.
    public var busTone: Double?
    /// The low-pass cutoff in Hz of each layer, by Element id. A layer that is not here keeps its last tone.
    public var tones: [String: Double] = [:]
    /// Linear gains, where 1 leaves a layer or voice unchanged. The latest gain for a layer and voice wins; a layer
    /// or voice keeps its gain until a new one comes.
    public var gains: [LayerGain] = []
    public var releases: [HeldRelease] = []
}

/// Writes the notes of a music Scene, window by window.
public protocol Composer: Sendable {
    mutating func compose(_ context: ComposerContext, using generator: inout some RandomNumberGenerator)
        -> ComposerOutput
    /// Picks the next Section, or nil for the conductor's random pick from `candidates`. The pick may be any Section
    /// that the Purpose allows, also one that `candidates` does not list; the conductor ignores a pick that the Purpose
    /// does not allow. A picked Section must have a way out: a Section in its `next` list that the Purpose allows, or a
    /// later pick of the composer.
    func nextSection(after section: String, candidates: [String], purpose: Purpose, settle: Double) -> String?
    mutating func remix(using generator: inout some RandomNumberGenerator)
}

/// The composers that a Scene file can name in `music.composer`.
public enum Composers {
    /// The composer with this name, or nil for a name that no composer has.
    public static func make(id: String) -> (any Composer)? {
        switch id {
        case "lofi": LofiComposer()
        case "lounge": LoungeComposer()
        case "jam": JamComposer()
        case "techno": TechnoComposer()
        case "kalimba": KalimbaComposer()
        case "drift": DriftComposer()
        default: nil
        }
    }
}
