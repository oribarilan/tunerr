import Foundation

/// Runs a Scene. It steps in fixed ticks on the clock time it is given and outputs Commands for the renderer.
/// The app passes the system generator; tests pass a `SeededGenerator`.
///
/// This file holds the clock and the Element behavior. `SceneConductor+Sections.swift` holds Sections and Dials,
/// `SceneConductor+Reactions.swift` holds Reactions, `SceneConductor+Purpose.swift` holds the Purpose and
/// `SceneConductor+Player.swift` holds what the player asks for: Remix, its Undo and the gusts for the activity dots.
/// `SceneConductor+Music.swift` holds the music clock and the composer of a music Scene.
public struct SceneConductor<Generator: RandomNumberGenerator> {
    static var ticksPerSecond: Double { 10 }
    public static var tickSeconds: Double { 1 / ticksPerSecond }
    /// Each tick schedules the events that start before the tick time plus this.
    public static var lookaheadSeconds: Double { 0.3 }
    /// The fade when a bed starts or leaves a variant the user turned off.
    static var bedFadeSeconds: Double { 1.5 }
    /// The fade when a bed rotates to another enabled variant.
    static var rotationFadeSeconds: Double { 20 }
    /// How long a bed plays one variant before it rotates.
    static var rotationSeconds: ClosedRange<Double> { 120...240 }
    /// The renderer gets at least this long to load the next variant of a bed before the bed rotates to it.
    static var prepareSeconds: Double { 30 }
    static var eventLevelSpreadDb: Double { 1.5 }
    /// The least pan of an answer, left or right.
    static var answerOffCentre: Double { 0.25 }
    /// The time constant of the ease into a spell: about half a minute, as the prototype's 0.003 per 100 ms tick.
    static var spellEaseSeconds: Double { 33 }

    public let scene: Scene
    /// The user's settings, by Element id.
    public var controls: [String: ControlState]
    /// Why the listener plays. A change applies from the next tick, with no restart. A Section that the new Purpose
    /// does not allow ends on the next tick.
    public var purpose: Purpose {
        didSet { applyPurpose() }
    }
    /// From 0 to 1: how far the Scene has settled with Sleep. It goes back to 0 when the Purpose leaves Sleep.
    public internal(set) var settle = 0.0
    /// From 0 to 1: the sleep timer's fade (see `SceneConductor+TimerFade.swift`). The player sets it every tick.
    public var timerFade = 0.0
    /// The timer fade that applies on this tick.
    var appliedTimerFade = 0.0
    /// For testing: Sections last 10 to 20 seconds and Dials change faster. Turning it on ends the current
    /// Section within 10 seconds, and the next Section differs from it when the Purpose allows another.
    public var fastForward = false {
        didSet {
            if fastForward, !oldValue { fastForwardStarted() }
        }
    }
    /// The user's value of each Dial that the user sets, by Dial id, from 0 to 1.
    public var userDials: [String: Double]
    /// The current value of each Dial, by Dial id, from 0 to 1.
    public internal(set) var dialValues: [String: Double] = [:]
    /// The Section that plays now.
    public internal(set) var section: Section

    /// How far each Element level moves on its own, in dB up or down. The Purpose sets it; tests set 0 to hold
    /// the levels still.
    var levelMovementDb: Double
    var generator: Generator
    let startTime: Double
    var ticksDone = 0
    var sectionEnd = 0.0
    /// The Section that starts when the current one ends, instead of a random one. Remix and its Undo set it.
    var requestedSection: String?
    var elementStates: [ElementState]
    /// The clock and composer of a music Scene (see `SceneConductor+Music.swift`). Nil for a Scene without music.
    var musicState: MusicState?

