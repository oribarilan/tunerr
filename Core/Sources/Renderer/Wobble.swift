import Foundation

/// A slow swing of an Element's level, for tremolo: the gain `1 + depth × sin(2π × rate × t)`, with the rate in hertz
/// and t in seconds on the renderer's clock. A depth of 0 holds the gain at 1.
struct Wobble {
    var rate = 0.0
    var depth = 0.0

    func gain(at time: Double) -> Double {
        1 + depth * sin(2 * .pi * rate * time)
    }
}
