import Foundation

extension Scene {
    /// Decodes a Scene file in the prototype engine's format (`prototypes/engine/README.md`). The `manifest` maps each
    /// recording's source id to its clip files, as `assets/manifest.json` does. `clipDuration` gives a clip file's
    /// length in seconds.
    ///
    /// The format has three additions to the prototype's: each Element's `levelDb` maps each source id to the
    /// recording's level (see `Variant.levelDb`), `sharp` marks a sudden, hard event Element, and an Element of kind
    /// `noise` has a `color` (`white`, `pink` or `brown`) and no `sources`: the renderer synthesizes it. Fields the
    /// engine does not use, such as `sub`, the Scene's `kind`, `fit` and `prep`, are ignored.
    ///
    /// Throws `DecodingError` for malformed JSON or a missing or mistyped field, and `SceneFileError` for data that
    /// does not make a playable Scene, such as a value outside the range the format gives, a recorded Element without
    /// `sources` (`noClips`) or a noise Element with a field that only recordings have (`invalidValue`).
    public init(json: Data, manifest: Data, clipDuration: (String) throws -> Double) throws {
        let decoder = JSONDecoder()
        let file = try decoder.decode(SceneFile.self, from: json)
        let entries = try decoder.decode([String: ManifestEntry].self, from: manifest)
        let space = Space()
        let music = try file.music?.setup(at: "music")
        self.init(
            id: file.id, title: file.title, start: file.start,
            space: Space(
                seconds: file.space?.seconds ?? space.seconds, decay: file.space?.decay ?? space.decay,
                wet: file.space?.wet ?? space.wet),
            // Sorted, so that the order does not change from run to run.
            dials: try file.dials.sorted { $0.key < $1.key }.map { id, dial in
                try require(unit(dial.user?.value), at: "dials.\(id).user.value")
                return Dial(
                    id: id, label: dial.label,
                    user: dial.user.map { Control(label: $0.label, initial: $0.value, words: $0.words ?? []) })
            },
            sections: try file.sections.sorted { $0.key < $1.key }.map { id, section in
                for (dial, target) in section.dials {
                    try require(unit(target), at: "sections.\(id).dials.\(dial)")
                }
                try require((section.bars ?? 1) > 0, at: "sections.\(id).bars")
                try require(unit(section.energy), at: "sections.\(id).energy")
                return Section(
                    id: id, label: section.label, note: section.note, dialTargets: section.dials, next: section.next,
                    bars: section.bars, energy: section.energy)
            },
            sectionLength: try range(file.sectionLength, at: "sectionLength", positive: true) ?? 60...150,
            allowedSections: [.focus: file.purposes?.focus, .sleep: file.purposes?.sleep].compactMapValues { $0 },
            elements: try file.elements.map {
                try $0.element(entries: entries, clipDuration: clipDuration, musicDistance: music?.distance)
            },
            reactions: try (file.reactions ?? []).enumerated().map { try $1.reaction(at: "reactions[\($0)]") },
            music: music)
        try validate()
    }
}

/// A `[min, max]` pair of seconds as a range. `positive` asks for a smallest value above 0, for a length that the
/// engine divides by. `signed` allows values below 0, for a time before another time.
private func range(
    _ pair: [Double]?, at place: String, positive: Bool = false, signed: Bool = false
) throws -> ClosedRange<Double>? {
    guard let pair else { return nil }
    try require(
        pair.count == 2 && pair[0] <= pair[1] && (positive ? pair[0] > 0 : signed || pair[0] >= 0), at: place)
    return pair[0]...pair[1]
}

private func require(_ valid: Bool, at place: String) throws {
    guard valid else { throw SceneFileError.invalidValue(place: place) }
}

/// Whether a value that the format gives from 0 to 1 is in that range. A missing value passes.
private func unit(_ value: Double?) -> Bool {
    value.map { (0...1).contains($0) } ?? true
}

/// A `[at 0, at 1]` pair.
private func pair(_ values: [Double]?, at place: String) throws -> DialPair? {
    guard let values else { return nil }
    guard values.count == 2 else { throw SceneFileError.invalidValue(place: place) }
    return DialPair(atZero: values[0], atOne: values[1])
}

