import SwiftUI

/// The Purpose sky behind Home's stream. During a sideways swipe it blends from `purpose` toward `toward`, and the sun
/// or the moon moves on along its arc. With Reduce Motion the two skies crossfade, so the sun or the moon fades to
/// its new place.
public struct ListenSky: View {
    var purpose: Purpose
    var toward: Purpose
    var blend: Double
    var forward: Bool
    var reduceMotion: Bool
    var kindRowY: Double?
    var sun: Sun?
    var towardSun: Sun?
    @Environment(\.colorScheme) private var scheme

    /// Where the sun or the moon of one Purpose stands: its angle on the arc, in degrees, and the highest screen y of
    /// its middle. Without them it stands at the Purpose's own angle, with no floor.
    public struct Sun: Equatable, Sendable {
        var angle: Double?
        var floor: Double?

        /// Behind `scene`, at the Scene's own angle.
        @MainActor
        public init(scene: String, purpose: Purpose) {
            angle = Self.angle(scene: scene, purpose: purpose)
        }

        /// While Home's stream of `scenes` stands at `position`, a page index. The floor keeps the sun or the moon
        /// below the words over the art and inside a window Scene's window. Between two pages the angle and the floor
        /// move from one Scene's value to the next one's.
        @MainActor
        public init(scenes: [String], position: Double, purpose: Purpose, kindRowY: Double, screenHeight: Double) {
            guard !scenes.isEmpty else { return }
            angle = Self.between(scenes, at: position) { Self.angle(scene: $0, purpose: purpose) }
            floor = Self.between(scenes, at: position) { scene in
                var art = SceneArt(settings: SceneArtSettings.bundled(scene), purpose: .relax, look: .light)
                art.wordsBottom = ListenLayout.wordsBottom(kindRowY: kindRowY)
                return art.sunFloor(screenHeight: screenHeight) ?? 0
            }
        }

        @MainActor
        private static func angle(scene: String, purpose: Purpose) -> Double {
            SceneArtSettings.bundled(scene)?.sunAngle?[purpose] ?? PurposeSky.of(purpose).angle
        }

        /// A value of each Scene, between the two pages next to `position`.
        private static func between(_ scenes: [String], at position: Double, _ value: (String) -> Double) -> Double {
            let clamped = min(max(position, 0), Double(scenes.count - 1))
            let (low, high) = (Int(clamped.rounded(.down)), Int(clamped.rounded(.up)))
            let (a, b) = (value(scenes[low]), value(scenes[high]))
            return a + (b - a) * (clamped - Double(low))
        }
    }

    /// `forward` is true when the swipe goes to the next Purpose. With `kindRowY`, the kind row's middle in screen
    /// points, the sun or the moon stays below the row. `sun` and `towardSun` place the sun or the moon of `purpose`
    /// and of `toward`.
    public init(
        purpose: Purpose, toward: Purpose? = nil, blend: Double = 0, forward: Bool = true, reduceMotion: Bool = false,
        kindRowY: Double? = nil, sun: Sun? = nil, towardSun: Sun? = nil
    ) {
        self.purpose = purpose
        self.toward = toward ?? purpose
        self.blend = blend
        self.forward = forward
        self.reduceMotion = reduceMotion
        self.kindRowY = kindRowY
        self.sun = sun
        self.towardSun = towardSun
    }

    public var body: some View {
        let look = PlayerLook(sleep: false, scheme: scheme)
        let from = PurposeSky.home(purpose, look: look, angle: sun?.angle)
        let to = PurposeSky.home(toward, look: look, angle: towardSun?.angle)
        ZStack {
            if reduceMotion {
                PaperSky(sky: from, arc: .home, kindRowY: kindRowY, floor: sun?.floor)
                if blend > 0 {
                    PaperSky(sky: to, arc: .home, kindRowY: kindRowY, floor: towardSun?.floor).opacity(blend)
                }
            } else {
                let floors = (sun?.floor ?? 0, towardSun?.floor ?? 0)
                PaperSky(
                    sky: from.blended(toward: to, by: blend, forward: forward), arc: .home, kindRowY: kindRowY,
                    floor: floors.0 + (floors.1 - floors.0) * blend)
            }
        }
        .accessibilityHidden(true)
    }
}

