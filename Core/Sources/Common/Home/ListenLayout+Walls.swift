import CoreGraphics

/// How Home stacks and fades two pages while the stream moves, when a page has a wall: a page with a wall would cover
/// the other page, or the sky, at once.
extension ListenLayout {
    /// The wall of a page's art.
    public enum PageWall: Sendable {
        case none
        /// A far wall with a window, through which the sky shows.
        case window
        /// A back wall that covers the whole screen above the land.
        case solid
    }

    /// The look of the page at `offset` pages below the current one, whose art has `wall`, below a page whose art has
    /// `aboveWall`.
    ///
    /// - A page with a wall that leaves upward stays on top and fades as before, so the page below shows through it.
    /// - Under a solid wall, the page below is opaque: the wall covers it until it fades, and no sky shows between.
    /// - Under a window, or under a page with no wall, a page with a wall fades in over its first half page, so it
    ///   comes over the sky smoothly.
    ///
    /// With Reduce Motion each page fades in place, as before.
    public static func pageLook(
        offset: Double, wall: PageWall, aboveWall: PageWall, reduceMotion: Bool
    ) -> (opacity: Double, onTop: Bool) {
        let opacity = landOpacity(offset: offset, reduceMotion: reduceMotion)
        if reduceMotion { return (opacity, false) }
        if offset <= 0 { return (opacity, wall != .none) }
        if aboveWall == .solid { return (1, false) }
        if wall != .none || aboveWall == .window { return (min(opacity, max(0, (1 - offset) * 2)), false) }
        return (opacity, false)
    }
}
