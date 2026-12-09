@testable import Conductor

/// A two-Element Scene: a wind bed with Gusts and birds that call at random.
func testScene() -> Scene {
    let wind = SceneElement(
        id: "wind", name: "Wind in trees",
        sound: Sound(
            variants: ["714265", "259968", "796198"].map {
                Variant(source: $0, clips: [Clip(file: "\($0).mp3", duration: 45)])
            }),
        timing: .continuous,
        movement: Movement(swell: Swell(), spells: false),
        controls: Controls(
            volume: Control(label: "Volume", initial: 0.55),
            swell: Control(label: "Gusts", initial: 0.5, words: ["steady", "light", "breezy", "gusty"])))
    let birds = SceneElement(
        id: "birds", name: "Birds",
        sound: Sound(
            variants: ["811988", "725332", "276560"].map { source in
                Variant(
                    source: source,
                    clips: [1.2, 2, 3, 4].enumerated().map { index, duration in
                        Clip(file: "\(source)_\(index).mp3", duration: duration)
                    })
            }),
        timing: .random(RandomTiming()),
        controls: Controls(
            volume: Control(label: "Volume", initial: 0.6),
            amount: Control(label: "How often", initial: 0.62),
            distance: Control(label: "Distance", initial: 0.35)))
    return Scene(
        id: "test", title: "Test", start: "calm",
        dials: [Dial(id: "wind", label: "Wind")],
        sections: [Section(id: "calm", label: "Calm", dialTargets: ["wind": 0.3], next: ["calm"])],
        elements: [wind, birds])
}

/// The test Scene with the Forest's Dials and Sections, and wind and birds that respond to the Dials as the
/// Forest's do. Each Section lasts `sectionLength` seconds.
func forestLikeScene(start: String = "calm", sectionLength: ClosedRange<Double> = 60...150) -> Scene {
    var scene = testScene()
    scene.start = start
    scene.sectionLength = sectionLength
    scene.dials = [Dial(id: "wind", label: "Wind"), Dial(id: "activity", label: "Activity")]
    scene.sections = [
        Section(
            id: "calm", label: "Calm", note: "The forest turns calm",
            dialTargets: ["wind": 0.3, "activity": 0.5], next: ["breezy", "lively", "calm", "hush"]),
        Section(
            id: "breezy", label: "Breezy", note: "The forest turns breezy",
            dialTargets: ["wind": 0.85, "activity": 0.3], next: ["calm", "lively", "breezy"]),
        Section(
            id: "lively", label: "Lively", note: "The forest turns lively",
            dialTargets: ["wind": 0.25, "activity": 0.9], next: ["calm", "breezy", "hush"]),
        Section(
            id: "hush", label: "Hush", note: "The forest hushes",
            dialTargets: ["wind": 0.1, "activity": 0.05], next: ["calm"]),
    ]
    scene.allowedSections = [.focus: ["calm", "breezy"], .sleep: ["calm", "hush"]]
    scene.elements[0].responses = [
        "wind": DialResponse(levelDb: DialPair(atZero: -5, atOne: 1.5), swell: DialPair(atZero: 0.3, atOne: 1.7))
    ]
    scene.elements[1].responses = [
        "activity": DialResponse(
            levelDb: DialPair(atZero: -4, atOne: 2), rate: DialPair(atZero: 0.2, atOne: 2),
            distance: DialPair(atZero: 0.2, atOne: -0.1)),
        "wind": DialResponse(rate: DialPair(atZero: 1.1, atOne: 0.6)),
    ]
    return scene
}

extension Scene {
    /// Sets which Sections can follow a Section.
    mutating func setNext(of id: String, to next: [String]) {
        sections[sections.firstIndex { $0.id == id }!].next = next
    }
}

func conductor(
    seed: UInt64 = 1, scene: Scene = testScene(), purpose: Purpose = .relax
) -> SceneConductor<SeededGenerator> {
    SceneConductor(scene: scene, startTime: 0, generator: SeededGenerator(seed: seed), purpose: purpose)
}

extension SceneConductor {
    /// Calls `advance(to:)` every 100 ms from `from` up to `to` and joins the Commands.
    mutating func run(from: Double = 0, to: Double) -> [Command] {
        (Int((from * 10).rounded())...Int((to * 10).rounded())).flatMap { advance(to: Double($0) / 10) }
    }

    /// Runs every 100 ms tick up to `to` and returns the Element's level on each tick.
    mutating func levelsPerTick(of element: String, to: Double) -> [Double] {
        var level = 0.0
        return (0...Int((to * 10).rounded())).map { tick in
            level = advance(to: Double(tick) / 10).levels(of: element).last ?? level
            return level
        }
    }
}

extension [Command] {
    var reports: [(line: String, time: Double)] {
        compactMap { if case .report(let line, let time) = $0 { (line, time) } else { nil } }
    }

    var plays: [EventPlay] {
        compactMap { if case .play(let play) = $0 { play } else { nil } }
    }

    var crossfades: [BedCrossfade] {
        compactMap { if case .crossfade(let fade) = $0 { fade } else { nil } }
    }

    func cutoffs(of element: String) -> [Double] {
        compactMap { if case .setTone(element, let cutoff) = $0 { cutoff } else { nil } }
    }

    func levels(of element: String) -> [Double] {
        compactMap { if case .setLevel(element, let level) = $0 { level } else { nil } }
    }
}

/// Splits one Element's plays into runs: a run is a stretch of consecutive plays from one side.
func runsBySide(_ plays: [EventPlay]) -> [[EventPlay]] {
    plays.reduce(into: []) { runs, play in
        if runs.last?.last?.pan == play.pan { runs[runs.count - 1].append(play) } else { runs.append([play]) }
    }
}

extension EventPlay {
    /// When the clip ends, with its duration in the test Scene.
    var end: Double {
        time + testScene().elements[1].sound.variants[variant].clips[clip].duration / rate
    }
}
