/// One sound source of a Scene, such as the wind or the birds.
public struct SceneElement: Sendable {
    public var id: String
    public var name: String
    public var sound: Sound
    public var timing: Timing
    public var placement = Placement()
    public var movement = Movement()
    public var controls: Controls
    /// How the Element responds to each Dial, by Dial id. Sections set only Dials, so a new Element needs no
    /// change to them.
    public var responses: [String: DialResponse] = [:]
    /// A sudden, hard event sound, such as a woodpecker. With Sleep, a sharp Element stops by the time the Scene
    /// has settled.
    public var sharp = false
    /// How many dB quieter the Element gets when Sleep has settled. Nil uses the Sleep default of 8 dB. A steady
    /// bed such as a stream fades less.
    public var settleFadeDb: Double?
    /// For a composed Element: how many notes can sound at once. Nil uses the renderer's 6.
    public var voices: Int?
    public var tremolo: Tremolo?
    /// For an Element that plays notes or events: a dip of its level under each note of another Element.
    public var dip: LevelDip?
    /// For an Element that plays notes or events: from 0 to 1, how much of it goes to the music delay, at Distance 0.
    public var delaySend = 0.0
    /// The delay send at Distance 1, in a straight line from `delaySend`. Nil keeps `delaySend` at every Distance.
    public var delaySendFar: Double?
    /// For a composed Element: how its Distance sounds. Nil gives the event Distance, which is also quieter.
    public var musicDistance: MusicDistance?
    /// Whether the player's Tune shows the Element and Remix moves it. An Element that is not in Tune keeps its
    /// Volume from the Scene file and has no Amount or Distance.
    public var inTune = true
}

/// How an Element responds to one Dial. Effects of several Dials add up (dB, distance) or multiply (factors).
public struct DialResponse: Sendable {
    /// Decibels added to the level.
    public var levelDb: DialPair?
    /// A factor on the event rate.
    public var rate: DialPair?
    /// A factor on the pause after each clip of a run, before the next event of the run.
    public var runGap: DialPair?
    /// Added to the distance of each new run.
    public var distance: DialPair?
    /// A factor on the swell setting.
    public var swell: DialPair?
}

/// A value at Dial 0 and a value at Dial 1, with a straight line between them.
public struct DialPair: Sendable {
    public var atZero: Double
    public var atOne: Double

    func value(at dial: Double) -> Double {
        atZero + (atOne - atZero) * dial
    }
}

/// The recordings of an Element, or the noise the renderer synthesizes for it. The user turns each variant on or off.
public struct Sound: Sendable {
    /// Empty for a noise Sound.
    public var variants: [Variant]
    /// With Relax, each event plays up to this fraction faster or slower than recorded: half the prototype's `pitch`.
    /// The other Purposes narrow it as they narrow the default (see `PurposeSettings.pitchSpread`).
    public var pitchSpread = 0.03

    /// When set, the renderer synthesizes noise of this color and the Sound has no variants. A noise Element is
    /// continuous.
    public var noise: NoiseColor?

    /// The largest pitch spread a Scene file may give: ±6%.
    static let largestPitchSpread = 0.06
}

/// The color of synthesized noise: how its power spreads over frequency.
public enum NoiseColor: String, CaseIterable, Sendable {
    /// The same power at every frequency.
    case white
    /// 3 dB less power per octave up.
    case pink
    /// 6 dB less power per octave up.
    case brown
}

/// One recording. An event recording is cut into clips; a bed has one clip.
public struct Variant: Sendable {
    /// The Freesound sound id of the recording.
    public var source: String
    /// At least one.
    public var clips: [Clip]
    /// The recording's level at unity gain, in dB full scale: for a bed, its RMS level over the whole recording; for
    /// events, the loudest 125 ms RMS level of any of its clips. Focus uses it to keep event peaks near the beds.
    public var levelDb = 0.0
    /// For a composed Element: the MIDI note of the recording.
    public var midi: Int?
    /// For a composed Element: the name of the voice that the recording belongs to, such as "keys".
    public var voice: String?
    /// For a composed Element: the velocity the note was rendered at. The render tool divides the recording by it, so
    /// unity gain is the note at velocity 1 and only the tone of the recording depends on it.
    public var velocity: Double?
    /// For a composed Element: the recording is a seamless loop, which a held note plays.
    public var loop = false
}

