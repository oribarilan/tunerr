import CoreGraphics

/// A far wall's window fits around the words over the art: its top stays below the words, and the sun or the moon
/// stays inside it.
extension SceneArt {
    /// The space from the words' lowest point down to the window's top, in screen points.
    static let windowGap = 8.0
    /// The space from the window's top down to the top of the sun or the moon.
    static let sunInWindow = 4.0
    /// The least height of the window, from its top to its lower edge, in land box points.
    static let leastWindow = 100.0

    /// The top of the far wall's window, in land box points, on a screen of `screenHeight`: the Scene file's top, or
    /// lower so that it stays `windowGap` below `wordsBottom`. Nil when the far layer has no window.
    func windowTop(screenHeight: Double) -> Double? {
        guard let window = settings?.window else { return nil }
        guard let wordsBottom else { return window.top }
        let below = wordsBottom + Self.windowGap - PaperGeometry.landTop(screenHeight: screenHeight)
        return min(max(window.top, below), window.bottom - Self.leastWindow)
    }

    /// A land layer's ridge, with the far wall's window top at `windowTop(screenHeight:)`.
    func ridge(_ layer: Int, screenHeight: Double) -> [CGPoint]? {
        guard let ridges = settings?.ridges else { return nil }
        guard layer == 0, let window = settings?.window, let top = windowTop(screenHeight: screenHeight),
            top != window.top
        else { return ridges[layer] }
        return ridges[0].map { $0.y == window.top ? CGPoint(x: $0.x, y: top) : $0 }
    }

    /// The highest screen y of the sun's or the moon's middle, so its disc stays inside the window, or `windowGap`
    /// below `wordsBottom` where there is no window. Nil with neither.
    func sunFloor(screenHeight: Double) -> Double? {
        if let top = windowTop(screenHeight: screenHeight) {
            return PaperGeometry.landTop(screenHeight: screenHeight) + top + PaperSky.sunRadius + Self.sunInWindow
        }
        return wordsBottom.map { $0 + Self.windowGap + PaperSky.sunRadius }
    }
}

extension SceneArtSettings {
    /// The far wall's window in land box points: its top and its lower edge. Nil when the far layer has no wall.
    var window: (top: Double, bottom: Double)? { ridges.first.flatMap(Self.window(of:)) }

    /// The window of a far ridge in land box points: its top and its lower edge. Nil when the ridge is no wall: the
    /// window's top must stand above the land box, and the wall beside it higher still.
    nonisolated static func window(of ridge: [CGPoint]) -> (top: Double, bottom: Double)? {
        // The window's corners lie inside the screen's width; the wall's own corners lie outside it.
        let isInside = { (point: CGPoint) in point.x > 0 && point.x < phone.width }
        let inside = ridge.filter(isInside).map { Double($0.y) }
        let wallTop = ridge.filter { !isInside($0) }.map { Double($0.y) }.min()
        guard let top = inside.min(), let bottom = inside.max(), top < 0, let wallTop, wallTop < top else { return nil }
        return (top, bottom)
    }
}
