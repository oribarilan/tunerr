import SwiftUI

/// A Scene's Paper glow art as Home and the lock screen show it: the Purpose sky or the back wall, the three land
/// layers with their details, and the grain. `paging` is how far the page has moved, in points upward: each layer moves
/// its own share of it, so the near land moves farthest.
struct PaperArtView: View {
    var art: SceneArt
    var paging = 0.0
    var arc = PaperGeometry.Arc.home
    var clock = DetailClock.still

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .topLeading) {
                if let wall = art.settings?.backWall {
                    // No floor: the lock screen image draws no words over the art, so the light keeps its place on
                    // the arc, where the cone below starts.
                    BackWallView(art: art, wall: wall, arc: arc)
                } else {
                    PaperSky(sky: art.sky, arc: arc, floor: art.sunFloor(screenHeight: size.height))
                }
                ForEach(0..<3, id: \.self) { layer in
                    LandLayerView(art: art, layer: layer, size: size, clock: clock)
                        .offset(y: -PaperGeometry.depthOffset(layer: layer, paging: paging))
                }
                if let cone = SpotlightCone.home(art: art, size: size, rise: paging) {
                    SpotlightConeView(cone: cone, art: art, size: size)
                }
                GrainView()
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

/// One land layer with the details that stand in it: the far layer's city behind it, cut details under the land, then
/// the land, then the glows and the other details. `showsLand` false draws only the details, for the player's sky
/// details of the near layer.
struct LandLayerView: View {
    var art: SceneArt
    var layer: Int
    var size: CGSize
    var showsLand = true
    /// Which of the layer's details to draw. Nil draws them all.
    var only: ((ArtDetail) -> Bool)?
    var clock = DetailClock.still

    var body: some View {
        let details = (art.settings?.details ?? []).filter { $0.layer == layer && (only?($0) ?? true) }
        ZStack(alignment: .topLeading) {
            if showsLand, layer == 0, let city = art.settings?.city {
                LandLayer(ridge: city.ridge, paper: art.cityPaper(city))
                    .frame(width: size.width)
                    .offset(y: PaperGeometry.landTop(screenHeight: size.height))
            }
            ForEach(details.indices.filter { details[$0].cut }, id: \.self) { detail(details[$0]) }
            if showsLand {
                ScrollingLandLayer(
                    ridge: art.ridge(layer, screenHeight: size.height) ?? Self.plainRidges[layer],
                    paper: art.paper(layer),
                    width: size.width,
                    speed: art.settings?.scroll?[layer], clock: clock
                )
                .offset(y: PaperGeometry.landTop(screenHeight: size.height))
            }
            ForEach(details.indices.filter { !details[$0].cut }, id: \.self) { detail(details[$0]) }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private func detail(_ detail: ArtDetail) -> some View {
        let anchor = PaperGeometry.place(
            CGPoint(x: detail.x * SceneArtSettings.phone.width, y: detail.y * SceneArtSettings.phone.height), in: size)
        return DetailView(detail: detail, art: art, clock: clock).offset(x: anchor.x, y: anchor.y)
    }

    /// Flat ridges for a Scene without art settings.
    private static let plainRidges: [[CGPoint]] = [130.0, 200, 280].map {
        [CGPoint(x: 0, y: $0), CGPoint(x: SceneArtSettings.phone.width, y: $0)]
    }
}
