import Conductor
import CoreGraphics
import Foundation
import PlayerLayout
import SwiftUI
import Testing

@testable import Common

/// A wall with a wide window, as design decision 3 gives it, with its top at -760 (design.md, Implementation notes):
/// the window top at `top` and the window's lower edge at `edge`, in land box points.
func wallRidge(top: Double = -280, edge: Double) -> [CGPoint] {
    [
        (-8, -760), (401, -760), (401, edge), (369, edge), (369, top), (24, top), (24, edge), (401, edge),
    ].map { CGPoint(x: $0.0, y: $0.1) }
}

/// A flat ridge across the land box at `y`.
func flatRidge(_ y: Double) -> [CGPoint] {
    [CGPoint(x: 0, y: y), CGPoint(x: SceneArtSettings.phone.width, y: y)]
}

/// Art with plain paper, these ridges and no details.
func testArt(ridges: [[CGPoint]], backWall: ArtBackWall? = nil, city: ArtCity? = nil) -> SceneArtSettings {
    SceneArtSettings(
        palette: ["#2f3438", "#5c656b", "#b9c0c4"].map { ArtColor(hex: $0)! }, ridges: ridges, backWall: backWall,
        city: city, details: [])
}

/// A view drawn at 1 pixel per point, and a way to read its pixels as colours.
@MainActor
struct Rendered {
    private let pixels: [UInt8]
    let width: Int
    let height: Int

