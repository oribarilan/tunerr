import SwiftUI

/// A value that springs toward its target, stepped once per frame. A drag can grab it in mid flight, and a release
/// hands its speed on. The values come from the native spike in `prototypes/horizon-swiftui/`.
public struct HomeSpring: Sendable {
    public internal(set) var value: Double
    var target: Double
    /// Where the last animation started, to tell an overshoot from the approach.
    private var origin = 0.0
    /// In units per second.
    var velocity = 0.0
    public private(set) var moving = false
    var spring = Spring(response: 0.45, dampingRatio: 0.88)

    init(_ value: Double = 0) {
        self.value = value
        target = value
    }

    /// Puts the value at `value`, still.
    mutating func set(_ value: Double) {
        self.value = value
        target = value
        velocity = 0
        moving = false
    }

    /// Stops the spring where it is, so that a drag can take the value over.
    mutating func grab() {
        moving = false
        target = value
    }

    /// The value, or the target while the spring swings past it. Home draws pages from this, so an overshoot never
    /// brings the page after the target on screen.
    public var shownValue: Double {
        moving && (value - target) * (origin - target) < 0 ? target : value
    }

    mutating func animate(to target: Double, spring: Spring, velocity: Double? = nil) {
        origin = value
        self.target = target
        self.spring = spring
        if let velocity { self.velocity = velocity }
        moving = true
    }

    /// Moves the spring on by `seconds`. Returns true when it came to rest in this step.
    mutating func step(_ seconds: Double) -> Bool {
        guard moving else { return false }
        spring.update(value: &value, velocity: &velocity, target: target, deltaTime: seconds)
        guard abs(value - target) < 4e-4, abs(velocity) < 4e-3 else { return false }
        set(target)
        return true
    }
}
