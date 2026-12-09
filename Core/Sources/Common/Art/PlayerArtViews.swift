import PlayerLayout
import SwiftUI

/// The player's whole art (P5 Land panel): the backdrop, the panel's land at `crest`, a spotlight's cone, and the
/// grain. It turns the snapshot's event counts into the times that start the detail animations, and `pace` into the
/// land's travel. The details and the land move while the Scene plays, unless Reduce Motion is on.
struct PlayerArt: View {
    var art: SceneArt
    var size: CGSize
    /// How far the panel has risen above its Home height.
    var lift: Double
    /// The panel edge's distance from the top of the screen at `crestX`.
    var crest: Double
    var events: [String: Int]
    var playing: Bool
    var pace = LandPace()
    var panelAnimation: Animation?
    /// Where the near crest sits across the screen, as a fraction of its width: under the play button.
    var crestX = 0.5
    var arc = PaperGeometry.Arc.player
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var log = DetailEventLog()
    @State private var start = Date.now.timeIntervalSinceReferenceDate
    /// Starts at the pace of the moment the art appears, then eases to each new pace.
    @State private var travel: LandTravel?

    var body: some View {
        let moving = playing && !reduceMotion
        let clock = DetailClock(
            start: start, log: log, sleep: art.purpose == .sleep, moving: moving, width: size.width,
            travel: travel ?? LandTravel(time: start, factor: pace.factor))
        ZStack(alignment: .topLeading) {
            PlayerBackdrop(art: art, size: size, lift: lift, clock: clock, arc: arc)
                .animation(panelAnimation, value: lift)
            PanelLand(art: art, width: size.width, screenHeight: size.height, clock: clock, crestX: crestX)
                .offset(y: crest)
                .animation(panelAnimation, value: lift)
            if let cone = SpotlightCone.player(art: art, size: size, crest: crest, crestX: crestX, arc: arc) {
                SpotlightConeView(cone: cone, art: art, size: size)
                    .animation(panelAnimation, value: lift)
            }
            GrainView()
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .onChange(of: events, initial: true) { log.note(events, at: Date.now.timeIntervalSinceReferenceDate) }
        .onChange(of: pace.factor, initial: true) {
            let now = Date.now.timeIntervalSinceReferenceDate
            if travel == nil {
                travel = LandTravel(time: now, factor: pace.factor)
            } else {
                travel?.aim(at: pace.factor, time: now)
            }
        }
        // A still land shows its rest frame, so when it moves again it starts from there.
        .onChange(of: moving) {
            if moving { travel?.restart(at: Date.now.timeIntervalSinceReferenceDate) }
        }
        .accessibilityHidden(true)
    }
}

/// The art behind the panel: the Purpose sky or the back wall on the player's arc, the far and the middle land, which
/// rise a little with the panel, and the near layer's details in the sky. A far wall stays still, as the sky does.
struct PlayerBackdrop: View {
    var art: SceneArt
    var size: CGSize
    var lift: Double
    var clock: DetailClock
    var arc = PaperGeometry.Arc.player

    var body: some View {
        let behind = { (detail: ArtDetail) in !PanelLand.ridesPanel(detail) }
        ZStack(alignment: .topLeading) {
            sky
            ForEach(0..<2, id: \.self) { layer in
                LandLayerView(art: art, layer: layer, size: size, only: behind, clock: clock)
                    .offset(y: -Self.layerLift(layer, art: art, panelLift: lift))
            }
            LandLayerView(art: art, layer: 2, size: size, showsLand: false, only: behind, clock: clock)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// How far a land layer rises when the panel rises `lift` points. A far wall does not rise, so its window keeps
    /// clear of the Scene name and the Section.
    static func layerLift(_ layer: Int, art: SceneArt, panelLift lift: Double) -> Double {
        if layer == 0, art.settings?.hasFarWall == true { return 0 }
        return PaperGeometry.layerLift(layer: layer, panelLift: lift, controlsLift: PanelLayout.controlsLift)
    }

    /// The sky, which thunder lights while its answer plays, or the back wall of a room.
    @ViewBuilder
    private var sky: some View {
        if let wall = art.settings?.backWall {
            BackWallView(art: art, wall: wall, arc: arc, floor: art.sunFloor(screenHeight: size.height))
        } else if let thunder = art.settings?.details.first(where: { $0.event == .flash }),
            clock.animates(thunder, at: Date.now.timeIntervalSinceReferenceDate)
        {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                let now = context.date.timeIntervalSinceReferenceDate
                let light = DetailAnimation.thunder(
                    eventAge: clock.log.age(of: thunder.element, at: now), sleep: clock.sleep, moving: clock.moving)
                PaperSky(sky: art.sky, arc: arc, flash: light.sky, floor: art.sunFloor(screenHeight: size.height))
            }
        } else {
            PaperSky(sky: art.sky, arc: arc, floor: art.sunFloor(screenHeight: size.height))
        }
    }
}

/// The player's panel as art, in panel points: its top edge at `crestX` is at y 0. It is the near land, with the play
/// button on its crest. The grounded near details ride it.
struct PanelLand: View {
    var art: SceneArt
    var width: Double
    var screenHeight: Double
    var clock: DetailClock
    /// Where the crest sits across the screen, as a fraction of its width.
    var crestX = 0.5

    /// Whether a detail rides the player's panel instead of standing in the backdrop.
    static func ridesPanel(_ detail: ArtDetail) -> Bool {
        (detail.layer == 2 && PaperGeometry.isGrounded(detail)) || detail.follows != nil
    }

    var body: some View {
        let settings = art.settings
        // A Scene with no art gets a flat panel.
        let ridge = settings?.ridges[2] ?? [CGPoint(x: 0, y: 0), CGPoint(x: SceneArtSettings.phone.width, y: 0)]
        let middle = PaperGeometry.ridgeY(ridge, at: SceneArtSettings.phone.width * crestX)
        let landBottom = SceneArtSettings.landHeight + LandLayer.depth - middle
        let details = settings?.details ?? []
        let anchors = PaperGeometry.panelAnchors(details, width: width, detailScale: art.detailScale) { x in
            PaperGeometry.ridgeY(ridge, at: x) - middle + 2
        }
        ZStack(alignment: .topLeading) {
            ScrollingLandLayer(
                ridge: ridge, paper: art.paper(2), width: width, speed: settings?.scroll?[2], clock: clock
            )
            .offset(y: -middle)
            Rectangle().fill(art.panel.color)
                .frame(width: width, height: screenHeight).offset(y: landBottom - 1)
            ForEach(details.indices.filter { anchors[$0] != nil }, id: \.self) { index in
                let at = anchors[index]!
                DetailView(detail: details[index], art: art, clock: clock).offset(x: at.x, y: at.y)
            }
        }
        .frame(width: width, height: screenHeight, alignment: .topLeading)
    }
}
