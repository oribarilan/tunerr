import CoreGraphics
import Observation
import SwiftUI

/// How far the player over Home is open, from 0 (shrunk into its source on Home) to 1 (full screen). Opening and
/// closing are springs; a drag down follows the finger and a release past `closeDistance` or a flick closes. The
/// values come from the native spike in `prototypes/horizon-swiftui/`.
@MainActor @Observable
public final class PlayerTransition {
    /// A release past this many points closes the player.
    public static let closeDistance = 130.0
    /// A release faster than this, in points per second downward, closes the player.
    public static let closeFlick = 600.0
    /// A drag of this many points closes the player all the way.
    static let travel = 720.0
    /// Below this progress the player fades, so it is out of sight when it lands on its source.
    public static let fadeStart = 0.25
    /// The close aims this far below 0 and ends when it reaches 0, so it lands at speed and does not wait for the
    /// spring's slow last percent.
    static let closeAim = 0.01
    /// The frames that a close holds the player at 0 before it removes it.
    static let landingHold = 3

    /// Whether the player shows at all: from the start of opening to the end of closing.
    public private(set) var isPresented = false
    public private(set) var isClosing = false
    /// Where the player grows from and shrinks into, in screen points: a page's land or a tile.
    public private(set) var source: CGRect?
    /// Where the Scene name stood on Home, in screen points.
    public private(set) var titleSource: CGRect?
    /// With Reduce Motion the player fades in and out instead of growing.
    public var reduceMotion = false
    /// Asks the app for screen frames. The app calls `tick` on each one until it returns false.
    @ObservationIgnored public var requestFrames: @MainActor () -> Void = {}

    private var spring = HomeSpring()
    @ObservationIgnored private var onRest: (() -> Void)?
    /// The frames left that the close holds the player at 0.
    @ObservationIgnored private var holdFrames = 0

    public init() {}

    /// How far the player is open, from 0 to 1. The close's spring aims below 0, and the player shows it at 0.
    public var progress: Double { min(max(spring.value, 0), 1) }

    /// Whether the player draws its own copy of the Scene name between Home and its place in the player: with a place
    /// on Home to fly from, without Reduce Motion, until it lands. The player hides its name meanwhile.
    public var titleFlies: Bool { isPresented && !reduceMotion && titleSource != nil && progress < 0.999 }

    /// Whether the flying name has left its place on Home, so Home hides its own copy. At 0 the two copies lie on each
    /// other, and both show.
    public var titleLeftHome: Bool { titleFlies && progress > 0 }

    /// The player's opacity: it fades in the first part of opening and the last part of closing. With Reduce Motion
    /// it fades through the whole transition.
    public var opacity: Double { reduceMotion ? progress : min(1, progress / Self.fadeStart) }

    /// Opens the player from `source`, with the Scene name flying from `title`.
    public func open(from source: CGRect?, title: CGRect?) {
        self.source = source
        titleSource = title
        isPresented = true
        isClosing = false
        holdFrames = 0
        spring.set(0)
        animate(to: 1, spring: Spring(response: 0.55, dampingRatio: 0.84))
    }

    /// Shrinks the player back into its source, then removes it. `velocity` is in points per second downward.
    public func close(velocity: Double = 0) {
        guard isPresented, !isClosing else { return }
        isClosing = true
        animate(
            to: -Self.closeAim, spring: Spring(response: 0.48, dampingRatio: 0.9), velocity: -velocity / Self.travel
        ) {
            [weak self] in
            self?.isPresented = false
            self?.isClosing = false
        }
    }

    /// A drag down on the player moved `distance` points: the player follows the finger.
    public func dragChanged(_ distance: Double) {
        guard isPresented, !isClosing else { return }
        spring.grab()
        onRest = nil
        spring.value = min(max(1 - max(0, distance) / Self.travel, 0), 1)
    }

    /// The drag ended: past the distance or with a flick the player closes, otherwise it springs back open.
    public func dragEnded(_ distance: Double, velocity: Double) {
        guard isPresented, !isClosing else { return }
        if distance > Self.closeDistance || velocity > Self.closeFlick {
            close(velocity: velocity)
        } else {
            animate(to: 1, spring: Spring(response: 0.45, dampingRatio: 0.86))
        }
    }

    /// Moves the spring on by `seconds`. Returns false when it rests.
    @discardableResult
    public func tick(_ seconds: Double) -> Bool {
        if holdFrames > 0 {
            holdFrames -= 1
            guard holdFrames == 0 else { return true }
            rest()
            return false
        }
        let rested = spring.step(seconds)
        if isClosing, spring.value <= 0 {
            // In the simulator, Home's own Scene name showed one frame after the player went. So the player stays at 0
            // for a few frames, out of sight and with its name on Home's, and the names overlap instead of leaving a
            // frame with no name.
            spring.set(0)
            holdFrames = Self.landingHold
            return true
        }
        if rested { rest() }
        return spring.moving
    }

    private func rest() {
        let rest = onRest
        onRest = nil
        rest?()
    }

    private func animate(to target: Double, spring: Spring, velocity: Double? = nil, then rest: (() -> Void)? = nil) {
        self.spring.animate(
            to: target, spring: reduceMotion ? Spring(response: 0.3, dampingRatio: 1) : spring,
            velocity: reduceMotion ? 0 : velocity)
        onRest = rest
        requestFrames()
    }
}
