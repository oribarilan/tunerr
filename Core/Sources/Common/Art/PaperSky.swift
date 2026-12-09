import SwiftUI

/// The Purpose sky: the gradient, the stars at night and the glowing sun or moon on its arc.
struct PaperSky: View {
    var sky: PurposeSky
    var arc: PaperGeometry.Arc
    /// From 0 to 1: how far thunder brightens the far sky.
    var flash = 0.0
    /// On Home, the kind row's middle in screen points: the sun or the moon stays below the row. Nil keeps the arc.
    var kindRowY: Double?
    /// The highest screen y of the sun's or the moon's middle, as `SceneArt.sunFloor(screenHeight:)` gives it: inside a
    /// window, or below the words. Nil keeps the arc.
    var floor: Double?

    /// The radius of the sun's or the moon's disc.
    static let sunRadius = 37.0

    /// Where the stars stand, as fractions of the screen width and of the top 60% of the screen, and their radii.
    private static let stars: [(x: Double, y: Double, radius: Double)] = [
        (0.12, 0.20, 1.2), (0.28, 0.44, 1), (0.47, 0.12, 1.4), (0.63, 0.33, 1), (0.81, 0.18, 1.2), (0.90, 0.46, 1),
        (0.08, 0.52, 1), (0.37, 0.28, 1.3), (0.72, 0.08, 1), (0.55, 0.50, 1),
    ]

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let c = sky.colors.map(\.color)
            ZStack(alignment: .topLeading) {
                LinearGradient(
                    stops: [
                        .init(color: c[0], location: 0), .init(color: c[1], location: 0.52),
                        .init(color: c[2], location: 0.74),
                    ],
                    startPoint: .top, endPoint: .bottom)
                if sky.night > 0 {
                    Canvas { context, canvas in
                        for star in Self.stars {
                            let r = star.radius
                            let rect = CGRect(
                                x: star.x * canvas.width - r, y: star.y * canvas.height * 0.6 - r, width: r * 2,
                                height: r * 2)
                            context.fill(Path(ellipseIn: rect), with: .color(sky.ink.color))
                        }
                    }
                    .opacity(sky.night * 0.8)
                }
                sun.position(
                    PaperGeometry.skyBodyCentre(angle: sky.angle, arc: arc, in: size, kindRowY: kindRowY, floor: floor))
                if flash > 0 {
                    // Thunder lights the sky above the far land, strongest low down.
                    LinearGradient(
                        colors: [.clear, sky.body.mixed(with: ArtColor(red: 1, green: 1, blue: 1), by: 0.6).color],
                        startPoint: .top, endPoint: .bottom
                    )
                    .frame(height: PaperGeometry.landTop(screenHeight: size.height) + 140)
                    .opacity(flash * 0.55)
                    .blendMode(.screen)
                }
            }
        }
        .accessibilityHidden(true)
    }

    /// The disc with its soft glow. At night only a crescent of the disc shows, and its close glow follows the
    /// crescent, so the dark part melts into the sky; the wide, faint halo stays round, as the sky's own glow around a
    /// moon.
    private var sun: some View {
        let body = sky.body.color
        let night = sky.night
        let disc = 2 * Self.sunRadius
        let crescent = Circle().subtracting(Circle().offset(x: 22, y: -10))
        return ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [body.opacity(0.42 - night * 0.3), .clear], center: .center, startRadius: 0,
                        endRadius: 260)
                )
                .frame(width: 520, height: 520)
                .opacity(sky.glow)
            Circle()
                .fill(
                    RadialGradient(
                        stops: [
                            .init(color: body.opacity(0.85), location: Self.sunRadius / 80),
                            .init(color: body.opacity(0.45), location: 45.0 / 80),
                            .init(color: body.opacity(0), location: 1),
                        ], center: .center, startRadius: 0, endRadius: 80)
                )
                .frame(width: 160, height: 160)
                .opacity((1 - night) * sky.glow)
            crescent.fill(body.opacity(0.7))
                .frame(width: disc, height: disc)
                .blur(radius: 16)
                .opacity(night)
            Circle().fill(body).frame(width: disc, height: disc).opacity(1 - night)
            crescent.fill(body).frame(width: disc, height: disc).opacity(night)
        }
        .frame(width: 520, height: 520)
    }
}