    struct ElementState {
        var sentLevel: Double?
        var sentCutoff: Double?
        var levelMove = LevelMove()
        var bedVariant: Int?
        var rotationTime = 0.0
        /// The variant the bed rotates to next, once it is prepared.
        var nextBed: BedStart?
        /// The next variant is prepared once the last fade is over, so the renderer holds at most two loops.
        var prepareTime = 0.0
        /// The gust that plays and the next one, which is decided one lookahead before it starts.
        var gusts: [Gust] = []
        var nextGustTime = -Double.infinity
        /// The time of the next event when it is fixed: in a run or after a trigger. Nil when a pause comes first.
        var nextEventTime: Double?
        /// What is left of the pause before the next event, in mean gaps between events, from the last tick.
        /// Counting the pause in mean gaps lets a change of rate stretch or shrink the rest of it.
        var pauseLeft: Double?
        /// A hush Reaction lets no event start before this time.
        var hushUntil = -Double.infinity
        /// When the last event started. The next one starts at least the minimum gap later.
        var lastStart = -Double.infinity
        /// The source of the current run. Nil when the next event starts a new run.
        var run: Voice?
        /// The source that answers the last run from the other side. Nil when no answer is due.
        var answer: Voice?
        /// The spell's factor on the event rate.
        var activity = 1.0
        var activityTarget = 1.0
        var nextSpellTime = -Double.infinity
        var boost: Boost?
        /// The next event is a trigger Reaction's one play: no run or answer follows it.
        var triggered = false
        /// The line of a trigger Reaction, reported when the triggered event plays.
        var triggerLine: String?
    }

    /// A variant of a bed and where in its recording it starts.
    struct BedStart {
        var variant: Int
        var startPoint: Double
    }

    /// Where the events of one run come from.
    struct Voice {
        var variant: Int
        var pan: Double
        var distance: Double
    }

    public init(scene: Scene, startTime: Double, generator: Generator, purpose: Purpose = .relax) {
        self.init(
            scene: scene, startTime: startTime, generator: generator, purpose: purpose,
            composer: scene.music.flatMap { Composers.make(id: $0.composer) })
    }

    /// Tests pass their own composer here.
    init(scene: Scene, startTime: Double, generator: Generator, purpose: Purpose = .relax, composer: (any Composer)?) {
        guard let start = scene.sections.first(where: { $0.id == scene.start }) else {
            preconditionFailure("Scene \(scene.id) has no start Section \(scene.start)")
        }
        self.scene = scene
        self.startTime = startTime
        self.generator = generator
        self.purpose = purpose
        levelMovementDb = purpose.settings.levelMovementDb
        section = start
        controls = Dictionary(uniqueKeysWithValues: scene.elements.map { ($0.id, ControlState($0)) })
        userDials = Dictionary(
            uniqueKeysWithValues: scene.dials.compactMap { dial in
                dial.user.map { (dial.id, $0.initial) }
            })
        elementStates = scene.elements.map { _ in ElementState() }
        for dial in scene.dials {
            dialValues[dial.id] = dialTarget(dial)
        }
        // A music Scene has no start hold.
        sectionEnd = startTime + max(sectionSeconds(), scene.music == nil ? purpose.settings.startHoldSeconds : 0)
        startMusic(composer: composer)
        // After `startMusic`, which sets the end of a Section in bars: a start Section that the Purpose does not
        // allow still ends on the first tick.
        endSectionIfNotAllowed()
    }

    /// Runs every tick due up to `time` and returns their Commands in order.
    /// The tick times do not depend on how often this is called.
    public mutating func advance(to time: Double) -> [Command] {
        var commands: [Command] = []
        while nextTickTime <= time {
            tick(at: nextTickTime, now: time, into: &commands)
            ticksDone += 1
        }
        return commands
    }

    /// Divides rather than adds up `tickSeconds`, so tick times do not drift.
    var nextTickTime: Double {
        startTime + Double(ticksDone) / Self.ticksPerSecond
    }

