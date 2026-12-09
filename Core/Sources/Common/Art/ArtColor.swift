import Conductor
import SwiftUI

/// A colour of the Paper glow art, with its opacity. Scene files write it as `#rrggbb` or `#rrggbbaa`.
struct ArtColor: Equatable, Sendable, Decodable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha = 1.0

    init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    init?(hex: String) {
        let digits = hex.dropFirst()
        guard hex.first == "#", digits.count == 6 || digits.count == 8, let value = UInt32(digits, radix: 16) else {
            return nil
        }
        let rgb = digits.count == 8 ? value >> 8 : value
        self.init(
            red: Double(rgb >> 16 & 0xFF) / 255, green: Double(rgb >> 8 & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255,
            alpha: digits.count == 8 ? Double(value & 0xFF) / 255 : 1)
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let colour = ArtColor(hex: text) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a colour: \(text)")
        }
        self = colour
    }

    var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha) }

    /// This colour moved toward `other` by `amount`, as CSS `color-mix` in sRGB does. The opacity stays.
    func mixed(with other: ArtColor, by amount: Double) -> ArtColor {
        ArtColor(
            red: red + (other.red - red) * amount, green: green + (other.green - green) * amount,
            blue: blue + (other.blue - blue) * amount, alpha: alpha)
    }

    /// This colour moved toward black by `amount` above 0, or toward white by `-amount` below 0. The hue stays.
    func toned(_ amount: Double) -> ArtColor {
        mixed(
            with: amount >= 0 ? ArtColor(red: 0, green: 0, blue: 0) : ArtColor(red: 1, green: 1, blue: 1),
            by: abs(amount))
    }

    func opacity(_ factor: Double) -> ArtColor {
        ArtColor(red: red, green: green, blue: blue, alpha: alpha * factor)
    }

    /// The night dim of the paper: CSS `saturate(0.75)` and then `brightness(0.7)`.
    var dimmed: ArtColor {
        let s = 0.75
        let r = (0.213 + 0.787 * s) * red + (0.715 - 0.715 * s) * green + (0.072 - 0.072 * s) * blue
        let g = (0.213 - 0.213 * s) * red + (0.715 + 0.285 * s) * green + (0.072 - 0.072 * s) * blue
        let b = (0.213 - 0.213 * s) * red + (0.715 - 0.715 * s) * green + (0.072 + 0.928 * s) * blue
        return ArtColor(
            red: min(1, r * 0.7), green: min(1, g * 0.7), blue: min(1, b * 0.7), alpha: alpha)
    }

    /// The relative luminance, from 0 for black to 1 for white.
    var luminance: Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}

/// One value for each Purpose. A Scene file writes one value when the three are the same, else an array in the order
/// Relax, Focus, Sleep.
struct PerPurpose<Value: Decodable & Sendable & Equatable>: Decodable, Sendable, Equatable {
    var relax: Value
    var focus: Value
    var sleep: Value

    init(relax: Value, focus: Value, sleep: Value) {
        self.relax = relax
        self.focus = focus
        self.sleep = sleep
    }

    init(_ value: Value) {
        self.init(relax: value, focus: value, sleep: value)
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Value.self) {
            self.init(value)
            return
        }
        let values = try container.decode([Value].self)
        guard values.count == 3 else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "One value or three")
        }
        self.init(relax: values[0], focus: values[1], sleep: values[2])
    }

    subscript(purpose: Purpose) -> Value {
        switch purpose {
        case .relax: relax
        case .focus: focus
        case .sleep: sleep
        }
    }
}

/// One value for each Purpose in each look. A Scene file writes one `PerPurpose` for both looks, or
/// `{"light": ..., "dark": ...}`. Sleep is always night, so it takes the Sleep value of `light`; the file gives `dark`
/// the same Sleep value.
struct PerLook<Value: Decodable & Sendable & Equatable>: Decodable, Sendable, Equatable {
    var light: PerPurpose<Value>
    var dark: PerPurpose<Value>

    init(light: PerPurpose<Value>, dark: PerPurpose<Value>) {
        self.light = light
        self.dark = dark
    }

    init(_ both: PerPurpose<Value>) {
        self.init(light: both, dark: both)
    }

    private enum CodingKeys: CodingKey {
        case light, dark
    }

    init(from decoder: any Decoder) throws {
        if let both = try? PerPurpose<Value>(from: decoder) {
            self.init(both)
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            light: try container.decode(PerPurpose<Value>.self, forKey: .light),
            dark: try container.decode(PerPurpose<Value>.self, forKey: .dark))
    }

    subscript(purpose: Purpose, look: PlayerLook) -> Value {
        look == .dark ? dark[purpose] : light[purpose]
    }
}
