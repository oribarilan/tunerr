import Testing

@testable import Common

typealias Wall = ListenLayout.PageWall

/// Two pages between rest positions: the upper page at `-t` and the lower page at `1 - t`.
private func pair(_ t: Double, _ upper: Wall, _ lower: Wall) -> (
    upper: (opacity: Double, onTop: Bool), lower: (opacity: Double, onTop: Bool)
) {
    (
        ListenLayout.pageLook(offset: -t, wall: upper, aboveWall: .none, reduceMotion: false),
        ListenLayout.pageLook(offset: 1 - t, wall: lower, aboveWall: upper, reduceMotion: false)
    )
}

/// The steps strictly between two rest positions. At a rest position the pages take their new roles, while the page
/// that goes is already gone.
private let steps = stride(from: 0.01, to: 1.0, by: 0.01).map { $0 }

private let pairsWithAWall: [(Wall, Wall)] = [
    (.none, .window), (.none, .solid), (.window, .none), (.window, .window), (.window, .solid), (.solid, .none),
    (.solid, .window), (.solid, .solid),
]

/// A page change never pops: as the lower page comes in it is hidden, or covered by an opaque solid wall above it, and
/// as the upper page goes it has faded. Between, both looks change by small steps and the stacking stays the same.
@Test(arguments: pairsWithAWall)
func aPageChangeWithAWallPageHasNoPop(_ walls: (upper: Wall, lower: Wall)) {
    let start = pair(0.001, walls.upper, walls.lower)
    #expect(start.lower.opacity < 0.01 || (walls.upper == .solid && start.upper.onTop && start.upper.opacity > 0.99))
    #expect(pair(0.999, walls.upper, walls.lower).upper.opacity == 0)
    for (a, b) in zip(steps, steps.dropFirst()) {
        let (x, y) = (pair(a, walls.upper, walls.lower), pair(b, walls.upper, walls.lower))
        #expect(abs(x.upper.opacity - y.upper.opacity) <= 0.05 && abs(x.lower.opacity - y.lower.opacity) <= 0.05)
        #expect(x.upper.onTop == y.upper.onTop && x.lower.onTop == y.lower.onTop)
    }
}

/// Under a solid wall the lower page stays opaque, so the shared sky never shows between the two pages.
@Test(arguments: [Wall.none, .window, .solid])
func underASolidWallTheSkyNeverShows(_ lower: Wall) {
    for t in steps {
        let look = pair(t, .solid, lower)

        #expect(look.upper.onTop && !look.lower.onTop && look.lower.opacity == 1)
    }
}

/// Under a page with no wall, or under a window, a page with a wall fades in over its first half page.
@Test func aWallPageFadesInOverTheSky() {
    #expect(pair(0.25, .none, .solid).lower.opacity <= 0.5)
    #expect(pair(0.25, .window, .window).lower.opacity <= 0.5)
    #expect(pair(0.5, .none, .window).lower.opacity == 1)
}