    /// `now` is the time that `advance(to:)` runs up to.
    private mutating func tick(at time: Double, now: Double, into commands: inout [Command]) {
        advanceMusicClock(to: time)
        advanceSection(at: time, into: &commands)
        advanceSettle()
        advanceTimerFade()
        var cues: [ReactionCue] = []
        // The beds go first, so that the events can keep to the beds' level of this tick.
        let isBed = scene.elements.map { if case .continuous = $0.timing { true } else { false } }
        for index in scene.elements.indices where isBed[index] {
            advanceElement(index, at: time, bedLoudness: 0, cues: &cues, into: &commands)
        }
        // A gust's Reactions come before the events are scheduled, so that a hush reaches every event that would
        // start in the gust.
        for cue in cues {
            react(to: cue, into: &commands)
        }
        cues = []
        let bedLoudness = self.bedLoudness(isBed)
        for index in scene.elements.indices where !isBed[index] {
            advanceElement(index, at: time, bedLoudness: bedLoudness, cues: &cues, into: &commands)
        }
        for cue in cues {
            react(to: cue, into: &commands)
        }
        composeMusic(at: time, now: now, into: &commands)
    }

    /// The beds' loudness this tick: each bed's level times the level of the variant it plays. Uncorrelated sounds add
    /// up in power. A noise counts as a variant at 0 dBFS: a Scene that mixes noise with events needs a nominal noise
    /// level here first.
    private func bedLoudness(_ isBed: [Bool]) -> Double {
        scene.elements.indices.filter { isBed[$0] }.map { index in
            let state = elementStates[index]
            let levelDb = state.bedVariant.map { scene.elements[index].sound.variants[$0].levelDb } ?? 0
            return pow((state.sentLevel ?? 0) * Self.gain(db: levelDb), 2)
        }.reduce(0, +).squareRoot()
    }

    private mutating func advanceElement(
        _ index: Int, at time: Double, bedLoudness: Double, cues: inout [ReactionCue], into commands: inout [Command]
    ) {
        let element = scene.elements[index]
        guard let control = controls[element.id] else { return }
        let effect = elementEffect(on: element)
        var state = elementStates[index]
        setLevel(
            element, control, effect, at: time, bedLoudness: bedLoudness, state: &state, cues: &cues, into: &commands)
        switch element.timing {
        case .continuous:
            // Synthesized noise has no recordings to rotate.
            if element.sound.noise == nil {
                rotateBed(element, control, at: time, state: &state, into: &commands)
            }
        case .random(let timing):
            scheduleEvents(element, timing, control, effect, at: time, state: &state, cues: &cues, into: &commands)
        case .composed:
            // The level is all a composed Element needs here: its notes come from the composer.
            break
        }
        elementStates[index] = state
    }

    /// For an event Element, `bedLoudness` is the beds' loudness this tick.
    private mutating func setLevel(
        _ element: SceneElement, _ control: ControlState, _ effect: DialEffect, at time: Double, bedLoudness: Double,
        state: inout ElementState, cues: inout [ReactionCue], into commands: inout [Command]
    ) {
        let movementDb = state.levelMove.db(at: time, limit: levelMovementDb, using: &generator)
        if let boost = state.boost, boost.isOver(at: time) { state.boost = nil }
        let db = movementDb + effect.levelDb + (state.boost?.db(at: time) ?? 0)
        var level = Self.level(volume: control[.volume] ?? 0, timing: element.timing) * Self.gain(db: db)
        level *= musicState?.layerGains[element.id] ?? 1
        if let swell = element.movement.swell {
            let setting = min(max((control[.swell] ?? 0) * effect.swell, 0), 1)
            let (gain, cutoff) = advanceSwell(
                swell, of: element, setting: setting, at: time, state: &state, cues: &cues)
            level *= gain
            if swell.bright, state.sentCutoff != cutoff {
                commands.append(.setTone(element: element.id, cutoff: cutoff))
                state.sentCutoff = cutoff
            }
        }
        if case .random = element.timing, let peakDb = purpose.settings.eventPeakOverBedDb, bedLoudness > 0 {
            // The loudest event of the level spread, from the loudest enabled variant, peaks at most `peakDb` above
            // the beds. Distance only makes an event quieter.
            let loudestDb = control.enabledVariants.map { element.sound.variants[$0].levelDb }.max() ?? 0
            level = min(level, bedLoudness * Self.gain(db: peakDb - Self.eventLevelSpreadDb - loudestDb))
        }
        if state.sentLevel != level {
            commands.append(.setLevel(element: element.id, level: level))
            state.sentLevel = level
        }
    }