/// A delay send in a Scene file: one level for every Distance, or a pair `[at Distance 0, at Distance 1]`.
private struct DelaySendFile: Decodable {
    var levels: [Double]
    var isPair: Bool

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let level = try? container.decode(Double.self) {
            levels = [level]
            isPair = false
        } else {
            levels = try container.decode([Double].self)
            isPair = true
        }
    }
}

private struct ManifestEntry: Decodable {
    var files: [String]
    var midi: Int?
    var voice: String?
    var velocity: Double?
    var loop: Bool?
}

private struct SceneFile: Decodable {
    struct SpaceFile: Decodable {
        var seconds: Double?
        var decay: Double?
        var wet: Double?
    }

    struct DialFile: Decodable {
        struct User: Decodable {
            var label: String
            var value: Double
            var words: [String]?
        }

        var label: String
        var user: User?
    }

    struct SectionFile: Decodable {
        var label: String
        var note: String?
        var dials: [String: Double]
        var next: [String]
        var bars: Int?
        var energy: Double?
    }

    struct Purposes: Decodable {
        var focus: [String]?
        var sleep: [String]?
    }

    var id: String
    var title: String
    var start: String
    var space: SpaceFile?
    var dials: [String: DialFile]
    var sections: [String: SectionFile]
    var sectionLength: [Double]?
    var purposes: Purposes?
    var elements: [ElementFile]
    var reactions: [ReactionFile]?
    var music: MusicFile?
}

private struct ElementFile: Decodable {
    enum Kind: String, Decodable {
        case bed, events
        /// Notes that the Scene's composer writes: `Timing.composed`.
        case notes
        /// Continuous noise that the renderer synthesizes, with a `color` and no `sources`.
        case noise
    }

    struct TremoloFile: Decodable {
        var rate: Double
        var depth: Double
    }

    struct DipFile: Decodable {
        var by: String
        var depth: Double
        var hold: Double
        var recovery: Double
    }

    struct Labels: Decodable {
        var amount: String?
        var distance: String
    }

    struct SwellFile: Decodable {
        var label: String
        var value: Double
        var words: [String]?
        var rise: [Double]?
        var hold: [Double]?
        var fall: [Double]?
        var depth: Double?
        var bright: Bool?
        var gap: [Double]?
    }

    struct Response: Decodable {
        var db: [Double]?
        var rate: [Double]?
        var runGap: [Double]?
        var dist: [Double]?
        var swell: [Double]?
    }

    var id: String
    var name: String
    var kind: Kind
    var vol: Double
    var sources: [String]?
    var levelDb: [String: Double]?
    var color: String?
    var sharp: Bool?
    var sleepDb: Double?
    var respond: [String: Response]?
    var swell: SwellFile?
    var rate: Double?
    /// A notes Element's Amount: what the events' `rate` is to an events Element.
    var amount: Double?
    var dist: Double?
    /// A notes Element's own Distance block, which replaces the music block's.
    var distance: DistanceFile?
    var labels: Labels?
    var run: Double?
    var runGap: [Double]?
    var answer: Double?
    var answerNote: String?
    var answerGap: [Double]?
    var minGap: Double?
    var regularity: Double?
    var pitch: Double?
    var width: Double?
    var spread: Double?
    var spells: Bool?
    var send: Double?
    var voices: Int?
    var tremolo: TremoloFile?
    var dip: DipFile?
    /// A number, or a pair `[at Distance 0, at Distance 1]`.
    var delaySend: DelaySendFile?
    /// False for a notes Element that has no row in Tune and that Remix does not move. It then needs no `amount`,
    /// `dist` or `labels`.
    var tune: Bool?

