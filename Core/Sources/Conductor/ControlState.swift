/// The user's current settings for one Element.
public struct ControlState: Equatable, Sendable {
    public private(set) var values: [ControlSlot: Double]
    /// One flag per variant. At least one is always on.
    public private(set) var variantsOn: [Bool]

    init(_ element: SceneElement) {
        values = Dictionary(
            uniqueKeysWithValues: ControlSlot.allCases.compactMap { slot in
                element.controls[slot].map { (slot, $0.initial) }
            })
        variantsOn = element.sound.variants.map { _ in true }
    }

    public subscript(slot: ControlSlot) -> Double? { values[slot] }

    public var enabledVariants: [Int] { variantsOn.indices.filter { variantsOn[$0] } }

    /// Sets a slot to a value, clamped to 0...1. Has no effect on a slot the Element lacks.
    public mutating func set(_ slot: ControlSlot, to value: Double) {
        guard values[slot] != nil else { return }
        values[slot] = min(max(value, 0), 1)
    }

    /// Turns a variant on or off. Turning off the last variant that is on has no effect.
    public mutating func setVariant(_ index: Int, on: Bool) {
        guard variantsOn.indices.contains(index), on || enabledVariants != [index] else { return }
        variantsOn[index] = on
    }
}
