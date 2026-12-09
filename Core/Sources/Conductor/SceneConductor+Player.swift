/// What the player asks of the conductor: Remix, its Undo, and which Elements are in a gust for the activity dots.
extension SceneConductor {
    /// Gives each Element a new random Volume, and each composed Element a new random Amount, inside the Purpose's
    /// Remix range, and starts, on the next tick, a Section that the Purpose allows and that differs from the current
    /// one when the Purpose allows another. In a music Scene only the composed Elements move, so that a bed such as
    /// the vinyl hiss keeps its Volume (design.md decision 7, from the owner's test on the iPhone), and the composer
    /// makes new patterns. The Distances and the
    /// user's Dials, such as the Tempo, stay. Returns what `undo(_:)` needs to bring the Volumes, the Amounts and the
    /// Section back.
    public mutating func remix() -> RemixUndo {
        let composed = scene.elements.filter { if case .composed = $0.timing { true } else { false } }.map(\.id)
        let undo = RemixUndo(
            volumes: controls.compactMapValues { $0[.volume] }, section: section.id,
            amounts: controls.filter { composed.contains($0.key) }.compactMapValues { $0[.amount] })
        let range = purpose.settings.remixRange
        let moved = Set(scene.elements.filter(\.inTune).map(\.id))
        for id in (scene.music == nil ? scene.elements.map(\.id) : composed) where moved.contains(id) {
            controls[id]?.set(.volume, to: .random(in: range, using: &generator))
        }
        for id in composed {
            controls[id]?.set(.amount, to: .random(in: range, using: &generator))
        }
        if var composer = musicState?.composer {
            composer.remix(using: &generator)
            musicState?.composer = composer
        }
        startDifferentSection()
        return undo
    }

    /// Brings back the Volumes and the Amounts from before a Remix and starts its Section again on the next tick, if
    /// the Purpose still allows it.
    public mutating func undo(_ remix: RemixUndo) {
        for (id, volume) in remix.volumes {
            controls[id]?.set(.volume, to: volume)
        }
        for (id, amount) in remix.amounts {
            controls[id]?.set(.amount, to: amount)
        }
        startSection(remix.section)
    }

    /// The Elements whose swell is in a gust at `time`.
    public func gustingElements(at time: Double) -> Set<String> {
        Set(
            scene.elements.indices.filter { index in
                elementStates[index].gusts.contains { $0.start <= time && time < $0.end }
            }.map { scene.elements[$0].id })
    }

    /// Starts a random allowed Section other than the current one on the next tick. When the Purpose allows no other
    /// Section, the current one starts again.
    mutating func startDifferentSection() {
        let others = scene.sections.map(\.id).filter { $0 != section.id && isAllowed($0) }
        startSection(others.randomElement(using: &generator) ?? section.id)
    }

    /// Starts the named Section on the next tick, or on the first bar line after the composed notes in a music Section
    /// in bars. An unknown Section, or one the Purpose does not allow, is ignored.
    mutating func startSection(_ id: String) {
        guard scene.sections.contains(where: { $0.id == id }), isAllowed(id), !requestMusicSection(id) else { return }
        requestedSection = id
        sectionEnd = -.infinity
    }

    func isAllowed(_ section: String) -> Bool {
        scene.allowedSections[purpose]?.contains(section) ?? true
    }
}

/// What Undo needs to bring back the state from before a Remix.
public struct RemixUndo: Equatable, Sendable {
    /// Each Element's Volume, by Element id.
    public var volumes: [String: Double]
    /// The id of the Section that played.
    public var section: String
    /// Each composed Element's Amount, by Element id.
    public var amounts: [String: Double] = [:]
}