    /// Starts gusts as they fall due and returns the swell's gain and low-pass cutoff at `time`.
    /// A higher setting gives a deeper, duller lull and more frequent gusts, as in the prototype.
    private mutating func advanceSwell(
        _ swell: Swell, of element: SceneElement, setting: Double, at time: Double,
        state: inout ElementState, cues: inout [ReactionCue]
    ) -> (gain: Double, cutoff: Double) {
        let lullGain = Self.gain(db: -swell.depthDb * setting)
        let lullCutoff = 20000 * pow(0.12, setting)
        state.gusts.removeAll { $0.end <= time }
        if setting < 0.02 {
            state.gusts = []
        } else if time + Self.lookaheadSeconds >= state.nextGustTime {
            // The gust starts one lookahead after the tick that decides it. Its Reactions then come before any event
            // that starts in it is handed out.
            let gust = Gust(
                start: time + Self.lookaheadSeconds,
                rise: .random(in: swell.rise, using: &generator),
                hold: .random(in: swell.hold, using: &generator),
                fall: .random(in: swell.fall, using: &generator),
                strength: .random(in: 0.3...0.8, using: &generator))
            state.gusts.append(gust)
            let meanGap = swell.gapAtLowest + (swell.gapAtHighest - swell.gapAtLowest) * setting
            state.nextGustTime = gust.end + randomGap(mean: meanGap)
            // As in the prototype, a gust at a low setting counts as half as strong.
            cues.append(
                ReactionCue(
                    kind: .swell, source: element.id, variant: state.bedVariant, start: gust.start, end: gust.end,
                    strength: setting > 0.3 ? gust.strength : gust.strength / 2))
        }
        let height = state.gusts.map { $0.height(at: time) }.max() ?? 0
        return (lullGain + (1 - lullGain) * height, lullCutoff + (18000 - lullCutoff) * height)
    }

    /// Rotates the bed to its prepared variant when the time comes. When the playing variant is turned off, the
    /// bed fades quickly to the prepared variant, or to another one when that is off too.
    private mutating func rotateBed(
        _ element: SceneElement, _ control: ControlState, at time: Double,
        state: inout ElementState, into commands: inout [Command]
    ) {
        if let playing = state.bedVariant, control.variantsOn[playing] {
            if let next = state.nextBed, !control.variantsOn[next.variant] { state.nextBed = nil }
            if state.nextBed == nil, time >= state.prepareTime {
                prepareBed(element, control, after: playing, at: time, state: &state, into: &commands)
            }
            guard time >= state.rotationTime, let next = state.nextBed else { return }
            startBed(element, next, fade: Self.rotationFadeSeconds, at: time, state: &state, into: &commands)
        } else {
            let next =
                state.nextBed.flatMap { control.variantsOn[$0.variant] ? $0 : nil }
                ?? BedStart(variant: pick(control.enabledVariants), startPoint: .random(in: 0..<1, using: &generator))
            startBed(element, next, fade: Self.bedFadeSeconds, at: time, state: &state, into: &commands)
        }
    }

