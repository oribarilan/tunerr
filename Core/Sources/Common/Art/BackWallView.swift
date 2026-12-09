import SwiftUI

/// The back wall of a room with no window, in place of the sky: the sky's gradient in the back wall's colours, with the
/// room light where the sun or the moon would stand. It draws no stars, no sun and no moon. With `above`, it reaches
/// that far above the top of its frame in its top colour, as on Home, where it moves down with its page.
struct BackWallView: View, Equatable {
    /// The top, middle and low colours.
    var colors: [ArtColor]
    var light: RoomLightDrawing
    var angle: Double
    var arc: PaperGeometry.Arc
    /// On Home, the kind row's middle in screen points: the light stays below the row.
    var kindRowY: Double?
    /// The highest screen y of the light's middle, as `SceneArt.sunFloor(screenHeight:)` gives it.
    var floor: Double?
    var above = 0.0

    /// Takes plain values from the art, so the wall draws again only when they change, not on each frame of paging.
    init(
        art: SceneArt, wall: ArtBackWall, arc: PaperGeometry.Arc, kindRowY: Double? = nil, floor: Double? = nil,
        above: Double = 0
    ) {
        colors = art.backWallColors(wall)
        light = RoomLightDrawing(light: wall.light, purpose: art.purpose, paper: art.paper(2))
        angle = art.sky.angle
        self.arc = arc
        self.kindRowY = kindRowY
        self.floor = floor
        self.above = above
    }

    /// On Home, the land box y of the back wall's top: high enough that the wall covers the screen while its page
    /// comes in from below (design.md, Implementation notes).
    nonisolated static let homeTop = -760.0

    /// How far the wall must reach above the top of a Home screen of this height to start at `homeTop`.
    nonisolated static func homeAbove(screenHeight: Double) -> Double {
        max(0, -(PaperGeometry.landTop(screenHeight: screenHeight) + homeTop))
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let colors = colors.map(\.color)
            let centre = light.light.centre(angle: angle, arc: arc, in: size, kindRowY: kindRowY, floor: floor)
            Canvas { context, _ in
                context.translateBy(x: 0, y: above)
                context.fill(Path(CGRect(x: 0, y: -above, width: size.width, height: above)), with: .color(colors[0]))
                context.fill(
                    Path(CGRect(origin: .zero, size: size)),
                    with: .linearGradient(
                        Gradient(stops: [
                            .init(color: colors[0], location: 0), .init(color: colors[1], location: 0.52),
                            .init(color: colors[2], location: 0.74),
                        ]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                light.draw(in: &context, at: centre)
            }
            .frame(width: size.width, height: size.height + above)
            .offset(y: -above)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The room light of a back wall, drawn around its centre with the shapes of the Indoor Art page. Its sizes do not
/// grow with the card's detail scale, and its colours do not dim in dark mode.
struct RoomLightDrawing: Equatable {
    var light: RoomLight
    var purpose: Purpose
    /// The near paper, which a wall lamp's shade and plate are cut from.
    var paper: ArtColor

    private static let white = ArtColor(red: 1, green: 1, blue: 1)
    private static let black = ArtColor(red: 0, green: 0, blue: 0)
    private static let shade = try! PathData.path("M-22 8 Q-20 -16 0 -16 Q20 -16 22 8 Z")
    private static let shadeShadow = Color(.sRGB, red: 45 / 255, green: 28 / 255, blue: 12 / 255, opacity: 0.3)

    private var color: ArtColor { light.color[purpose] }
    private var strength: Double { light.strength[purpose] }

    /// Draws the light around `centre`.
    func draw(in context: inout GraphicsContext, at centre: CGPoint) {
        switch light.kind {
        case .spotlight: drawSpotlight(in: &context, at: centre)
        case .wallLamp: drawWallLamp(in: &context, at: centre)
        }
    }

    /// The wall lamp's plate on the back wall, from the shade's centre: on the right of the shade, above its top.
    static let plate = CGRect(x: 20, y: -30, width: 6, height: 12)
    /// The lit rim under the shade, from the shade's centre.
    private static let bulb = CGRect(x: -21, y: 8 - 21 * 0.17, width: 42, height: 42 * 0.17)

    /// The space that a wall lamp's plate, arm, shade and bulb take around `centre`, without the glow.
    static func wallLampBounds(at centre: CGPoint) -> CGRect {
        shade.boundingRect.union(plate).union(bulb).offsetBy(dx: centre.x, dy: centre.y)
    }

    private func drawSpotlight(in context: inout GraphicsContext, at centre: CGPoint) {
        glow(in: &context, at: centre, radius: 150, stops: [(0, 0.3), (1, 0)])
        glow(in: &context, at: centre, radius: 36, stops: [(0, 0.75), (0.4, 0.55), (1, 0)])
        context.fill(
            Self.circle(at: centre, radius: 13),
            with: .color(color.mixed(with: Self.white, by: 0.45).opacity(0.95 * strength).color))
    }

    private func drawWallLamp(in context: inout GraphicsContext, at centre: CGPoint) {
        let below = CGPoint(x: centre.x, y: centre.y + 10)
        glow(in: &context, at: below, radius: 200, stops: [(0, 0.36), (1, 0)])
        // The arm runs from the plate's middle, curves left and comes down onto the top of the shade.
        let plate = Self.plate.offsetBy(dx: centre.x, dy: centre.y)
        var arm = Path()
        arm.move(to: CGPoint(x: plate.minX, y: plate.midY))
        arm.addQuadCurve(
            to: CGPoint(x: centre.x + 2, y: centre.y - 15), control: CGPoint(x: centre.x + 4, y: plate.midY))
        context.stroke(
            arm, with: .color(paper.mixed(with: Self.black, by: 0.2).color),
            style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        let platePath = Path(roundedRect: plate, cornerRadius: 1.5)
        context.fill(platePath, with: .color(paper.color))
        context.stroke(platePath, with: .color(LandLayer.rim), lineWidth: 1)
        let shade = Self.shade.offsetBy(dx: centre.x, dy: centre.y)
        context.drawLayer { layer in
            layer.addFilter(.shadow(color: Self.shadeShadow, radius: 1.25, x: 0, y: -1.5))
            layer.fill(shade, with: .color(paper.color))
        }
        context.stroke(shade, with: .color(LandLayer.rim), lineWidth: 1.2)
        glow(in: &context, at: below, radius: 60, stops: [(0, 0.6), (1, 0)])
        context.fill(
            Path(ellipseIn: Self.bulb.offsetBy(dx: centre.x, dy: centre.y)),
            with: .color(color.mixed(with: Self.white, by: 0.5).opacity(0.95 * strength).color))
    }

    /// A round radial glow in the light's colour. Each stop is a location and an opacity before `strength`.
    private func glow(
        in context: inout GraphicsContext, at centre: CGPoint, radius: Double, stops: [(Double, Double)]
    ) {
        let gradient = Gradient(
            stops: stops.map { .init(color: color.opacity($0.1 * strength).color, location: $0.0) })
        context.fill(
            Self.circle(at: centre, radius: radius),
            with: .radialGradient(gradient, center: centre, startRadius: 0, endRadius: radius))
    }

    private static func circle(at centre: CGPoint, radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
    }
}