    /// `musicDistance` is the music block's Distance, which a notes Element gets.
    func element(
        entries: [String: ManifestEntry], clipDuration: (String) throws -> Double, musicDistance: MusicDistance?
    ) throws -> SceneElement {
        let place = "elements.\(id)"
        for (field, value) in [
            ("vol", vol), ("rate", rate), ("amount", amount), ("dist", dist), ("run", run), ("answer", answer),
            ("width", width),
            ("swell.value", swell?.value), ("regularity", regularity), ("send", send),
        ] {
            try require(unit(value), at: "\(place).\(field)")
        }
        try require((spread ?? 0) >= 0, at: "\(place).spread")
        // A gap of 0 could schedule events without end. The spec allows a pitch change of at most ±6%, which is a
        // `pitch` (the width of the spread) of at most 0.12.
        try require((minGap ?? 1) > 0, at: "\(place).minGap")
        try require((0...Sound.largestPitchSpread).contains((pitch ?? 0) / 2), at: "\(place).pitch")
        try require((voices ?? 1) > 0, at: "\(place).voices")
        let delayLevels = delaySend?.levels ?? []
        try require(delaySend?.isPair != true || delayLevels.count == 2, at: "\(place).delaySend")
        try require(delayLevels.allSatisfy { (0...1).contains($0) }, at: "\(place).delaySend")
        try require(unit(tremolo?.depth) && (tremolo?.rate ?? 1) > 0, at: "\(place).tremolo")
        // The renderer wobbles only Elements that play notes or events.
        try require(tremolo == nil || (kind != .bed && kind != .noise), at: "\(place).tremolo")
        try require(
            dip.map { unit($0.depth) && $0.hold >= 0 && $0.recovery > 0 } ?? true, at: "\(place).dip")
        // The renderer dips only Elements that play notes or events.
        try require(dip == nil || (kind != .bed && kind != .noise), at: "\(place).dip")
        // Only a notes Element has a row in Tune to leave out.
        try require(tune == nil || kind == .notes, at: "\(place).tune")
        // The renderer feeds the delay only from Elements that play notes or events.
        try require(
            delayLevels.allSatisfy { $0 == 0 } || (kind != .bed && kind != .noise), at: "\(place).delaySend")
        let sound = try sound(entries: entries, clipDuration: clipDuration)
        let volume = Control(label: "Volume", initial: vol)
        var controls = Controls(
            volume: volume, swell: swell.map { Control(label: $0.label, initial: $0.value, words: $0.words ?? []) })
        let timing: Timing
        var elementMusicDistance: MusicDistance?
        switch kind {
        case .bed, .noise:
            try require(distance == nil, at: "\(place).distance")
            timing = .continuous
        case .notes:
            timing = .composed
            // A bright swell, the default, would set the same low-pass as the composer's layer tone.
            try require(swell == nil || swell?.bright == false, at: "\(place).swell.bright")
            if tune != false { try addAmountAndDistance(to: &controls, amount: amount, amountField: nil) }
            elementMusicDistance = try distance?.musicDistance(at: "\(place).distance") ?? musicDistance
            // A notes Element with its own `send` keeps that send at every Distance.
            if let send {
                elementMusicDistance?.sendNear = send
                elementMusicDistance?.sendFar = send
            }
        case .events:
            try require(distance == nil, at: "\(place).distance")
            try addAmountAndDistance(to: &controls, amount: rate, amountField: "rate")
            let defaults = RandomTiming()
            timing = .random(
                RandomTiming(
                    runChance: run ?? defaults.runChance, runGap: try range(runGap, at: "\(place).runGap"),
                    answerChance: answer ?? defaults.answerChance, answerNote: answerNote,
                    answerGap: try range(answerGap, at: "\(place).answerGap") ?? defaults.answerGap,
                    minGap: minGap ?? defaults.minGap, regularity: regularity ?? defaults.regularity))
        }
        let placement = Placement()
        return SceneElement(
            id: id, name: name, sound: sound, timing: timing,
            placement: Placement(
                width: width ?? placement.width, spread: spread ?? placement.spread,
                spaceSend: send ?? placement.spaceSend),
            movement: Movement(swell: try swell.map { try $0.swell(at: "\(place).swell") }, spells: spells ?? true),
            controls: controls,
            responses: try (respond ?? [:]).mapValues { response in
                let at = "\(place).respond"
                return DialResponse(
                    levelDb: try pair(response.db, at: "\(at).db"), rate: try pair(response.rate, at: "\(at).rate"),
                    runGap: try pair(response.runGap, at: "\(at).runGap"),
                    distance: try pair(response.dist, at: "\(at).dist"),
                    swell: try pair(response.swell, at: "\(at).swell"))
            },
            sharp: sharp ?? false, settleFadeDb: sleepDb, voices: voices,
            tremolo: tremolo.map { Tremolo(rate: $0.rate, depth: $0.depth) },
            dip: dip.map { LevelDip(source: $0.by, depth: $0.depth, hold: $0.hold, recovery: $0.recovery) },
            delaySend: delayLevels.first ?? 0, delaySendFar: delaySend?.isPair == true ? delayLevels[1] : nil,
            musicDistance: elementMusicDistance, inTune: tune ?? true)
    }

