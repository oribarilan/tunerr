/// The Purpose: it limits how the Scene moves, and with Sleep the Scene settles over time.
/// The values are in `Purpose.swift`.
extension SceneConductor {
    mutating func applyPurpose() {
        levelMovementDb = purpose.settings.levelMovementDb
        pickNextMusicSection()
        endSectionIfNotAllowed()
    }

    /// A Section that the Purpose does not allow ends on the next tick.
    mutating func endSectionIfNotAllowed() {
        if let allowed = scene.allowedSections[purpose], !allowed.contains(section.id) {
            startNextSection()
        }
    }

    /// With Sleep the settle grows to 1. With another Purpose it falls back to 0.
    mutating func advanceSettle() {
        if purpose.settings.settles {
            let seconds = fastForward ? Purpose.Settle.fastSeconds : Purpose.Settle.seconds
            settle = min(1, settle + Self.tickSeconds / seconds)
        } else {
            settle = max(0, settle - Self.tickSeconds / Purpose.Settle.undoSeconds)
        }
    }

    /// The Dials' effect on the Element, with the settle and the timer fade on top.
    func elementEffect(on element: SceneElement) -> DialEffect {
        var effect = dialEffect(on: element)
        let keptRate = element.sharp ? 0 : Purpose.Settle.eventRate
        effect.levelDb -= (element.settleFadeDb ?? Purpose.Settle.fadeDb) * settle
        effect.rate *= 1 - (1 - keptRate) * settle
        effect.distance += Purpose.Settle.fartherBy * settle
        effect.swell *= 1 - (1 - Purpose.Settle.swell) * settle
        applyTimerFade(to: &effect)
        return effect
    }

    /// The Purpose's factor on a Reaction's chance.
    func reactionChanceFactor(_ reaction: Reaction) -> Double {
        let plays = if case .trigger = reaction.effect { true } else { false }
        return reactionChanceFactor(plays: plays)
    }

    /// The Purpose's factor on the chance of a Reaction or an answer. `plays` is true when it makes an Element play.
    func reactionChanceFactor(plays: Bool) -> Double {
        (plays ? purpose.settings.playReactionChance : 1) * (1 - (1 - Purpose.Settle.reactionChance) * settle)
    }
}
