import Conductor

/// What the user tunes in one Scene: the Controls of each Element by Element id, and the value of each user Dial by
/// Dial id.
struct SceneTuning: Equatable, Sendable {
    var controls: [String: ControlState]
    var userDials: [String: Double]
}

extension SceneTuning {
    /// The Scene's defaults: the conductor's starting `controls` and the initial value of each user Dial.
    init(defaultsOf scene: Scene, controls: [String: ControlState]) {
        self.controls = controls
        userDials = Dictionary(
            uniqueKeysWithValues: scene.dials.compactMap { dial in dial.user.map { (dial.id, $0.initial) } })
    }
}

/// A saved state or a Mix: only the values that differ from the Scene's defaults, by control path key, plus the
/// Purpose. So a later change to a default reaches every value the user did not change.
struct SceneChanges: Equatable, Sendable {
    var values: [String: Double] = [:]
    var purpose = Purpose.relax
}

extension SceneChanges {
    /// The values of `tuning` that differ from `defaults`.
    init(_ tuning: SceneTuning, purpose: Purpose, defaults: SceneTuning) {
        self.purpose = purpose
        for (id, state) in tuning.controls {
            guard let base = defaults.controls[id] else { continue }
            for (slot, value) in state.values where value != base[slot] {
                values[ControlPath.control(element: id, slot: slot).key] = value
            }
            for (index, on) in state.variantsOn.enumerated()
            where base.variantsOn.indices.contains(index) && on != base.variantsOn[index] {
                values[ControlPath.variant(element: id, index: index).key] = on ? 1 : 0
            }
        }
        for (id, value) in tuning.userDials where value != defaults.userDials[id] {
            values[ControlPath.dial(id).key] = value
        }
    }

    /// `defaults` with the changes on top. A key in no known format, or for an Element, slot, variant or Dial that
    /// the Scene no longer has, is ignored.
    func applied(to defaults: SceneTuning) -> SceneTuning {
        var tuning = defaults
        // Variants that turn on go first, so that turning others off never meets the last variant that is on.
        for (key, value) in values.sorted(by: { $0.value > $1.value }) {
            switch ControlPath(key) {
            case .control(let element, let slot):
                tuning.controls[element]?.set(slot, to: value)
            case .variant(let element, let index):
                tuning.controls[element]?.setVariant(index, on: value != 0)
            case .dial(let id) where tuning.userDials[id] != nil:
                tuning.userDials[id] = min(max(value, 0), 1)
            default:
                break
            }
        }
        return tuning
    }
}