    init<Content: View>(_ content: Content, size: CGSize = SceneArtSettings.phone) throws {
        let renderer = ImageRenderer(content: content.frame(width: size.width, height: size.height))
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        width = image.width
        height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { bytes in
            let context = CGContext(
                data: bytes.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        self.pixels = pixels
    }

    /// The colour at a point, from the top left, with no opacity.
    func color(x: Int, y: Int) -> ArtColor {
        let index = (y * width + x) * 4
        return ArtColor(
            red: Double(pixels[index]) / 255, green: Double(pixels[index + 1]) / 255,
            blue: Double(pixels[index + 2]) / 255)
    }

    /// The opacity at a point, from the top left, from 0 to 1.
    func alpha(x: Int, y: Int) -> Double {
        Double(pixels[(y * width + x) * 4 + 3]) / 255
    }
}

/// Whether two colours match within `tolerance` on each channel.
func near(_ a: ArtColor, _ b: ArtColor, within tolerance: Double = 2.0 / 255) -> Bool {
    abs(a.red - b.red) <= tolerance && abs(a.green - b.green) <= tolerance && abs(a.blue - b.blue) <= tolerance
}

@Test func aRidgeThatRisesToMinus640IsDrawnFromMinus664() {
    let ridge = [CGPoint(x: -8, y: -640), CGPoint(x: 401, y: -640), CGPoint(x: 401, y: 144), CGPoint(x: 24, y: 144)]

    #expect(LandLayer.frameTop(of: ridge) == -664)
    #expect(LandLayer.frameTop(of: wallRidge(edge: 144)) == -784)
}

/// A wall is flattened only from 30 pt above its window's top, and a plain rectangle covers the rest up to its top.
@Test func aWallIsFlattenedOnlyNearItsWindow() throws {
    let parts = try #require(LandLayer.wallParts(of: wallRidge(edge: 144)))

    #expect(parts.cut == -310 && parts.plainTop == -760)
    #expect(LandLayer.frameHeight(of: parts.ridge) == 334 + SceneArtSettings.landHeight + LandLayer.depth)
    #expect(LandLayer.wallParts(of: flatRidge(100))?.cut == nil)
    // A hill that runs off the screen high, with no window, is no wall.
    let hill = [(-8.0, -80.0), (100, 20), (401, 40)].map { CGPoint(x: $0.0, y: $0.1) }
    #expect(LandLayer.wallParts(of: hill) == nil)
}

/// The frame reaches from 24 pt above the wall's top down to the land drawn below the land box.
@Test func aWallsFrameRunsFromAboveItsTopToBelowTheLandBox() {
    #expect(LandLayer.frameHeight(of: wallRidge(edge: 144)) == 784 + SceneArtSettings.landHeight + LandLayer.depth)
    #expect(LandLayer.frameHeight(of: flatRidge(100)) == SceneArtSettings.landHeight + LandLayer.depth)
}

@Test func aRidgeInsideTheLandBoxKeepsTodaysFrame() {
    let ridge = [CGPoint(x: 0, y: 100), CGPoint(x: 200, y: 60), CGPoint(x: 393, y: 120)]

    #expect(LandLayer.frameTop(of: ridge) == 0)
}

@MainActor @Test func aWallRidgeCoversTheTopRowOfTheScreenWithItsPaper() throws {
    let art = SceneArt(
        settings: testArt(ridges: [wallRidge(edge: 144), flatRidge(136), flatRidge(206)]), purpose: .focus,
        look: .light)
    let image = try Rendered(LandLayerView(art: art, layer: 0, size: SceneArtSettings.phone))
    let paper = art.paper(0)

    #expect(near(image.color(x: 10, y: 0), paper))
    #expect(near(image.color(x: 196, y: 0), paper))
    #expect(near(image.color(x: 380, y: 0), paper))
    // Below the window the wall is whole: no hole opens on the right where the middle layer moves away.
    #expect(near(image.color(x: 380, y: 470 + 300), paper))
    // The window, from y 190 to 614 of the screen, stays open.
    #expect(!near(image.color(x: 196, y: 400), paper, within: 0.2))
}

/// The wall's tone darkens the wall only: Lo-fi's city keeps the colour of the untuned far paper.
@Test func theCityKeepsTheUntunedFarPaper() throws {
    var settings = try SceneArtSettings.load(file: scenesFolder.appending(path: "lofi.json"))
    let city = try #require(settings.city)
    let tuned = SceneArt(settings: settings, purpose: .relax, look: .light)
    settings.farTone = nil
    let untuned = SceneArt(settings: settings, purpose: .relax, look: .light)

    #expect(tuned.paper(0) != untuned.paper(0))
    #expect(tuned.cityPaper(city) == untuned.cityPaper(city))
}

@Test func theCityIsTheFarPaperMixedTowardTheSkyThenTowardBlack() {
    let city = ArtCity(ridge: flatRidge(100), skyMix: 0.55, darken: 0.12)
    let art = SceneArt(settings: testArt(ridges: [], city: city), purpose: .relax, look: .light)
    let far = ArtColor(hex: "#b9c0c4")!.mixed(with: ArtColor(hex: "#c9bca3")!, by: 0.34)
    let sky = ArtColor(hex: "#985e54")!
    let expected = far.mixed(with: sky, by: 0.55).mixed(with: ArtColor(red: 0, green: 0, blue: 0), by: 0.12)

    #expect(near(art.cityPaper(city), expected, within: 0.5 / 255))
}

@MainActor @Test func theCityShowsThroughTheWindowOfTheFarLayer() throws {
    let city = ArtCity(ridge: flatRidge(100), skyMix: 0.55, darken: 0.12)
    let settings = testArt(ridges: [wallRidge(edge: 144), flatRidge(136), flatRidge(206)], city: city)
    let art = SceneArt(settings: settings, purpose: .relax, look: .light)
    let image = try Rendered(LandLayerView(art: art, layer: 0, size: SceneArtSettings.phone))

    // Inside the window and 20 pt below the city's top: land box y 120, screen y 590.
    #expect(near(image.color(x: 196, y: 590), art.cityPaper(city)))
    #expect(near(image.color(x: 196, y: 0), art.paper(0)))
}

/// Jam's back wall from design decision 6, with a light of `color` in every Purpose.
func testBackWall(_ kind: RoomLight.Kind = .spotlight, color: String = "#ffd58a") throws -> ArtBackWall {
    let cone = kind == .spotlight ? #", "cone": [1, 1, 0.55]"# : ""
    let json = """
        {"flatten": 0.6, "darken": [0.42, 0.42, 0.2],
         "light": {"kind": "\(kind.rawValue)", "color": "\(color)", "strength": [1, 1, 0.5]\(cone)}}
        """
    return try JSONDecoder().decode(ArtBackWall.self, from: Data(json.utf8))
}

/// The back wall's colours as the Indoor Art page mixes them: toward the mean, then toward black.
private func pageBackWall(_ sky: [ArtColor], darken: Double) -> [ArtColor] {
    let mean = ArtColor(
        red: sky.map(\.red).reduce(0, +) / 3, green: sky.map(\.green).reduce(0, +) / 3,
        blue: sky.map(\.blue).reduce(0, +) / 3)
    return sky.map { $0.mixed(with: mean, by: 0.6).mixed(with: ArtColor(red: 0, green: 0, blue: 0), by: darken) }
}

/// The page's back wall in light Relax, from its `drawSky`: the colours at 0, 0.52 and 0.74 of the screen.
@Test func theLightRelaxBackWallHasThePagesColours() throws {
    let art = SceneArt(settings: testArt(ridges: [], backWall: try testBackWall()), purpose: .relax, look: .light)
    let page = ["#4f383a", "#5a3c36", "#6b4b3d"].map { ArtColor(hex: $0)! }

    #expect(zip(art.backWallColors(try testBackWall()), page).allSatisfy { near($0, $1, within: 1.0 / 255) })
}

@Test func theBackWallColoursMatchTheIndoorArtPage() throws {
    let wall = try testBackWall()
    for (purpose, look, darken) in [
        (Purpose.relax, PlayerLook.light, 0.42), (.relax, .dark, 0.42), (.sleep, .light, 0.2),
    ] {
        let art = SceneArt(settings: testArt(ridges: [], backWall: wall), purpose: purpose, look: look)
        let expected = pageBackWall(art.sky.colors, darken: darken)

        #expect(zip(art.backWallColors(wall), expected).allSatisfy { near($0, $1, within: 1.0 / 255) }, "\(purpose)")
    }
}

/// The light stands where the arc puts the sun: on Home x 196.5 + 168 cos and y 486 - 300 sin, below the kind row;
/// in the player x 196.5 + 165 cos and y 540 - 250 sin. With a fixed x it keeps its distance from the right edge.
@Test func theRoomLightStandsWhereTheSunWouldStand() throws {
    let light = try testBackWall().light
    let phone = SceneArtSettings.phone
    for angle in [155.0, 90, 28] {
        let (c, s) = (cos(angle * .pi / 180), sin(angle * .pi / 180))
        let home = light.centre(angle: angle, arc: .home, in: phone, kindRowY: 178)
        let player = light.centre(angle: angle, arc: .player, in: phone)

        #expect(abs(home.x - (196.5 + 168 * c)) < 0.001 && abs(home.y - max(486 - 300 * s, 178 + 63)) < 0.001)
        #expect(abs(player.x - (196.5 + 165 * c)) < 0.001 && abs(player.y - (540 - 250 * s)) < 0.001)
    }
    var fixed = light
    fixed.x = 366
    #expect(fixed.centre(angle: 90, arc: .player, in: CGSize(width: 402, height: 874)).x == 375)
}

/// A far wall stays still in the player while the far ridge of an open land rises with the panel.
@Test func aFarWallDoesNotRiseWithThePanel() {
    let wall = SceneArt(
        settings: testArt(ridges: [wallRidge(edge: 144), flatRidge(136), flatRidge(206)]), purpose: .relax, look: .light
    )
    let land = SceneArt(
        settings: testArt(ridges: [flatRidge(100), flatRidge(136), flatRidge(206)]), purpose: .relax, look: .light)
    let lift = PanelLayout.controlsLift

    #expect(PlayerBackdrop.layerLift(0, art: wall, panelLift: lift) == 0)
    #expect(PlayerBackdrop.layerLift(1, art: wall, panelLift: lift) == 70)
    #expect(PlayerBackdrop.layerLift(0, art: land, panelLift: lift) == 45)
}

/// A hill whose peak stands above the land box is no wall, so it still rises with the panel.
@Test func aHighHillStillRisesWithThePanel() {
    let peak = [(0.0, 40.0), (196, -30), (393, 40)].map { CGPoint(x: $0.0, y: $0.1) }
    let hill = SceneArt(
        settings: testArt(ridges: [peak, flatRidge(136), flatRidge(206)]), purpose: .relax, look: .light)

    #expect(hill.settings?.hasFarWall == false)
    #expect(PlayerBackdrop.layerLift(0, art: hill, panelLift: PanelLayout.controlsLift) == 45)
}

/// In the player, the back wall takes the sky's place at the top of the screen.
@MainActor @Test func thePlayersBackdropDrawsTheBackWallInPlaceOfTheSky() throws {
    let wall = try testBackWall()
    let art = SceneArt(
        settings: testArt(ridges: [flatRidge(112), flatRidge(164), flatRidge(206)], backWall: wall), purpose: .focus,
        look: .light)
    let image = try Rendered(PlayerBackdrop(art: art, size: SceneArtSettings.phone, lift: 0, clock: .still))

    #expect(near(image.color(x: 20, y: 2), art.backWallColors(wall)[0], within: 0.05))
    #expect(!near(image.color(x: 20, y: 2), art.sky.colors[0], within: 0.1))
}

@MainActor @Test func aBackWallHidesTheSunDisc() throws {
    let wall = try testBackWall(color: "#4060ff")
    let art = SceneArt(
        settings: testArt(ridges: [flatRidge(112), flatRidge(164), flatRidge(206)], backWall: wall), purpose: .relax,
        look: .light)
    let image = try Rendered(PaperArtView(art: art))
    let sun = PaperGeometry.skyBodyCentre(angle: art.sky.angle, arc: .home, in: SceneArtSettings.phone)
    let wallTop = art.backWallColors(wall)[0]

    #expect(!near(image.color(x: Int(sun.x), y: Int(sun.y)), art.sky.body, within: 0.15))
    // Far from the light, the top shows the back wall, not the sky.
    #expect(near(image.color(x: 380, y: 2), wallTop, within: 0.1))
    #expect(!near(image.color(x: 380, y: 2), art.sky.colors[0], within: 0.1))
}

/// Jam's art in Relax on the phone, with a near ridge at 206, or a near ridge that falls from 230 at the left to 190
/// at the right.
private func spotlitArt(scaledBy factor: Double = 1, sloped: Bool = false) throws -> SceneArt {
    let near = sloped ? [CGPoint(x: 0, y: 230), CGPoint(x: 393, y: 190)] : flatRidge(206)
    let settings = testArt(ridges: [flatRidge(112), flatRidge(164), near], backWall: try testBackWall())
    return SceneArt(settings: settings, purpose: .relax, look: .light).withDetails(scaledBy: factor)
}

/// The sloped near ridge's height at `x`.
private func slopedEdge(_ x: Double) -> Double { 230 - 40 * x / 393 }

@Test func onHomeTheConeRunsFromTheSpotlightToTheMiddleOfTheStage() throws {
    let cone = try #require(SpotlightCone.home(art: try spotlitArt(), size: SceneArtSettings.phone, rise: 0))

    #expect(abs(cone.top.x - 44.2) < 0.05 && abs(cone.top.y - 359) < 0.5)
    #expect(cone.bottom == CGPoint(x: 196.5, y: 676))
    #expect(cone.bottomHalfWidths.first == 100)
    #expect(cone.topHalfWidths.first == 16)
    #expect(cone.bottomHalfWidths.count == 6 && abs(cone.bottomHalfWidths.last! - 35) < 0.001)
}

@MainActor @Test func onTheCardTheConeSpreadsWithTheDetailScale() throws {
    let phone = try #require(SpotlightCone.home(art: try spotlitArt(), size: SceneArtSettings.phone, rise: 0))
    let size = CGSize(width: MenuLayout.cardWidth / CardArt.scale, height: MenuLayout.cardHeight / CardArt.scale)
    let card = try #require(
        SpotlightCone.player(
            art: try spotlitArt(scaledBy: MenuLayout.cardDetailScale, sloped: true), size: size,
            crest: MenuLayout.crest / CardArt.scale,
            crestX: MenuLayout.playX / MenuLayout.cardWidth))
    let crestX = 393 * MenuLayout.playX / MenuLayout.cardWidth

    #expect(zip(card.bottomHalfWidths, phone.bottomHalfWidths).allSatisfy { abs($0 - $1 * 1.8) < 0.001 })
    #expect(card.topHalfWidths == phone.topHalfWidths)
    // At the middle of the card, not at the play button, on the stage's edge there: the ridge is higher at the play
    // button, so the cone ends lower than the crest.
    #expect(card.bottom.x == size.width / 2)
    #expect(abs(card.bottom.y - (MenuLayout.crest / CardArt.scale + slopedEdge(196.5) - slopedEdge(crestX))) < 0.001)
    #expect(card.bottom.y > MenuLayout.crest / CardArt.scale)
}

@Test func inThePlayerTheConeEndsAtThePanelAsItRises() throws {
    let art = try spotlitArt()
    let size = SceneArtSettings.phone
    let rest = try #require(SpotlightCone.player(art: art, size: size, crest: 640))
    let lifted = try #require(SpotlightCone.player(art: art, size: size, crest: 640 - 108))

    #expect(lifted.bottom.y == rest.bottom.y - 108)
    #expect(lifted.top == rest.top)
    #expect(rest.top == PaperGeometry.skyBodyCentre(angle: art.sky.angle, arc: .player, in: size))
}

/// With the crest at 80% of the width on a sloped stage, the cone still ends on the edge at the middle: 12 pt below
/// the crest.
@Test func inThePlayerTheConeEndsOnTheStageEdgeAtTheMiddle() throws {
    let cone = try #require(
        SpotlightCone.player(art: try spotlitArt(sloped: true), size: SceneArtSettings.phone, crest: 640, crestX: 0.8))

