import Conductor

/// The key of one stored value: `element/<id>/<slot>`, `element/<id>/variant/<index>` or `dial/<id>`. This is the
/// one place for the format. A variant's value is 1 when it is on and 0 when it is off.
enum ControlPath: Hashable, Sendable {
    case control(element: String, slot: ControlSlot)
    case variant(element: String, index: Int)
    case dial(String)

    private static let slotNames: [ControlSlot: String] = [
        .volume: "volume", .amount: "amount", .distance: "distance", .swell: "swell",
    ]

    /// Nil for a key in no known format.
    init?(_ key: String) {
        let parts = key.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        switch parts.count {
        case 2 where parts[0] == "dial":
            self = .dial(parts[1])
        case 3 where parts[0] == "element":
            guard let slot = Self.slotNames.first(where: { $0.value == parts[2] })?.key else { return nil }
            self = .control(element: parts[1], slot: slot)
        case 4 where parts[0] == "element" && parts[2] == "variant":
            guard let index = Int(parts[3]) else { return nil }
            self = .variant(element: parts[1], index: index)
        default:
            return nil
        }
    }

    var key: String {
        switch self {
        case .control(let element, let slot): "element/\(element)/\(Self.slotNames[slot]!)"
        case .variant(let element, let index): "element/\(element)/variant/\(index)"
        case .dial(let id): "dial/\(id)"
        }
    }
}

extension Purpose {
    private static let names: [Purpose: String] = [.relax: "relax", .focus: "focus", .sleep: "sleep"]

    /// The Purpose's name in storage.
    var storedName: String { Self.names[self]! }

    /// Nil for a name that no Purpose has.
    init?(storedName: String) {
        guard let purpose = Self.names.first(where: { $0.value == storedName })?.key else { return nil }
        self = purpose
    }
}