    private mutating func startBed(
        _ element: SceneElement, _ start: BedStart, fade: Double, at time: Double,
        state: inout ElementState, into commands: inout [Command]
    ) {
        state.bedVariant = start.variant
        state.nextBed = nil
        state.rotationTime = time + .random(in: Self.rotationSeconds, using: &generator)
        state.prepareTime = time + fade
        commands.append(
            .crossfade(
                BedCrossfade(
                    element: element.id, variant: start.variant, time: time, duration: fade,
                    startPoint: start.startPoint)))
    }

    /// Picks the next variant and tells the renderer to load it. The rotation waits until the renderer has had
    /// `prepareSeconds` to load it.
    private mutating func prepareBed(
        _ element: SceneElement, _ control: ControlState, after playing: Int, at time: Double,
        state: inout ElementState, into commands: inout [Command]
    ) {
        guard let variant = control.enabledVariants.filter({ $0 != playing }).randomElement(using: &generator)
        else { return }
        let next = BedStart(variant: variant, startPoint: .random(in: 0..<1, using: &generator))
        state.nextBed = next
        state.rotationTime = max(state.rotationTime, time + Self.prepareSeconds)
        commands.append(.prepare(element: element.id, variant: variant, startPoint: next.startPoint))
    }

    private mutating func scheduleEvents(
        _ element: SceneElement, _ timing: RandomTiming, _ control: ControlState, _ effect: DialEffect,
        at time: Double, state: inout ElementState, cues: inout [ReactionCue], into commands: inout [Command]
    ) {
        if element.movement.spells {
            if time >= state.nextSpellTime {
                state.activityTarget = .random(in: 0.35...1.6, using: &generator)
                state.nextSpellTime = time + .random(in: 60...180, using: &generator)
            }
            state.activity += (state.activityTarget - state.activity) * Self.easeStep(seconds: Self.spellEaseSeconds)
        }
        guard control[.volume] ?? 0 > 0 else {
            state.nextEventTime = nil
            state.pauseLeft = nil
            state.run = nil
            state.answer = nil
            state.triggered = false
            state.triggerLine = nil
            return
        }
        // Infinite when the rate is 0.
        let meanGap = 60 / (Self.eventsPerMinute(amount: control[.amount] ?? 0.5) * state.activity * effect.rate)
        guard meanGap.isFinite else {
            // No events at rate 0. A pending run or trigger turns into a pause, which ends when the rate rises.
            if state.nextEventTime != nil { state.pauseLeft = randomGap(mean: 1) }
            state.nextEventTime = nil
            state.run = nil
            state.answer = nil
            state.triggered = false
            return
        }
        let runGap = timing.runGap ?? 0.4...(0.4 + min(3, meanGap))
        let spread = purpose.pitchSpread(of: element.sound)
        let answerChance = timing.answerChance * reactionChanceFactor(plays: true)
        // `pause` is what is left of the pause before `next`, in mean gaps from `time`. Nil when `next` is fixed.
        var next: Double
        var pause: Double?
        if let fixed = state.nextEventTime {
            next = fixed
        } else {
            let left = state.pauseLeft.map { $0 - Self.tickSeconds / meanGap } ?? randomGap(mean: 1)
            next = time + max(left, 0) * meanGap
            pause = left
        }
        // The pause counts in mean gaps, so a rate that rises shortens it. As the prototype's absolute times, the
        // minimum gap still holds. A trigger's one play may come sooner, as in the prototype.
        if !state.triggered { next = max(next, state.lastStart + timing.minGap) }
        while max(next, state.hushUntil) < time + Self.lookaheadSeconds {
            next = max(next, state.hushUntil)
            let answer = state.answer.flatMap { control.variantsOn[$0.variant] ? $0 : nil }
            // An answer or a triggered play is one event: no run follows it and nothing answers it.
            let single = answer != nil || state.triggered
            state.answer = nil
            state.triggered = false
            let voice =
                answer ?? state.run.flatMap { control.variantsOn[$0.variant] ? $0 : nil }
                ?? newVoice(element.placement, control, effect)
            let variant = element.sound.variants[voice.variant]
            let clip = Int.random(in: variant.clips.indices, using: &generator)
            let rate = 1 + Double.random(in: -spread...spread, using: &generator)
            let levelDb = Double.random(in: -Self.eventLevelSpreadDb...Self.eventLevelSpreadDb, using: &generator)
            let clipSeconds = variant.clips[clip].duration / rate
            state.lastStart = next
            commands.append(
                .play(
                    EventPlay(
                        element: element.id, variant: voice.variant, clip: clip, time: next,
                        pan: voice.pan, distance: voice.distance, rate: rate, level: Self.gain(db: levelDb))))
            if let line = state.triggerLine {
                commands.append(.report(line: line, time: next))
                state.triggerLine = nil
            }
            if answer != nil, let note = timing.answerNote {
                commands.append(.report(line: note.replacing("{side}", with: Self.side(of: voice.pan)), time: next))
            }
            cues.append(
                ReactionCue(
                    kind: .event, source: element.id, variant: voice.variant, start: next, end: next + clipSeconds,
                    strength: 1 - voice.distance))

            if !single, Double.random(in: 0..<1, using: &generator) < timing.runChance {
                state.run = voice
                next += max(timing.minGap, clipSeconds + .random(in: runGap, using: &generator) * effect.runGap)
                pause = nil
            } else if !single, answerChance > 0, Double.random(in: 0..<1, using: &generator) < answerChance {
                state.answer = answerVoice(to: voice, element.placement, control, effect)
                state.run = nil
                next += max(timing.minGap, clipSeconds + .random(in: timing.answerGap, using: &generator))
                pause = nil
            } else {
                // Runs and answers bunch events together, so the pause is longer than `meanGap` to keep the average
                // rate. Per event that is not an answer, `answers` answers follow; each event is followed by a run
                // gap, an answer gap or a pause. With runChance 1 only a single event gets here, and the Element
                // plays one endless run after it.
                let answers = (1 - timing.runChance) * answerChance
                let runInterval =
                    variant.meanClipDuration
                    + (runGap.lowerBound + runGap.upperBound) / 2 * effect.runGap
                let answerInterval =
                    variant.meanClipDuration + (timing.answerGap.lowerBound + timing.answerGap.upperBound) / 2
                let pauseMean =
                    timing.runChance < 1
                    ? max(meanGap * (1 + answers) - timing.runChance * runInterval - answers * answerInterval, 0)
                        / (1 - timing.runChance)
                    : meanGap
                state.run = nil
                // Regularity keeps that share of the pause at its mean, as the prototype does.
                let gap = timing.regularity * pauseMean + (1 - timing.regularity) * randomGap(mean: pauseMean)
                next += max(timing.minGap, gap)
                pause = (next - time) / meanGap
            }
        }
        state.nextEventTime = pause == nil ? next : nil
        state.pauseLeft = pause
    }

