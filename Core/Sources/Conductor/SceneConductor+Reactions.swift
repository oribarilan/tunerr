/// Reactions: a cue of one Element changes the same or another Element for a limited time.
extension SceneConductor {
    static var defaultHushAfter: ClosedRange<Double> { 1.5...4.5 }
    static var defaultTriggerAfter: ClosedRange<Double> { 0.3...1.8 }

    /// Fires each Reaction that watches this cue. A Reaction does not fire on a target at Volume 0.
    mutating func react(to cue: ReactionCue, into commands: inout [Command]) {
        for reaction in scene.reactions {
            guard reaction.cue == cue.kind, reaction.source == cue.source,
                reaction.variant == nil || reaction.variant == cue.variant,
                cue.strength >= reaction.minStrength,
                let target = scene.elements.firstIndex(where: { $0.id == reaction.target }),
                controls[reaction.target]?[.volume] ?? 0 > 0,
                Double.random(in: 0..<1, using: &generator) < reaction.chance * reactionChanceFactor(reaction)
            else { continue }

            switch reaction.effect {
            case .hush:
                let until = delay(after: cue, by: reaction.after ?? Self.defaultHushAfter)
                elementStates[target].hushUntil = max(elementStates[target].hushUntil, until)
                // The target starts again when the hush ends.
                elementStates[target].nextEventTime = elementStates[target].hushUntil
                elementStates[target].pauseLeft = nil
                elementStates[target].run = nil
                elementStates[target].answer = nil
                if let note = reaction.note { commands.append(.report(line: note, time: cue.start)) }
            case .trigger:
                let time = delay(after: cue, by: reaction.after ?? Self.defaultTriggerAfter)
                // A hush on the same target still wins.
                elementStates[target].nextEventTime = time
                elementStates[target].pauseLeft = nil
                elementStates[target].run = nil
                elementStates[target].answer = nil
                elementStates[target].triggered = true
                // The line comes when the triggered event plays.
                elementStates[target].triggerLine = reaction.note
            case .boost(let db, let release):
                elementStates[target].boost = Boost(start: cue.start, end: cue.end, db: db, release: release)
                if let note = reaction.note { commands.append(.report(line: note, time: cue.start)) }
            }
        }
    }
}

extension SceneConductor {
    /// A random time `after` seconds past the end of the cue. As in the prototype, a time below 0 comes before the end,
    /// such as pebbles that roll while a wave falls back. It is never before the cue starts, nor before one lookahead
    /// past the tick that runs the Reaction: the next tick then hands the event out 0.2 s ahead, as the prototype moves
    /// a past time to 0.2 s from now, and the renderer does not drop it as past.
    fileprivate mutating func delay(after cue: ReactionCue, by after: ClosedRange<Double>) -> Double {
        // The tick that runs now has not been counted yet, so `nextTickTime` is its time.
        max(cue.start, nextTickTime + Self.lookaheadSeconds, cue.end + .random(in: after, using: &generator))
    }
}

/// Something a Reaction can watch: a swell that starts or an event that plays.
struct ReactionCue {
    var kind: Reaction.Cue
    var source: String
    /// The variant that plays. Nil for a bed that has not started yet.
    var variant: Int?
    var start: Double
    var end: Double
    /// From 0 to 1. A swell's strength is its size; an event's strength is 1 minus its distance.
    var strength: Double
}

/// A boost Reaction's change to an Element's level: up to `db` over a short rise, held until `end`, then
/// back to 0 over `release` seconds.
struct Boost {
    static let riseSeconds = 0.3

    var start: Double
    var end: Double
    var db: Double
    var release: Double

    func db(at time: Double) -> Double {
        if time < start {
            0
        } else if time <= end {
            db * min(1, (time - start) / Self.riseSeconds)
        } else {
            db * max(0, 1 - (time - end) / release)
        }
    }

    func isOver(at time: Double) -> Bool {
        time >= end + release
    }
}
