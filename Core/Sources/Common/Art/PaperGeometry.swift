import CoreGraphics

/// Where the Paper glow art puts its parts on a screen of any size. The art is laid out on the compose tool's
/// 393 x 852 pt phone: x scales with the screen width, and y keeps its distance from the bottom of the screen.
enum PaperGeometry {
    /// How far each layer, far to near, moves for each point that the page moves.
    static let parallax = [0.42, 0.7, 1.0]

    /// How far a land layer moves while the page has moved `paging` points.
    static func depthOffset(layer: Int, paging: Double) -> Double {
        paging * parallax[layer]
    }

    /// A point of the compose phone on a screen of `size`.
    static func place(_ point: CGPoint, in size: CGSize) -> CGPoint {
        CGPoint(
            x: point.x * size.width / SceneArtSettings.phone.width,
            y: point.y + size.height - SceneArtSettings.phone.height)
    }

    /// The top of the land box on a screen of this height.
    static func landTop(screenHeight: Double) -> Double {
        screenHeight - SceneArtSettings.landHeight
    }

    /// The height of a ridge at `x`, both in land box points.
    static func ridgeY(_ ridge: [CGPoint], at x: Double) -> Double {
        guard let next = ridge.firstIndex(where: { $0.x >= x }) else { return ridge.last.map { Double($0.y) } ?? 0 }
        guard next > 0 else { return ridge[0].y }
        let (a, b) = (ridge[next - 1], ridge[next])
        return a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x)
    }

    /// The path that the sun or the moon rides: half an ellipse, centred across the screen.
    struct Arc: Equatable, Sendable {
        /// The ellipse centre's height above the bottom of the screen.
        var bottom: Double
        var radiusX: Double
        var radiusY: Double

        /// Home's arc, from the compose tool.
        static let home = Arc(bottom: 366, radiusX: 168, radiusY: 300)
        /// The player's arc (P5), lower so that the sun clears the Scene name.
        static let player = Arc(bottom: 312, radiusX: 165, radiusY: 250)

        /// The centre of the sun or the moon at `angle` degrees, on a screen of `size`.
        func centre(angle: Double, in size: CGSize) -> CGPoint {
            let radians = angle * .pi / 180
            return CGPoint(
                x: size.width / 2 + cos(radians) * radiusX, y: size.height - bottom - sin(radians) * radiusY)
        }
    }

    /// Where the sun, the moon or a room light stands at `angle` degrees on `arc`, on a screen of `size`. With
    /// `kindRowY`, Home's kind row's middle, it stays below the row. With `floor`, its middle stays at or below that y.
    static func skyBodyCentre(
        angle: Double, arc: Arc, in size: CGSize, kindRowY: Double? = nil, floor: Double? = nil
    ) -> CGPoint {
        var centre = arc.centre(angle: angle, in: size)
        if let kindRowY { centre = ListenLayout.sunCentre(onArc: centre, kindRowY: kindRowY) }
        if let floor { centre.y = max(centre.y, floor) }
        return centre
    }

    /// How far the far and the middle land rise in the player when the panel rises `lift` points: a share of the
    /// controls lift, and a fifth of any rise past it, for the middle land only. The near land is the panel.
    static func layerLift(layer: Int, panelLift lift: Double, controlsLift: Double) -> Double {
        let share = min(max(lift, 0), controlsLift) / controlsLift
        switch layer {
        case 0: return share * 45
        case 1: return share * 70 + max(0, lift - controlsLift) * 0.2
        default: return lift
        }
    }

    /// Whether a detail stands in the land box rather than in the sky.
    static func isGrounded(_ detail: ArtDetail) -> Bool {
        detail.y * SceneArtSettings.phone.height >= SceneArtSettings.phone.height - SceneArtSettings.landHeight
    }

    /// The anchors of the details that ride the player's panel, in panel points: x from the left of the screen, y from
    /// the panel's top at the middle of the screen. A grounded near detail stands on the panel's edge at its x; a
    /// detail that follows another keeps its distance from it. `edge` gives the panel edge's height at a land box x,
    /// from the edge at the middle. `detailScale` is how much larger the details stand than in the compose tool, as in
    /// the Mac menu's card; a follower's distance from its leader grows with it, so sparks still start at the flame's
    /// tip.
    static func panelAnchors(
        _ details: [ArtDetail], width: Double, detailScale: Double = 1, edge: (Double) -> Double
    ) -> [Int: CGPoint] {
        let phone = SceneArtSettings.phone
        var anchors: [Int: CGPoint] = [:]
        for (index, detail) in details.enumerated() where detail.layer == 2 && isGrounded(detail) {
            anchors[index] = CGPoint(x: detail.x * width, y: edge(detail.x * phone.width))
        }
        for (index, detail) in details.enumerated() {
            guard let followed = detail.follows,
                let leader = details.firstIndex(where: { $0.element == followed }), let at = anchors[leader]
            else { continue }
            anchors[index] = CGPoint(
                x: at.x + (detail.x - details[leader].x) * width * detailScale,
                y: at.y + (detail.y - details[leader].y) * phone.height * detailScale)
        }
        return anchors
    }
}
