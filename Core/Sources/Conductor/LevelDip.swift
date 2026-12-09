/// A dip in an Element's level under each note of another Element: the level falls to `depth` at the note, holds for
/// `hold`, then rises toward 1 with `recovery` as time constant. A later note restarts the dip.
public struct LevelDip: Equatable, Sendable {
    /// The id of the Element whose notes dip this one.
    public var source: String
    /// The gain at the bottom, from 0 to 1.
    public var depth: Double
    /// Seconds.
    public var hold: Double
    /// Seconds.
    public var recovery: Double

    public init(source: String, depth: Double, hold: Double, recovery: Double) {
        self.source = source
        self.depth = depth
        self.hold = hold
        self.recovery = recovery
    }
}