/// One Scene's land on Home: the back wall of a room, and its three paper layers with their details. `rise` is how far
/// the page has moved up, in points: each layer moves its own share of it, so the near land moves farthest, and the
/// back wall moves with the far layer. The details move while `moving` is true.
public struct ListenLand: View {
    var scene: String
    var purpose: Purpose
    var rise: Double
    var moving: Bool
    var kindRowY: Double?
    var still: Bool
    @Environment(\.colorScheme) private var scheme

    /// The steady details of every page keep one clock, so a page looks the same when it comes back.
    @MainActor private static let start = Date.now.timeIntervalSinceReferenceDate

    /// With `kindRowY`, the kind row's middle in screen points, a room light stays below the row, as the sun does. A
    /// `still` page never moves, as in the Home dock and the All scenes tiles, so its back wall needs no part above
    /// the screen.
    public init(
        scene: String, purpose: Purpose, rise: Double = 0, moving: Bool = false, kindRowY: Double? = nil,
        still: Bool = false
    ) {
        self.scene = scene
        self.purpose = purpose
        self.rise = rise
        self.moving = moving
        self.kindRowY = kindRowY
        self.still = still
    }

    /// The wall of the Scene's art: a back wall, a far wall with a window, or none.
    @MainActor
    public static func wall(_ scene: String) -> ListenLayout.PageWall {
        guard let settings = SceneArtSettings.bundled(scene) else { return .none }
        return settings.backWall != nil ? .solid : settings.hasFarWall ? .window : .none
    }

    public var body: some View {
        var art = SceneArt.of(scene, purpose: purpose, look: PlayerLook(sleep: false, scheme: scheme))
        art.wordsBottom = kindRowY.map(ListenLayout.wordsBottom(kindRowY:))
        return GeometryReader { geometry in
            let size = geometry.size
            let clock = DetailClock(start: Self.start, sleep: purpose == .sleep, moving: moving, width: size.width)
            ZStack(alignment: .topLeading) {
                if let wall = art.settings?.backWall {
                    BackWallView(
                        art: art, wall: wall, arc: .home, kindRowY: kindRowY,
                        above: still ? 0 : BackWallView.homeAbove(screenHeight: size.height)
                    )
                    .offset(y: -PaperGeometry.depthOffset(layer: 0, paging: rise))
                }
                ForEach(0..<3, id: \.self) { layer in
                    LandLayerView(art: art, layer: layer, size: size, clock: clock)
                        .offset(y: -PaperGeometry.depthOffset(layer: layer, paging: rise))
                }
                if let cone = SpotlightCone.home(art: art, size: size, rise: rise, kindRowY: kindRowY) {
                    SpotlightConeView(cone: cone, art: art, size: size)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The fine paper grain over Home's art.
public struct ListenGrain: View {
    public init() {}

    public var body: some View {
        GrainView()
    }
}

extension PurposeSky {
    /// The sky of `purpose` on Home, in the look of the system appearance, with the sun or the moon at `angle` if one
    /// is given.
    static func home(_ purpose: Purpose, look: PlayerLook, angle: Double? = nil) -> PurposeSky {
        var sky = SceneArt(settings: nil, purpose: purpose, look: look).sky
        if let angle { sky.angle = angle }
        return sky
    }

    /// The sky part way toward `other`. Going forward, the sun or the moon goes on clockwise along its arc; going
    /// back, it turns back.
    func blended(toward other: PurposeSky, by amount: Double, forward: Bool) -> PurposeSky {
        var end = other.angle
        if forward {
            while end > angle { end -= 360 }
        } else {
            while end < angle { end += 360 }
        }
        let lerp = { (a: Double, b: Double) in a + (b - a) * amount }
        return PurposeSky(
            colors: zip(colors, other.colors).map { $0.mixed(with: $1, by: amount) },
            body: body.mixed(with: other.body, by: amount), angle: lerp(angle, end), night: lerp(night, other.night),
            mute: lerp(mute, other.mute), ink: ink.mixed(with: other.ink, by: amount), glow: lerp(glow, other.glow))
    }
}
