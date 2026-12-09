/// A value that moves in a straight line to a target over a set time, on the renderer's clock.
struct Ramp {
    private var from: Double
    private var to: Double
    private var start = 0.0
    private var duration = 0.0

    init(_ value: Double) {
        from = value
        to = value
    }

    /// Before the move starts the value is where the move starts from.
    func value(at time: Double) -> Double {
        if time >= start + duration { return to }
        if time <= start { return from }
        return from + (to - from) * (time - start) / duration
    }

    /// Starts a new move at `time`, which can be later than now, from the value at that time. A duration of 0 jumps
    /// to the target.
    mutating func move(to target: Double, at time: Double, over seconds: Double) {
        from = value(at: time)
        to = target
        start = time
        duration = seconds
    }
}
