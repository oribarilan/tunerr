/// Why a Scene file does not make a playable Scene.
public enum SceneFileError: Error, Equatable, CustomStringConvertible {
    case duplicateElement(id: String)
    /// The Element has neither a recording nor a noise color (`source` is nil), or the recording `source` has no
    /// clips in the manifest.
    case noClips(element: String, source: String?)
    /// An events or notes Element lacks a field that its Amount or Distance control needs: `rate` (events), `amount`
    /// (notes), `dist` or `labels`.
    case missingControl(element: String, field: String)
    /// A Section, Element or Dial name that the Scene does not have, or a composer that does not exist.
    case unknownName(String, place: String)
    /// A value that is missing, or a pair that is not two numbers (a range also needs its smaller number first).
    case invalidValue(place: String)

    public var description: String {
        switch self {
        case .duplicateElement(let id): "Two Elements have the id \"\(id)\""
        case .noClips(let element, nil): "Element \"\(element)\" has no recording"
        case .noClips(let element, let source?):
            "Recording \"\(source)\" of Element \"\(element)\" has no clips in the manifest"
        case .missingControl(let element, let field): "Element \"\(element)\" has no \"\(field)\""
        case .unknownName(let name, let place): "Unknown name \"\(name)\" in \(place)"
        case .invalidValue(let place): "Missing or invalid value at \(place)"
        }
    }
}

extension Scene {
    /// Checks what the conductor relies on: unique Element ids, a recording or a noise color for every Element, a
    /// continuous Timing for every noise, clips for every variant, and names that exist, a music composer's too.
    func validate() throws {
        var ids = Set<String>()
        for element in elements {
            guard ids.insert(element.id).inserted else { throw SceneFileError.duplicateElement(id: element.id) }
            if element.sound.noise != nil, case .random = element.timing {
                throw SceneFileError.invalidValue(place: "elements.\(element.id).kind")
            }
            guard !element.sound.variants.isEmpty || element.sound.noise != nil else {
                throw SceneFileError.noClips(element: element.id, source: nil)
            }
            if let variant = element.sound.variants.first(where: { $0.clips.isEmpty }) {
                throw SceneFileError.noClips(element: element.id, source: variant.source)
            }
        }
        let sectionIds = Set(sections.map(\.id))
        let dialIds = Set(dials.map(\.id))
        func check(_ names: some Sequence<String>, in known: Set<String>, place: String) throws {
            if let name = names.first(where: { !known.contains($0) }) {
                throw SceneFileError.unknownName(name, place: place)
            }
        }
        try check([start], in: sectionIds, place: "start")
        for section in sections {
            try check(section.next, in: sectionIds, place: "sections.\(section.id).next")
            try check(section.dialTargets.keys, in: dialIds, place: "sections.\(section.id).dials")
        }
        for (purpose, allowed) in allowedSections {
            try check(allowed, in: sectionIds, place: "purposes.\(purpose)")
        }
        for element in elements {
            try check(element.responses.keys, in: dialIds, place: "elements.\(element.id).respond")
            try check(element.dip.map { [$0.source] } ?? [], in: ids, place: "elements.\(element.id).dip.by")
            // Only an Element that plays notes or events has notes that can dip another.
            if let source = element.dip?.source, let sourceElement = elements.first(where: { $0.id == source }) {
                if case .continuous = sourceElement.timing {
                    throw SceneFileError.invalidValue(place: "elements.\(element.id).dip.by")
                }
            }
        }
        let composed = elements.filter { if case .composed = $0.timing { true } else { false } }
        if let first = composed.first, music == nil {
            throw SceneFileError.invalidValue(place: "elements.\(first.id).kind")
        }
        if let music {
            guard Composers.make(id: music.composer) != nil else {
                throw SceneFileError.unknownName(music.composer, place: "music.composer")
            }
            if let tempoDial = music.tempoDial, dials.first(where: { $0.id == tempoDial })?.user == nil {
                throw SceneFileError.unknownName(tempoDial, place: "music.tempoDial")
            }
        }
        for (index, reaction) in reactions.enumerated() {
            try check([reaction.source, reaction.target], in: ids, place: "reactions[\(index)]")
        }
    }
}
