/// The player's panel: whether the controls show, rest or Tune is open. Times are seconds on a steady clock.
///
/// While the Scene plays with Tune and every menu closed, the controls rest after `restSeconds` without a touch and
/// the panel sinks to its Home height. The first touch after that only brings the controls back. A paused Scene never
/// rests.
public struct Panel: Equatable, Sendable {
    public enum Height: Sendable {
        /// At rest: the panel's Home height, with the controls hidden.
        case home
        /// Raised a little, with the play button on its crest, the Dials and the control bar.
        case controls
        /// Raised high, with the overall volume and the Element rows.
        case tune
    }

    public static let restSeconds = 4.0
    /// A drag on the panel's top edge longer than this, in points, completes the move to or from Tune.
    public static let completingDrag = 130.0
    /// A flick faster than this, in points per second, completes the move whatever its length.
    public static let flickSpeed = 600.0

    public private(set) var isTuning = false
    public private(set) var isResting = false
    private var lastTouch: Double

    public init(at time: Double) {
        lastTouch = time
    }

    public var height: Height {
        isTuning ? .tune : isResting ? .home : .controls
    }

    /// Counts every touch on the screen. Returns true when the touch woke the resting controls; that touch must then
    /// do nothing else.
    @discardableResult
    public mutating func touch(at time: Double) -> Bool {
        lastTouch = time
        guard isResting else { return false }
        isResting = false
        return true
    }

    /// Rests the controls when the Scene has played `restSeconds` untouched. `held` is true while something keeps the
    /// controls up, such as an open menu or the Remix Undo; the time without a touch counts from when it ends.
    public mutating func update(at time: Double, playing: Bool, held: Bool) {
        guard playing else {
            isResting = false
            return
        }
        if held || isTuning {
            lastTouch = time
        } else if time - lastTouch >= Self.restSeconds {
            isResting = true
        }
    }

    public mutating func setTuning(_ on: Bool, at time: Double) {
        isTuning = on
        isResting = false
        lastTouch = time
    }

    /// Ends a drag on the panel's top edge. `distance` and `velocity` are positive downward, in points and points per
    /// second. A drag up opens Tune and a drag down closes it when it is long enough or fast enough; a shorter drag
    /// springs back.
    public mutating func endDrag(distance: Double, velocity: Double, at time: Double) {
        let down = distance > Self.completingDrag || velocity > Self.flickSpeed
        let up = -distance > Self.completingDrag || -velocity > Self.flickSpeed
        if isTuning ? down : up {
            setTuning(!isTuning, at: time)
        } else {
            touch(at: time)
        }
    }
}
