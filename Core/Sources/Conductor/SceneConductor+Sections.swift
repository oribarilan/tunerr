/// Sections set Dial targets, the Dials ease toward them, and each Element responds to the Dials.
extension SceneConductor {
    /// How long a Section lasts with fast-forward on.
    static var fastSectionSeconds: ClosedRange<Double> { 10...20 }
    /// The time constant of a Dial's ease toward its target.
    static var dialEaseSeconds: Double { 12 }
    static var fastDialEaseSeconds: Double { 3 }

    /// Ends the current Section on the next tick and picks the next one, as when a Section ends on its own. A music
    /// Section in bars ends on the first bar line after the composed notes instead.
    public mutating func startNextSection() {
        if !requestMusicSection(nil) { sectionEnd = -.infinity }
    }

    /// Ends the current Section within the shortest fast Section and asks for a different one after it: one that the
    /// current Section lists, or else any other, that the Purpose allows. A music Section in bars ends on the first
    /// bar line after the composed notes instead.
    mutating func fastForwardStarted() {
        let listed = section.next.filter { $0 != section.id && isAllowed($0) }
        let others = scene.sections.map(\.id).filter { $0 != section.id && isAllowed($0) }
        let pick = (listed.isEmpty ? others : listed).randomElement(using: &generator)
        guard !requestMusicSection(pick) else { return }
        sectionEnd = min(sectionEnd, nextTickTime + Self.fastSectionSeconds.lowerBound)
        requestedSection = pick ?? requestedSection
    }

    mutating func advanceSection(at time: Double, into commands: inout [Command]) {
        if time >= sectionEnd || musicSectionEnded {
            let requested = requestedSection.flatMap { id in
                isAllowed(id) ? scene.sections.first { $0.id == id } : nil
            }
            requestedSection = nil
            let next = requested ?? musicState?.nextSection ?? nextSection()
            if next.id != section.id {
                commands.append(.report(line: next.note ?? "\(scene.title): \(next.label.lowercased())", time: time))
            }
            section = next
            sectionEnd = time + sectionSeconds()
            musicSectionStarted()
        }
        let step = Self.easeStep(seconds: fastForward ? Self.fastDialEaseSeconds : Self.dialEaseSeconds)
        for dial in scene.dials {
            let value = dialValues[dial.id] ?? 0.5
            dialValues[dial.id] = value + (dialTarget(dial) - value) * step
        }
    }

    /// A random one of the `nextSectionCandidates()`, or the current Section when there are none.
    mutating func nextSection() -> Section {
        let choices = nextSectionCandidates().compactMap { id in scene.sections.first { $0.id == id } }
        return choices.randomElement(using: &generator) ?? section
    }

    /// The ids of the Sections that the current one lists and the Purpose allows. When the Purpose allows none of
    /// them, the allowed Sections, as in the prototype.
    func nextSectionCandidates() -> [String] {
        let allowed = scene.allowedSections[purpose]
        let ids = section.next.filter { allowed?.contains($0) ?? true }
        return (ids.isEmpty ? allowed ?? [] : ids).filter { id in scene.sections.contains { $0.id == id } }
    }

    /// The length of the next Section in seconds: scaled by the Purpose in a music Scene.
    mutating func sectionSeconds() -> Double {
        let seconds = Double.random(
            in: fastForward ? Self.fastSectionSeconds : scene.sectionLength, using: &generator)
        return fastForward ? seconds : seconds * (scene.music?.sectionScale[purpose] ?? 1)
    }

    /// The Section moves the Dial around its center: the user's value, or the middle for a Dial the user does not set.
    /// The Purpose sets the size of the move, and the move shrinks to nothing as the Scene settles.
    func dialTarget(_ dial: Dial) -> Double {
        let center = userDials[dial.id] ?? 0.5
        let size = purpose.settings.sectionSize * (1 - settle)
        return min(max(center + ((section.dialTargets[dial.id] ?? 0.5) - 0.5) * size, 0), 1)
    }

    /// The Element's responses to the current Dial values, in the order of the Scene's Dials.
    func dialEffect(on element: SceneElement) -> DialEffect {
        var effect = DialEffect()
        for dial in scene.dials {
            guard let response = element.responses[dial.id], let value = dialValues[dial.id] else { continue }
            effect.levelDb += response.levelDb?.value(at: value) ?? 0
            effect.rate *= response.rate?.value(at: value) ?? 1
            effect.runGap *= response.runGap?.value(at: value) ?? 1
            effect.distance += response.distance?.value(at: value) ?? 0
            effect.swell *= response.swell?.value(at: value) ?? 1
        }
        return effect
    }
}

/// How the Dials change an Element at one moment, on top of the user's Controls.
struct DialEffect {
    var levelDb = 0.0
    var rate = 1.0
    var runGap = 1.0
    var distance = 0.0
    var swell = 1.0
}
