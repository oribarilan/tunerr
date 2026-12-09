import SwiftUI

/// The faint cone of a spotlight, from the light down to the top of the near layer at the middle of the screen, with a
/// pool of light on the stage. It is six bands, each narrower than the last; `spread` is the art's detail scale, so the
/// card's cone and pool are wider.
struct SpotlightCone: Equatable {
    var top: CGPoint
    var bottom: CGPoint
    var spread: Double

    /// The band sizes, from the widest band to the narrowest.
    private static let steps = (0..<6).map { 1 - Double($0) * 0.13 }

    /// Each band's half-width at the light.
    var topHalfWidths: [Double] { Self.steps.map { 9 + 7 * $0 } }
    /// Each band's half-width at the stage.
    var bottomHalfWidths: [Double] { Self.steps.map { 100 * $0 * spread } }
    /// The pool's radius before it is squashed to `poolSquash` of its height.
    var poolRadius: Double { 125 * spread }
    static let poolSquash = 0.13

    /// How much of the cone shows: all of it while the stage lies 180 pt or more below the light, and none once it
    /// comes within 60 pt, as when Tune lifts the panel above the light. So the cone never draws over the panel.
    var visibility: Double { min(1, max(0, (bottom.y - top.y - 60) / 120)) }

    /// The cone of a spotlit art on Home or in the lock screen image, where the light stands on Home's arc. The top
    /// moves with the far layer's share of `rise`, and the bottom with the near layer's. Nil for an art with no
    /// spotlight.
    static func home(art: SceneArt, size: CGSize, rise: Double, kindRowY: Double? = nil) -> SpotlightCone? {
        guard let near = spotlitNearRidge(art), let spotlight = art.settings?.backWall?.light else { return nil }
        let light = spotlight.centre(angle: art.sky.angle, arc: .home, in: size, kindRowY: kindRowY)
        let stage = PaperGeometry.landTop(screenHeight: size.height) + PaperGeometry.ridgeY(near, at: middle)
        return SpotlightCone(
            top: CGPoint(x: light.x, y: light.y - PaperGeometry.depthOffset(layer: 0, paging: rise)),
            bottom: CGPoint(x: size.width / 2, y: stage - PaperGeometry.depthOffset(layer: 2, paging: rise)),
            spread: art.detailScale)
    }

    /// The cone in the player or the card, where the light stays still on `arc` and the bottom follows the panel's
    /// crest. `crest` is the panel edge's distance from the top of the screen at `crestX`, a fraction of the width.
    static func player(
        art: SceneArt, size: CGSize, crest: Double, crestX: Double = 0.5, arc: PaperGeometry.Arc = .player
    ) -> SpotlightCone? {
        guard let near = spotlitNearRidge(art), let spotlight = art.settings?.backWall?.light else { return nil }
        let edge = { (x: Double) in PaperGeometry.ridgeY(near, at: x) }
        return SpotlightCone(
            top: spotlight.centre(
                angle: art.sky.angle, arc: arc, in: size, floor: art.sunFloor(screenHeight: size.height)),
            bottom: CGPoint(
                x: size.width / 2, y: crest + edge(middle) - edge(SceneArtSettings.phone.width * crestX)),
            spread: art.detailScale)
    }

    private static let middle = SceneArtSettings.phone.width / 2

    private static func spotlitNearRidge(_ art: SceneArt) -> [CGPoint]? {
        guard let settings = art.settings, settings.backWall?.light.kind == .spotlight else { return nil }
        return settings.ridges[2]
    }
}

/// Draws a spotlight's cone over the land, the panel and the details, on a screen of `size`. It blends as light.
struct SpotlightConeView: View {
    var cone: SpotlightCone
    var art: SceneArt
    var size: CGSize

    var body: some View {
        if let light = art.settings?.backWall?.light, let strength = light.cone?[art.purpose] {
            let color = light.color[art.purpose]
            // From the light to the stage: the bands fill the screen's frame, so the ends are fractions of its height.
            let fade = LinearGradient(
                colors: [color.opacity(0.06 * strength).color, color.opacity(0.025 * strength).color],
                startPoint: UnitPoint(x: 0.5, y: cone.top.y / size.height),
                endPoint: UnitPoint(x: 0.5, y: cone.bottom.y / size.height))
            ZStack(alignment: .topLeading) {
                ForEach(0..<cone.topHalfWidths.count, id: \.self) { band in
                    ConeBand(
                        top: cone.top, bottom: cone.bottom, topHalfWidth: cone.topHalfWidths[band],
                        bottomHalfWidth: cone.bottomHalfWidths[band]
                    )
                    .fill(fade)
                }
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [color.opacity(0.32 * strength).color, color.opacity(0).color], center: .center,
                            startRadius: 0, endRadius: cone.poolRadius)
                    )
                    .frame(width: cone.poolRadius * 2, height: cone.poolRadius * 2)
                    .scaleEffect(x: 1, y: SpotlightCone.poolSquash)
                    .position(cone.bottom)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .opacity(cone.visibility)
            .blendMode(.screen)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// One band of the cone: a trapezoid from the light to the stage. Its ends animate, so the cone stretches with the
/// panel.
private struct ConeBand: Shape {
    var top: CGPoint
    var bottom: CGPoint
    var topHalfWidth: Double
    var bottomHalfWidth: Double

    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>> {
        get { AnimatablePair(AnimatablePair(top.x, top.y), AnimatablePair(bottom.x, bottom.y)) }
        set {
            top = CGPoint(x: newValue.first.first, y: newValue.first.second)
            bottom = CGPoint(x: newValue.second.first, y: newValue.second.second)
        }
    }

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: top.x - topHalfWidth, y: top.y))
            path.addLine(to: CGPoint(x: top.x + topHalfWidth, y: top.y))
            path.addLine(to: CGPoint(x: bottom.x + bottomHalfWidth, y: bottom.y))
            path.addLine(to: CGPoint(x: bottom.x - bottomHalfWidth, y: bottom.y))
            path.closeSubpath()
        }
    }
}
