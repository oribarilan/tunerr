import SwiftUI

/// A detail's paper shape, drawn once with the paper shadow of its layer. It is flattened while `artFlattens` is on,
/// so that a move or a turn only moves an image; the Mac menu's card only composites it. Its frame sits around the
/// anchor: see `frame(of:copies:)`. With more `copies`, the shape repeats one box width apart to the right, all the
/// rims under all the fills, so the copies meet without a seam.
struct DetailShape: View {
    var detail: ArtDetail
    var art: SceneArt
    var copies = 1

    /// The paper shadow of a piece on each layer, far to near: offset upward, blur radius and opacity.
    private static let shadows: [(y: Double, radius: Double, opacity: Double)] = [
        (-1, 0.75, 0.26), (-1.5, 1.25, 0.3), (-2, 2, 0.34),
    ]

    var body: some View {
        let frame = Self.frame(of: detail, copies: copies)
        let shadow = detail.cut ? (y: -4.0, radius: 3.5, opacity: 0.32) : Self.shadows[detail.layer]
        Canvas { context, _ in
            context.translateBy(x: -frame.minX, y: -frame.minY)
            context.scaleBy(x: detail.size, y: detail.size)
            let paths: [(ArtPart, Path)] = (0..<copies).flatMap { copy in
                detail.parts.map { ($0, $0.path.offsetBy(dx: Double(copy) * detail.bounds.width, dy: 0)) }
            }
            if detail.cut {
                // A cut shape keeps the same light paper rim that the land's ridge has.
                for (_, path) in paths {
                    context.stroke(
                        path, with: .color(LandLayer.rim), style: StrokeStyle(lineWidth: 2.4, lineJoin: .round))
                }
            }
            for (part, path) in paths {
                context.fill(path, with: .color(art.paint(part.paint).color), style: FillStyle(eoFill: part.evenOdd))
            }
        }
        .frame(width: frame.width, height: frame.height)
        .shadow(color: LandLayer.shadow.opacity(shadow.opacity / 0.32), radius: shadow.radius, y: shadow.y)
        .flattened()
        .opacity(art.sky.night > 0 && !detail.cut ? 0.9 : 1)
    }

    /// The extent of the detail's copies around its anchor, in points, with room for its shadow.
    static func frame(of detail: ArtDetail, copies: Int = 1) -> CGRect {
        let extent = detail.parts.reduce(detail.bounds) { $0.union($1.path.boundingRect) }
        let repeats = Double(copies - 1) * detail.bounds.width
        return CGRect(
            x: extent.minX * detail.size, y: extent.minY * detail.size, width: (extent.width + repeats) * detail.size,
            height: extent.height * detail.size
        ).insetBy(dx: -6, dy: -6)
    }
}

/// A detail's soft light, blended like light over its layer and under its shape.
struct DetailGlow: View {
    var detail: ArtDetail
    var art: SceneArt

    var body: some View {
        let frame = Self.frame(of: detail)
        Canvas { context, _ in
            context.translateBy(x: -frame.minX, y: -frame.minY)
            context.scaleBy(x: detail.size, y: detail.size)
            for glow in detail.glows {
                let (x, y, rx, ry) = (glow.at[0], glow.at[1], glow.at[2], glow.at[3])
                var ellipse = context
                ellipse.translateBy(x: x, y: y)
                ellipse.scaleBy(x: 1, y: ry / rx)
                let gradient = Gradient(
                    stops: glow.stops.map { .init(color: art.paint($0.color).color, location: $0.location) })
                ellipse.fill(
                    Path(ellipseIn: CGRect(x: -rx, y: -rx, width: rx * 2, height: rx * 2)),
                    with: .radialGradient(gradient, center: .zero, startRadius: 0, endRadius: rx))
            }
        }
        .frame(width: frame.width, height: frame.height)
        .blendMode(.screen)
        .allowsHitTesting(false)
    }

    /// The glows' extent around the anchor, in points.
    static func frame(of detail: ArtDetail) -> CGRect {
        let extent = detail.glows.reduce(CGRect.null) {
            $0.union(CGRect(x: $1.at[0] - $1.at[2], y: $1.at[1] - $1.at[3], width: $1.at[2] * 2, height: $1.at[3] * 2))
        }
        guard !extent.isNull else { return .zero }
        return CGRect(
            x: extent.minX * detail.size, y: extent.minY * detail.size, width: extent.width * detail.size,
            height: extent.height * detail.size)
    }
}

extension View {
    /// Places a view whose frame is `frame` around an anchor, so that the anchor lands on `point` of a top-leading
    /// container.
    func anchored(_ frame: CGRect, at point: CGPoint) -> some View {
        offset(x: point.x + frame.minX, y: point.y + frame.minY)
    }
}