    /// The Amount and Distance controls of an Element that plays events or notes. `amountField` is nil when the
    /// Amount is optional, as for notes: an Element without one has no Amount control.
    private func addAmountAndDistance(to controls: inout Controls, amount: Double?, amountField: String?) throws {
        if let amountField, amount == nil { throw SceneFileError.missingControl(element: id, field: amountField) }
        guard let dist else { throw SceneFileError.missingControl(element: id, field: "dist") }
        guard let labels else { throw SceneFileError.missingControl(element: id, field: "labels") }
        if let amount {
            guard let label = labels.amount else {
                throw SceneFileError.missingControl(element: id, field: "labels")
            }
            controls.amount = Control(label: label, initial: amount)
        }
        controls.distance = Control(label: labels.distance, initial: dist)
    }
}

extension ElementFile {
    /// A noise Element's color, or a recorded Element's variants with their clips from the manifest.
    fileprivate func sound(entries: [String: ManifestEntry], clipDuration: (String) throws -> Double) throws -> Sound {
        let place = "elements.\(id)"
        if kind == .noise {
            guard let color = color.flatMap(NoiseColor.init(rawValue:)) else {
                throw SceneFileError.invalidValue(place: "\(place).color")
            }
            // A noise has no recordings, no swell and no pitch.
            for (field, given) in [
                ("sources", sources != nil), ("levelDb", levelDb != nil), ("swell", swell != nil),
                ("pitch", pitch != nil),
            ] {
                try require(!given, at: "\(place).\(field)")
            }
            return Sound(variants: [], noise: color)
        }
        try require(color == nil, at: "\(place).color")
        let variants = try (sources ?? []).map { source in
            guard let level = levelDb?[source] else {
                throw SceneFileError.invalidValue(place: "\(place).levelDb.\(source)")
            }
            guard let entry = entries[source], !entry.files.isEmpty else {
                throw SceneFileError.noClips(element: id, source: source)
            }
            let clips = try entry.files.map { clip in
                let duration = try clipDuration(clip)
                guard duration > 0 else { throw SceneFileError.invalidValue(place: "duration of \(clip)") }
                return Clip(file: clip, duration: duration)
            }
            return Variant(
                source: source, clips: clips, levelDb: level, midi: entry.midi, voice: entry.voice,
                velocity: entry.velocity, loop: entry.loop ?? false)
        }
        var sound = Sound(variants: variants)
        // The prototype's `pitch` is the width of the spread, half of it up and half down.
        if let pitch { sound.pitchSpread = pitch / 2 }
        return sound
    }
}

extension ElementFile.SwellFile {
    fileprivate func swell(at place: String) throws -> Swell {
        let defaults = Swell()
        let gap = try pair(gap, at: "\(place).gap")
        try require(gap.map { $0.atZero >= 0 && $0.atOne >= 0 } ?? true, at: "\(place).gap")
        try require((depth ?? 0) >= 0, at: "\(place).depth")
        return Swell(
            rise: try range(rise, at: "\(place).rise", positive: true) ?? defaults.rise,
            hold: try range(hold, at: "\(place).hold") ?? defaults.hold,
            fall: try range(fall, at: "\(place).fall", positive: true) ?? defaults.fall,
            depthDb: depth ?? defaults.depthDb, bright: bright ?? defaults.bright,
            gapAtLowest: gap?.atZero ?? defaults.gapAtLowest, gapAtHighest: gap?.atOne ?? defaults.gapAtHighest)
    }
}

private struct ReactionFile: Decodable {
    enum Cue: String, Decodable {
        case swell, event
    }

    enum Effect: String, Decodable {
        case hush, trigger, boost
    }

    var when: Cue
    var of: String
    var minStrength: Double?
    var `do`: Effect
    var target: String
    var chance: Double?
    var after: [Double]?
    var note: String?
    var db: Double?
    var release: Double?