/// One audio file of a variant.
public struct Clip: Sendable {
    public var file: String
    /// Seconds at the recorded pitch.
    public var duration: Double
}

/// When an Element plays.
public enum Timing: Sendable {
    /// An endless loop (a bed).
    case continuous
    /// Single events at random times, at the rate the Amount control sets.
    case random(RandomTiming)
    /// Notes that the Scene's composer writes on the music clock. No payload: the `MusicSetup` holds the clock.
    case composed
}

public struct RandomTiming: Sendable {
    /// The chance that the next event repeats from the same source, as a run.
    public var runChance = 0.55
    /// Seconds after the clip ends before the next event of a run. When nil, 0.4 s up to 0.4 s plus the mean
    /// gap between events, but at most 3.4 s.
    public var runGap: ClosedRange<Double>?
    /// The chance that a second source answers from the other side after a run.
    public var answerChance = 0.0
    /// The plain-words line for an answer, with `{side}` for the side it comes from.
    public var answerNote: String?
    /// Seconds after a run's last clip ends before its answer.
    public var answerGap: ClosedRange<Double> = 0.6...2
    /// The shortest time between the starts of two events.
    public var minGap = 0.3
    /// From 0 (random) to 1 (a steady beat): how much of the pause between runs is the mean pause rather than a
    /// random one.
    public var regularity = 0.0
}

/// Where the events of an Element sit.
public struct Placement: Sendable {
    /// How far from the centre a run can sit, from 0 to 1.
    public var width = 0.8
    /// How far a run's distance can spread around the Distance control.
    public var spread = 0.45
    /// For a bed: the share of its sound that also goes to the Space. Events set their own share from their distance.
    public var spaceSend = 0.0
}

/// How an Element varies on its own, on top of the level drift that every Element has.
public struct Movement: Sendable {
    /// Slow rise and fall of level and tone, such as wind gusts.
    public var swell: Swell?
    /// Quiet and busy spells of the event rate.
    public var spells = true
}

public struct Swell: Sendable {
    public var rise: ClosedRange<Double> = 0.8...2.5
    public var hold: ClosedRange<Double> = 0.2...1
    public var fall: ClosedRange<Double> = 1.5...4
    /// How much quieter the lull is than the peak, at full setting.
    public var depthDb = 12.0
    /// Whether the peak sounds brighter than the lull.
    public var bright = true
    /// Mean seconds between swells at the lowest setting.
    public var gapAtLowest = 22.0
    /// Mean seconds between swells at the highest setting.
    public var gapAtHighest = 6.0
}

/// The control slots in the order the user sees them. Moving left always means less or nearer.
public enum ControlSlot: CaseIterable, Sendable {
    case volume, amount, distance
    /// The Element's own control for its swell, such as Gusts.
    case swell
}

/// One control slider of an Element, in the Element's own words.
public struct Control: Sendable {
    public var label: String
    /// The starting value, from 0 to 1.
    public var initial: Double
    /// Words for the setting from low to high.
    public var words: [String] = []
}

/// The controls an Element has. A slot that does not apply is nil.
public struct Controls: Sendable {
    public var volume: Control
    public var amount: Control?
    public var distance: Control?
    public var swell: Control?

    public subscript(slot: ControlSlot) -> Control? {
        switch slot {
        case .volume: volume
        case .amount: amount
        case .distance: distance
        case .swell: swell
        }
    }

    /// The slots this Element has, in the fixed order.
    public var slots: [ControlSlot] { ControlSlot.allCases.filter { self[$0] != nil } }
}