    #expect(abs(cone.bottom.y - (640 + slopedEdge(196.5) - slopedEdge(393 * 0.8))) < 0.001)
    #expect(abs(cone.bottom.y - 652) < 0.001)
}

/// With Tune open the panel's crest stands above the light, so the cone does not show and cannot cover the panel.
@Test func theConeHidesOnceThePanelRisesToTheLight() throws {
    let art = try spotlitArt()
    let size = SceneArtSettings.phone
    let rest = try #require(SpotlightCone.player(art: art, size: size, crest: 640))
    let tune = try #require(SpotlightCone.player(art: art, size: size, crest: 300))

    #expect(rest.visibility == 1)
    #expect(tune.visibility == 0)
}

/// The cone's view follows its visibility: over black it lights the screen while the stage lies far below the light,
/// and draws nothing once the stage comes within 60 pt of it.
@MainActor @Test func theConeViewDrawsNothingOnceTheStageReachesTheLight() throws {
    let art = try spotlitArt()
    let top = CGPoint(x: 196, y: 300)
    func brightest(stageBelowLight: Double) throws -> Double {
        let cone = SpotlightCone(top: top, bottom: CGPoint(x: 196, y: top.y + stageBelowLight), spread: 1)
        let image = try Rendered(
            ZStack {
                Color.black
                SpotlightConeView(cone: cone, art: art, size: SceneArtSettings.phone)
            })
        return stride(from: 0, to: image.height, by: 4).flatMap { y in
            stride(from: 0, to: image.width, by: 4).map { x in image.color(x: x, y: y).luminance }
        }.max() ?? 0
    }

    #expect(try brightest(stageBelowLight: 340) > 0.002)
    #expect(try brightest(stageBelowLight: 40) == 0)
}

