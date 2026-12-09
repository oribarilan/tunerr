import Conductor
import SwiftUI

/// One land layer as cut paper: a ridge across the screen, filled down to the bottom of the land box and `depth`
/// below it. With `open`, only the ridge line, for the paper's light cut edge. With more `copies`, the ridge repeats
/// side by side across the shape, for a land that scrolls.
struct RidgeShape: Shape {
    /// Points in land box points. The shape scales x to its width and keeps y.
    var ridge: [CGPoint]
    var open = false
    var depth = LandLayer.depth
    var copies = 1
    /// The land box y at the top of the shape's frame.
    var top = 0.0

    func path(in rect: CGRect) -> Path {
        let tile = rect.width / Double(copies)
        let scale = tile / SceneArtSettings.phone.width
        let bottom = SceneArtSettings.landHeight + depth
        let points = (0..<copies).flatMap { copy in
            ridge.map { CGPoint(x: $0.x * scale + Double(copy) * tile, y: $0.y) }
        }
        var path = Path()
        guard let first = points.first else { return path }
        if open {
            path.move(to: first)
        } else {
            path.move(to: CGPoint(x: 0, y: bottom))
            path.addLine(to: first)
        }
        for point in points.dropFirst() { path.addLine(to: point) }
        if !open {
            path.addLine(to: CGPoint(x: rect.width, y: bottom))
            path.closeSubpath()
        }
        return path.offsetBy(dx: rect.minX, dy: rect.minY - top)
    }
}

/// A land layer drawn once with its paper shadow: the fill, the light cut edge and the soft shadow cast upward onto
/// the layer behind. It is flattened while `artFlattens` is on, so moving it only moves an image; the Mac menu's card
/// only composites it.
struct LandLayer: View {
    var ridge: [CGPoint]
    var paper: ArtColor
    var copies = 1

    /// The land drawn below the land box, so that the layer still covers the bottom when it moves up a little.
    nonisolated static let depth = 60.0
    nonisolated static let rim = Color(.sRGB, red: 1, green: 250 / 255, blue: 240 / 255, opacity: 0.38)
    nonisolated static let shadow = Color(.sRGB, red: 45 / 255, green: 28 / 255, blue: 12 / 255, opacity: 0.32)

    /// The land box y where the layer's frame starts: 24 pt above a ridge that rises above the land box, for the paper
    /// shadow, or else the top of the land box. A ridge inside the land box keeps a frame of the land box's size.
    nonisolated static func frameTop(of ridge: [CGPoint]) -> Double {
        min(0, (ridge.map(\.y).min() ?? 0) - 24)
    }

    /// The height of the layer's frame: from its top down to the land drawn below the land box.
    nonisolated static func frameHeight(of ridge: [CGPoint]) -> Double {
        SceneArtSettings.landHeight + depth - frameTop(of: ridge)
    }

    /// A wall that rises far above its window, drawn as two parts: the ridge cut off `wallCut` above the window's top,
    /// which is flattened, and a plain rectangle of the paper from the wall's top down over the cut. So the flattened
    /// image stays small. Nil for any other ridge.
    nonisolated static func wallParts(of ridge: [CGPoint]) -> (ridge: [CGPoint], plainTop: Double, cut: Double)? {
        guard let window = SceneArtSettings.window(of: ridge), let top = ridge.map(\.y).min(),
            top < window.top - wallCut
        else { return nil }
        let cut = window.top - wallCut
        return (ridge.map { CGPoint(x: $0.x, y: max($0.y, cut)) }, top, cut)
    }

    /// How far above a window's top the flattened part of a wall starts: room for the window's shadow and rim.
    nonisolated static let wallCut = 30.0

    var body: some View {
        let parts = Self.wallParts(of: ridge)
        let shape = parts?.ridge ?? ridge
        let top = Self.frameTop(of: shape)
        ZStack(alignment: .top) {
            ZStack {
                RidgeShape(ridge: shape, copies: copies, top: top).fill(paper.color)
                RidgeShape(ridge: shape, open: true, copies: copies, top: top).stroke(Self.rim, lineWidth: 1.2)
            }
            .shadow(color: Self.shadow, radius: 3.5, y: -4)
            .frame(height: Self.frameHeight(of: shape), alignment: .top)
            .flattened()
            .offset(y: top)
            if let parts {
                // Over the cut's rim and shadow, which would otherwise show across the wall.
                Rectangle().fill(paper.color)
                    .frame(height: parts.cut + 2 - parts.plainTop)
                    .offset(y: parts.plainTop)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A land layer `width` wide that scrolls to the left at `speed` phone points per second while the clock moves. It
/// draws two copies of the ridge side by side, so the land repeats without a gap. With no speed it is a still layer.
struct ScrollingLandLayer: View {
    var ridge: [CGPoint]
    var paper: ArtColor
    var width: Double
    var speed: Double?
    var clock: DetailClock

    var body: some View {
        if let speed, speed > 0 {
            let land = LandLayer(ridge: ridge, paper: paper, copies: 2).frame(width: width * 2)
            if clock.moving {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                    let time = context.date.timeIntervalSinceReferenceDate
                    land.offset(x: -clock.ridgeScroll(speed: speed, width: width, at: time))
                }
            } else {
                land
            }
        } else {
            LandLayer(ridge: ridge, paper: paper).frame(width: width)
        }
    }
}

/// The fine paper grain over the art: one 128 pt tile made once and repeated.
struct GrainView: View {
    @MainActor private static let tile: Image? = {
        let side = 128
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        var generator = SeededGenerator(seed: 777)
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let alpha = Double(generator.next() % 1000) / 1000 * 26
            let white = generator.next() % 2 == 0
            // Premultiplied: the grey times its alpha.
            let value = UInt8((white ? 255 : 40) * alpha / 255)
            pixels[index] = value
            pixels[index + 1] = value
            pixels[index + 2] = value
            pixels[index + 3] = UInt8(alpha)
        }
        let image = pixels.withUnsafeMutableBytes { bytes in
            CGContext(
                data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )?.makeImage()
        }
        return image.map { Image(decorative: $0, scale: 1) }
    }()

    var body: some View {
        Self.tile?.resizable(resizingMode: .tile).opacity(0.8).allowsHitTesting(false).accessibilityHidden(true)
    }
}

extension EnvironmentValues {
    /// Whether the art flattens each land layer and detail into an image of its own size, so that moving it only moves
    /// the image. A view that scales the art down, such as the Mac menu's card, turns it off: the image would be drawn
    /// at the art's full size and then shrink on screen, which blurs and shimmers.
    @Entry public var artFlattens = true
}

extension View {
    /// Flattens the view into an image while `artFlattens` is on, and otherwise only composites it as one group, so its
    /// shadow still falls from the whole group.
    func flattened() -> some View {
        modifier(Flattened())
    }
}

private struct Flattened: ViewModifier {
    @Environment(\.artFlattens) private var flattens

    func body(content: Content) -> some View {
        if flattens {
            content.drawingGroup()
        } else {
            content.compositingGroup()
        }
    }
}