/// A detail at its anchor, in the pose of the moment: its glow and its shape. The view's own origin is the anchor,
/// and it turns and stretches about it. A detail that moves redraws on a slow timeline; a still one draws once.
struct DetailView: View {
    var detail: ArtDetail
    var art: SceneArt
    var clock: DetailClock

    var body: some View {
        let now = Date.now.timeIntervalSinceReferenceDate
        if clock.animates(detail, at: now) {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                posed(at: context.date.timeIntervalSinceReferenceDate)
            }
        } else {
            posed(at: now)
        }
    }

    private func posed(at time: Double) -> some View {
        let pose = clock.pose(of: detail, at: time)
        return ZStack(alignment: .topLeading) {
            if detail.event == .flash {
                let light = DetailAnimation.thunder(
                    eventAge: clock.log.age(of: detail.element, at: time), sleep: clock.sleep, moving: clock.moving)
                ThunderGlow(detail: detail, art: art, light: light.far)
            }
            if !detail.glows.isEmpty {
                let frame = DetailGlow.frame(of: detail)
                DetailGlow(detail: detail, art: art).anchored(frame, at: .zero).opacity(min(1, pose.glow))
            }
            if !detail.parts.isEmpty { shape(scroll: pose.scroll, at: time) }
        }
        .frame(width: 0, height: 0, alignment: .topLeading)
        .scaleEffect(pose.scale, anchor: .topLeading)
        .rotationEffect(.degrees(pose.rotation), anchor: .topLeading)
        .offset(pose.offset)
        .opacity(pose.opacity)
    }

    /// The shape; a falling or rising field shows two copies one box apart, moved by `scroll` and kept to its box. A
    /// scrolling detail shows enough copies to cover the screen, moved by the land's travel at `time`.
    @ViewBuilder
    private func shape(scroll: Double, at time: Double) -> some View {
        let frame = DetailShape.frame(of: detail)
        let shape = DetailShape(detail: detail, art: art)
        switch detail.motion {
        case .scroll:
            let copies = clock.scrollCopies(of: detail)
            let first = Double(copies.lowerBound) * detail.bounds.width * detail.size
            let offset = clock.detailScroll(of: detail, detailScale: art.detailScale, at: time)
            DetailShape(detail: detail, art: art, copies: copies.count)
                .anchored(DetailShape.frame(of: detail, copies: copies.count), at: CGPoint(x: first - offset, y: 0))
        case .fall, .rise:
            let box = detail.bounds
            let height = box.height * detail.size
            // Rain falls toward the left: 0.26 back for each point down. Sparks rise straight up.
            let step =
                detail.motion == .fall
                ? CGSize(width: -0.26 * height, height: height) : CGSize(width: 0, height: -height)
            ZStack(alignment: .topLeading) {
                ForEach([scroll, scroll - 1], id: \.self) { k in
                    shape.anchored(frame, at: CGPoint(x: step.width * k, y: step.height * k))
                }
            }
            .frame(width: 0, height: 0, alignment: .topLeading)
            .mask(alignment: .topLeading) {
                let clip = CGRect(
                    x: box.minX * detail.size, y: box.minY * detail.size, width: box.width * detail.size, height: height
                )
                LinearGradient(
                    stops: detail.motion == .rise
                        ? [.init(color: .clear, location: 0), .init(color: .black, location: 0.5)]
                        : [.init(color: .black, location: 0), .init(color: .black, location: 1)],
                    startPoint: .top, endPoint: .bottom
                )
                .frame(width: clip.width, height: clip.height)
                .offset(x: clip.minX, y: clip.minY)
            }
        default:
            shape.anchored(frame, at: .zero)
        }
    }
}

/// Thunder's light over the far land: a wide soft glow in the colour of the sun or the moon, lightened.
struct ThunderGlow: View {
    var detail: ArtDetail
    var art: SceneArt
    /// From 0 to 1.
    var light: Double

    var body: some View {
        let rx = 50 * detail.size
        let ry = 38 * detail.size
        let color = art.sky.body.mixed(with: ArtColor(red: 1, green: 1, blue: 1), by: 0.6).color
        Ellipse()
            .fill(
                RadialGradient(
                    stops: [
                        .init(color: color.opacity(0.7 * light), location: 0),
                        .init(color: color.opacity(0.26 * light), location: 0.5),
                        .init(color: color.opacity(0), location: 1),
                    ], center: .center, startRadius: 0, endRadius: rx)
            )
            .scaleEffect(x: 1, y: ry / rx)
            .frame(width: rx * 2, height: rx * 2)
            .offset(x: -rx, y: 2 * detail.size - rx)
            .blendMode(.screen)
            .allowsHitTesting(false)
    }
}