    func reaction(at place: String) throws -> Reaction {
        try require(unit(minStrength), at: "\(place).minStrength")
        try require(unit(chance), at: "\(place).chance")
        // The boost's release divides.
        try require((release ?? 1) > 0, at: "\(place).release")
        let effect: Reaction.Effect =
            switch `do` {
            case .hush: .hush
            case .trigger: .trigger
            // The prototype's defaults.
            case .boost: .boost(db: db ?? 4, release: release ?? 0.8)
            }
        return Reaction(
            cue: when == .swell ? .swell : .event, source: of, minStrength: minStrength ?? 0, effect: effect,
            target: target, chance: chance ?? 1, after: try range(after, at: "\(place).after", signed: true),
            note: note)
    }
}

private struct MusicFile: Decodable {
    struct Delay: Decodable {
        var steps: Int
        var feedback: Double
        var cutoff: Double
    }

    struct Compressor: Decodable {
        var threshold: Double
        var headroom: Double
        var attack: Double
        var release: Double
    }

    var composer: String
    var tempo: [Double]
    var tempoDial: String?
    var stepsPerBeat: Int
    var beatsPerBar: Int
    var swing: Double
    var focusMinBars: Int?
    var delay: Delay?
    var compressor: Compressor?
    var busTone: [Double]?
    var distance: DistanceFile
    var outputDb: Double?
    var sectionScale: [String: Double]?

    func setup(at place: String) throws -> MusicSetup {
        try require(stepsPerBeat > 0 && beatsPerBar > 0, at: "\(place).stepsPerBeat")
        try require((0...1).contains(swing), at: "\(place).swing")
        try require((focusMinBars ?? 1) > 0, at: "\(place).focusMinBars")
        // A tempo with a Dial is a range. Without one it is one value.
        try require(tempoDial == nil ? tempo.count == 1 : tempo.count == 2, at: "\(place).tempo")
        let tempo = try range(tempoDial == nil ? tempo + tempo : tempo, at: "\(place).tempo", positive: true) ?? 1...1
        // A feedback of 1 repeats the echo without end.
        try require((delay?.steps ?? 1) > 0 && (0..<1).contains(delay?.feedback ?? 0), at: "\(place).delay")
        // The renderer's delay holds at most 2 s, and the delay is longest at the slowest tempo.
        let longestDelay = Double(delay?.steps ?? 0) * 60 / (tempo.lowerBound * Double(stepsPerBeat))
        try require(longestDelay <= 2, at: "\(place).delay")
        let distance = try distance.musicDistance(at: "\(place).distance")
        try require((outputDb ?? 0) <= 0, at: "\(place).outputDb")
        var scale: [Purpose: Double] = [:]
        for (name, factor) in sectionScale ?? [:] {
            guard let purpose = Purpose.allCases.first(where: { "\($0)" == name }) else {
                throw SceneFileError.unknownName(name, place: "\(place).sectionScale")
            }
            try require(factor > 0, at: "\(place).sectionScale.\(name)")
            scale[purpose] = factor
        }
        return MusicSetup(
            composer: composer, tempo: tempo,
            tempoDial: tempoDial, stepsPerBeat: stepsPerBeat, beatsPerBar: beatsPerBar, swing: swing,
            focusMinBars: focusMinBars,
            delay: delay.map { DelaySetup(steps: $0.steps, feedback: $0.feedback, cutoff: $0.cutoff) },
            compressor: compressor.map {
                CompressorSetup(threshold: $0.threshold, headroom: $0.headroom, attack: $0.attack, release: $0.release)
            },
            busTone: try range(busTone, at: "\(place).busTone", positive: true),
            distance: distance,
            outputDb: outputDb ?? 0, sectionScale: scale)
    }
}

/// A Distance block of a Scene file: `[at Distance 0, at Distance 1]` pairs, and the dry level at Distance 1.
private struct DistanceFile: Decodable {
    var send: [Double]
    var cutoff: [Double]
    var dryFarDb: Double?

    func musicDistance(at place: String) throws -> MusicDistance {
        // The renderer's low-pass works up to 20 kHz.
        try require(
            send.count == 2 && send.allSatisfy { (0...1).contains($0) }
                && cutoff.count == 2 && cutoff.allSatisfy { $0 > 0 && $0 <= 20000 } && (dryFarDb ?? 0) <= 0,
            at: place)
        return MusicDistance(
            sendNear: send[0], sendFar: send[1], cutoffNear: cutoff[0], cutoffFar: cutoff[1], dryFarDb: dryFarDb ?? 0)
    }
}
