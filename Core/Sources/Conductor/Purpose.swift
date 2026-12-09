/// Why the listener plays the Scene. It limits and shapes how the Scene moves.
public enum Purpose: Sendable, CaseIterable {
    case relax, focus, sleep
}

/// How a Purpose shapes the Scene. This file is the one place for the Purpose values. They come from the
/// parameter table in `research/reports/Listening targets and tuning defaults.md`. Most are cautious defaults
/// with no direct study behind them: tune them by ear and record each change in the design notes.
struct PurposeSettings {
    /// The share of a Section's full move away from the middle of each Dial.
    var sectionSize: Double
    /// How far each Element level moves on its own, in dB up or down.
    var levelMovementDb: Double
    /// Each event of a Sound with the default spread plays up to this fraction faster or slower than recorded.
    var pitchSpread: Double
    /// The shortest time the start Section plays.
    var startHoldSeconds = 0.0
    /// A factor on the chance of Reactions that make an Element play (trigger). Hush and boost keep their chance.
    var playReactionChance = 1.0
    /// When set, an event's peak level stays at most this many dB above the beds.
    var eventPeakOverBedDb: Double?
    /// Whether the Scene settles over time (see `Settle`).
    var settles = false
    /// The level of the whole Scene in dB, relative to Relax. The renderer applies it.
    var sceneLevelDb = 0.0
    /// How long each event takes to rise from silence to its level. The renderer applies it.
    var eventFadeInSeconds = 0.0
    /// Remix gives each Element a random Volume, and each composed Element a random Amount, in this range.
    var remixRange: ClosedRange<Double>
}

extension Purpose {
    var settings: PurposeSettings {
        switch self {
        case .relax:
            // Provisional: the Relax size of 0.5 waits for the owner's answer to the listening round
            // prototypes/assessment/rounds/2026-11-29-tuning.json.
            PurposeSettings(
                sectionSize: 0.5, levelMovementDb: 2.5, pitchSpread: 0.03, startHoldSeconds: 180,
                remixRange: Remix.relax)
        case .focus:
            PurposeSettings(
                sectionSize: 0.4, levelMovementDb: 1.5, pitchSpread: 0.01, playReactionChance: 0.5,
                eventPeakOverBedDb: 6, remixRange: Remix.focus)
        case .sleep:
            PurposeSettings(
                sectionSize: 0.5, levelMovementDb: 1.5, pitchSpread: 0.02, settles: true, sceneLevelDb: -5,
                eventFadeInSeconds: 0.2, remixRange: Remix.sleep)
        }
    }

    /// How far each event of the Sound plays faster or slower than recorded: the Sound's own spread, narrowed as this
    /// Purpose narrows the default.
    func pitchSpread(of sound: Sound) -> Double {
        sound.pitchSpread * settings.pitchSpread / Purpose.relax.settings.pitchSpread
    }

    /// The level of the whole Scene, in dB relative to Relax.
    public var sceneLevelDb: Double { settings.sceneLevelDb }

    /// How long each event takes to rise from silence to its level. 0 means the event starts at its level.
    public var eventFadeInSeconds: Double { settings.eventFadeInSeconds }

    /// The Volume and Amount range of a Remix for each Purpose. Provisional: these limits are not in the research
    /// report; tune them by ear.
    enum Remix {
        static let relax = 0.25...0.85
        static let focus = 0.30...0.65
        static let sleep = 0.15...0.50
    }

    /// How Sleep settles. Each value is its full effect when the Scene has settled; the effect grows in a straight
    /// line from 0 as the Scene settles.
    enum Settle {
        static let seconds = 1200.0
        /// With fast-forward on.
        static let fastSeconds = 120.0
        /// How long the settle takes to go away after the Purpose leaves Sleep, from fully settled.
        static let undoSeconds = 5.0
        /// The share of its rate that an event Element keeps. Sharp Elements keep none.
        /// Provisional: the 5% waits for the owner's answer to the listening round
        /// prototypes/assessment/rounds/2026-11-29-tuning.json.
        static let eventRate = 0.05
        /// How much quieter an Element gets, unless the Element sets its own `settleFadeDb`.
        static let fadeDb = 8.0
        /// Added to the distance of each new run.
        static let fartherBy = 0.3
        /// The share of the swell setting that is left.
        static let swell = 0.2
        /// The share of each Reaction's chance that is left.
        static let reactionChance = 0.3
    }
}