    /// A new run gets a random side and a distance spread around the Distance control and the Dials' offset.
    private mutating func newVoice(_ placement: Placement, _ control: ControlState, _ effect: DialEffect) -> Voice {
        Voice(
            variant: pick(control.enabledVariants),
            pan: .random(in: -placement.width...placement.width, using: &generator),
            distance: newDistance(placement, control, effect))
    }

    /// An answer comes from the same variant on the other side, mirrored with a little spread, and at least
    /// `answerOffCentre` from the centre so that the side can be heard. It gets a new distance.
    private mutating func answerVoice(
        to voice: Voice, _ placement: Placement, _ control: ControlState, _ effect: DialEffect
    ) -> Voice {
        let offCentre = abs(voice.pan) + .random(in: -0.2...0.2, using: &generator)
        let side: Double = voice.pan < 0 ? 1 : -1
        return Voice(
            variant: voice.variant, pan: side * min(max(offCentre, Self.answerOffCentre), placement.width),
            distance: newDistance(placement, control, effect))
    }

    private mutating func newDistance(_ placement: Placement, _ control: ControlState, _ effect: DialEffect) -> Double {
        let spread = Double.random(in: -0.5...0.5, using: &generator) * placement.spread
        return min(max((control[.distance] ?? 0) + effect.distance + spread, 0), 1)
    }