@Test func onHomeTheConeStretchesAsThePageMoves() throws {
    let art = try spotlitArt()
    let rest = try #require(SpotlightCone.home(art: art, size: SceneArtSettings.phone, rise: 0))
    let risen = try #require(SpotlightCone.home(art: art, size: SceneArtSettings.phone, rise: 100))

    #expect(abs(risen.top.y - (rest.top.y - 42)) < 0.001)
    #expect(risen.bottom.y == rest.bottom.y - 100)
}

@Test func onlyASpotlightHasACone() throws {
    let settings = testArt(
        ridges: [flatRidge(112), flatRidge(164), flatRidge(206)], backWall: try testBackWall(.wallLamp))
    let wallLamp = SceneArt(settings: settings, purpose: .relax, look: .light)

    #expect(SpotlightCone.home(art: wallLamp, size: SceneArtSettings.phone, rise: 0) == nil)
    #expect(
        SpotlightCone.home(
            art: SceneArt(settings: nil, purpose: .relax, look: .light), size: SceneArtSettings.phone, rise: 0) == nil)
}

#if canImport(AppKit)
    import AppKit

    /// The width of `text` in the system font of `size` and `weight`, in the serif design if `serif`.
    private func textWidth(
        _ text: String, size: Double, weight: NSFont.Weight, serif: Bool = false, tracking: Double = 0
    ) -> Double {
        var font = NSFont.systemFont(ofSize: size, weight: weight)
        if serif, let descriptor = font.fontDescriptor.withDesign(.serif) {
            font = NSFont(descriptor: descriptor, size: size) ?? font
        }
        return (text as NSString).size(withAttributes: [.font: font, .kern: tracking]).width
    }

    /// Lounge's wall lamp stands at x 366 in every Purpose, and its plate, arm and shade clear every word and button
    /// on Home and in the player, on each iPhone size.
    @Test func loungeWallLampClearsTheWordsAndButtonsOnHomeAndInThePlayer() throws {
        let settings = try SceneArtSettings.load(file: scenesFolder.appending(path: "lounge.json"))
        let scene = try bundledScene("lounge")
        let light = try #require(settings.backWall?.light)
        #expect(light.kind == .wallLamp)
        let kinds = [SceneKind.allTitle] + SceneKind.allCases.map(\.title)
        let row = kinds.map { max(44, textWidth($0, size: 14, weight: .semibold) + 22) }.reduce(0, +)
        let name = textWidth(scene.title, size: 34, weight: .semibold, serif: true)
        let section = scene.sections.map { 8 + 18 + textWidth($0.label, size: 16, weight: .medium) }.max() ?? 0
        for (width, height, inset) in [(393.0, 852.0, 59.0), (402, 874, 62), (440, 956, 62)] {
            let size = CGSize(width: width, height: height)
            let kindRowY = ListenLayout.kindRowMiddle(topInset: inset)
            // Home's top: the Purpose words, the kind row and the All scenes and Settings buttons.
            let homeTop = CGRect(x: 0, y: 0, width: width, height: kindRowY + ListenLayout.kindPillHeight / 2)
            let buttons = CGRect(x: width - 16 - 96, y: inset + 2, width: 96, height: 44)
            // Home's caption, from 24 pt to 30 pt from the right edge.
            let caption = CGRect(x: 24, y: height - 424, width: width - 54, height: 162)
            // The player's Purpose label, Scene name and Section.
            let head = CGRect(
                x: PanelLayout.sideMargin, y: PanelLayout.headTop - 20, width: max(name, section, row / 2),
                height: 92)
            for purpose in Purpose.allCases {
                let angle = SceneArt(settings: settings, purpose: purpose, look: .light).sky.angle
                let home = light.centre(angle: angle, arc: .home, in: size, kindRowY: kindRowY)
                let player = light.centre(angle: angle, arc: .player, in: size)
                #expect(home.x == width - 27 && player.x == width - 27)
                let onHome = RoomLightDrawing.wallLampBounds(at: home).insetBy(dx: -2, dy: -2)
                let inPlayer = RoomLightDrawing.wallLampBounds(at: player).insetBy(dx: -2, dy: -2)

                #expect(RoomLightDrawing.wallLampBounds(at: home).maxX <= width, "\(width) \(purpose): on screen")
                #expect(!onHome.intersects(homeTop) && !onHome.intersects(buttons), "\(width) \(purpose): Home top")
                #expect(!onHome.intersects(caption), "\(width) \(purpose): caption")
                #expect(!inPlayer.intersects(head), "\(width) \(purpose): player")
            }
        }
    }
#endif

/// The player's panel draws each indoor Scene's near paper just below its crest, as `SceneArt.panel` says.
@MainActor
@Test(arguments: indoorScenes)
func theDrawnPanelIsTheNearPaper(_ id: String) throws {
    let settings = try SceneArtSettings.load(file: scenesFolder.appending(path: "\(id).json"))
    for (purpose, look) in indoorLooks {
        let art = SceneArt(settings: settings, purpose: purpose, look: look)
        let image = try Rendered(PanelLand(art: art, width: 393, screenHeight: 852, clock: .still))

        #expect(art.panel == art.paper(2))
        #expect(near(image.color(x: 196, y: 20), art.panel), "\(id) \(purpose) \(look)")
    }
}