    /// The side word for an answer's line. An answer is never at the centre.
    static func side(of pan: Double) -> String {
        pan < 0 ? "left" : "right"
    }

    /// The variant rule keeps at least one variant on, so `indices` is never empty.
    private mutating func pick(_ indices: [Int]) -> Int {
        indices.randomElement(using: &generator)!
    }

    /// A pause with an exponential spread, so events come at random times at an average rate.
    private mutating func randomGap(mean: Double) -> Double {
        -log(1 - Double.random(in: 0..<1, using: &generator)) * mean
    }

    /// The fraction of the way to its target that a value with this time constant moves in one tick.
    static func easeStep(seconds: Double) -> Double {
        1 - exp(-tickSeconds / seconds)
    }

    /// The Amount slider from 0 to 1 maps to 0.5 to 30 events per minute, as in the prototype.
    static func eventsPerMinute(amount: Double) -> Double {
        0.5 * pow(60, amount)
    }

    /// The Volume slider follows a square law. Beds get the prototype's 1.6 times gain over events.
    static func level(volume: Double, timing: Timing) -> Double {
        if case .continuous = timing { volume * volume * 1.6 } else { volume * volume }
    }

    static func gain(db: Double) -> Double {
        pow(10, db / 20)
    }
}

/// The slow random movement that every Element level has. Each move goes in a straight line in dB to a new target.
struct LevelMove {
    /// How long each move takes. The spec asks for 4 s or more.
    static let seconds: ClosedRange<Double> = 4...9

    private var from = 0.0
    private var target = 0.0
    private var start = -Double.infinity
    private var duration = 0.0

    /// The offset in dB at `time`. When a move ends, the next one starts toward a new target within `limit`.
    /// When the limit falls below the move, a new move heads back inside it over the shortest move time.
    mutating func db(at time: Double, limit: Double, using generator: inout some RandomNumberGenerator) -> Double {
        if time >= start + duration {
            startMove(from: target, at: time, limit: limit, using: &generator)
            duration = .random(in: Self.seconds, using: &generator)
        } else if max(abs(target), abs(value(at: time))) > limit + 1e-9 {
            startMove(from: value(at: time), at: time, limit: limit, using: &generator)
            duration = Self.seconds.lowerBound
        }
        return value(at: time)
    }

    private func value(at time: Double) -> Double {
        from + (target - from) * (time - start) / duration
    }

    private mutating func startMove(
        from value: Double, at time: Double, limit: Double, using generator: inout some RandomNumberGenerator
    ) {
        from = value
        target = .random(in: -limit...limit, using: &generator)
        start = time
    }
}

/// One rise, hold and fall of a swell. Gusts do not overlap: the next one starts after this one ends.
struct Gust {
    var start: Double
    var rise: Double
    var hold: Double
    var fall: Double
    /// From 0 to 1: how far the peak lifts the Element from its lull toward full level and tone.
    var strength: Double

    var end: Double { start + rise + hold + fall }

    /// From 0 (lull) to `strength` (peak), with eased rise and fall. 0 before the gust starts.
    func height(at time: Double) -> Double {
        let elapsed = time - start
        let x =
            if elapsed < 0 { 0.0 } else if elapsed < rise { elapsed / rise } else if elapsed < rise + hold { 1.0 } else
            {
                max(0, 1 - (elapsed - rise - hold) / fall)
            }
        return strength * x * x * (3 - 2 * x)
    }
}

extension Variant {
    var meanClipDuration: Double {
        clips.map(\.duration).reduce(0, +) / Double(clips.count)
    }
}
