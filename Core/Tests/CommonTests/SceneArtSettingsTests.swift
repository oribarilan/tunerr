import Conductor
import Foundation
import PlayerLayout
import TestSupport
import Testing

@testable import Common

private func art(_ id: String) throws -> SceneArtSettings {
    try SceneArtSettings.load(file: scenesFolder.appending(path: "\(id).json"))
}

@Test(arguments: playableSceneIDs)
func everyBundledSceneDecodesItsArtWithThreeLandLayers(_ id: String) throws {
    let art = try art(id)
    let scene = try bundledScene(id)

    #expect(art.palette.count == 3)
    #expect(art.ridges.count == 3)
    // The far ridge may rise above the land box, as a wall that covers the screen, and reach a little past its sides.
    #expect(
        art.ridges[0].allSatisfy {
            (BackWallView.homeTop...SceneArtSettings.landHeight).contains($0.y) && (-8...401).contains($0.x)
        })
    // It covers the whole width, so RidgeShape's closing line runs below the land box and leaves no hole.
    #expect((art.ridges[0].first?.x ?? 1) <= 0 && (art.ridges[0].last?.x ?? 0) >= SceneArtSettings.phone.width)
    for ridge in art.ridges.dropFirst() {
        // The middle and the near ridge run across the whole land box.
        #expect(ridge.first?.x == 0)
        #expect(ridge.last?.x == SceneArtSettings.phone.width)
        #expect(ridge.allSatisfy { (0...SceneArtSettings.landHeight).contains($0.y) })
    }
    if let scroll = art.scroll { #expect(scroll.count == 3, "\(id): one scroll speed per ridge") }
    for detail in art.details {
        #expect((detail.motion == .scroll) == (detail.speed != nil), "\(id): \(detail.shape) scrolls with a speed")
        guard let element = detail.element else { continue }
        let sceneElement = try #require(scene.elements.first { $0.id == element }, "\(id): \(element)")
        // Only an event or a composed Element has events to answer.
        if detail.event != nil, case .continuous = sceneElement.timing {
            Issue.record("\(id): \(element) has no events")
        }
    }
}

/// A wall's window closes under the middle layer, so no gap shows below the window. The window has no bars, so the
/// caption has a clear wall behind it (owner's answer, 2026-12-05).
@Test(arguments: sceneIDs)
func aFarRidgeThatRisesAboveTheLandBoxEndsBelowTheMiddleRidge(_ id: String) throws {
    let ridges = try art(id).ridges
    guard let top = ridges[0].map(\.y).min(), top < 0 else { return }
    let lowest = { (ridge: [CGPoint]) in ridge.map(\.y).max() ?? 0 }

    #expect(lowest(ridges[0]) >= lowest(ridges[1]) + 8, "\(id)")
    #expect(!ridges[0].contains { $0.x > 24 && $0.x < 369 }, "\(id): no window bars")
}

@Test func eachRecordedSceneShowsOnlyAFewDetailsAndNoiseShowsNone() throws {
    for id in sceneIDs {
        let count = try art(id).details.filter { $0.element != nil }.count
        if id == "noise" { #expect(count == 0) } else { #expect((1...4).contains(count), "\(id)") }
    }
}

@Test func lofiShowsATurntableThatAnswersTheDrums() throws {
    let turntable = try #require(try art("lofi").details.first { $0.element == "drums" })

    #expect(turntable.shape == "turntable")
    #expect(turntable.event != nil)
}

@Test func trainRideShowsTheTrainOnTheMiddleLand() throws {
    let train = try #require(try art("train").details.first { $0.shape == "paper train" })

    #expect(train.layer == 1)
}

@Test func trainRideScrollsItsLandAndPolesPastAParkedTrainThatDips() throws {
    let art = try art("train")
    let poles = try #require(art.details.first { $0.shape == "telegraph poles" })
    let train = try #require(art.details.first { $0.shape == "paper train" })

    #expect(art.scroll == [2, 9, 24])
    #expect(poles.motion == .scroll && poles.speed == 70)
    #expect(train.motion == nil && train.event == .dip)
}

@Test func aSceneWithNoScrollKeepsItsLandStill() throws {
    let art = try art("forest")

    #expect(art.scroll == nil)
    #expect(art.details.allSatisfy { $0.motion != .scroll && $0.speed == nil })
}

@Test func aColourReadsWithAndWithoutItsOpacity() {
    #expect(ArtColor(hex: "#ff8000") == ArtColor(red: 1, green: 128.0 / 255, blue: 0))
    #expect(ArtColor(hex: "#ff800080")?.alpha == 128.0 / 255)
    #expect(ArtColor(hex: "ff8000") == nil)
    #expect(ArtColor(hex: "#ff80") == nil)
}

@Test func pathDataReadsTheCommandsOfThePort() throws {
    let path = try PathData.path("M-1 2L3 -4.5C1 1 2 2 3 3Q4 4 5 5Z")

    #expect(path.boundingRect.minX == -1)
    #expect(path.boundingRect.minY == -4.5)
    #expect(throws: PathData.Failure.self) { try PathData.path("M1 2L3") }
    #expect(throws: PathData.Failure.self) { try PathData.path("M1 2A3 3 0 0 1 4 4") }
}

/// The kalimba's tines hop with the kalimba layer over a still body, and a lantern glows with the pad.
@Test func kalimbaShowsTinesThatHopAndALanternThatGlowsWithThePad() throws {
    let details = try art("kalimba").details
    let tines = try #require(details.first { $0.element == "kalimba" })
    let body = try #require(details.first { $0.shape == "kalimba" })
    let lantern = try #require(details.first { $0.element == "pad" })

    #expect(tines.event == .hop && body.element == nil && body.event == nil)
    #expect(tines.layer == body.layer && tines.x == body.x && tines.y == body.y && tines.size == body.size)
    #expect(details.firstIndex { $0.shape == "kalimba" }! < details.firstIndex { $0.element == "kalimba" }!)
    #expect(lantern.motion == .breathe && lantern.event == .pulse && !lantern.glows.isEmpty)
}

/// A temple bell pulses with the bells under a still frame, and a low moon glows with the pads.
@Test func driftShowsABellThatPulsesWithTheBellsAndAMoonThatGlowsWithThePads() throws {
    let details = try art("drift").details
    let bell = try #require(details.first { $0.element == "bells" })
    let frame = try #require(details.first { $0.shape == "bell frame" })
    let moon = try #require(details.first { $0.element == "pad" })

    #expect(bell.event == .pulse && frame.element == nil && frame.event == nil)
    #expect(bell.layer == frame.layer && bell.x == frame.x && bell.y == frame.y && bell.size == frame.size)
    #expect(details.firstIndex { $0.shape == "bell frame" }! < details.firstIndex { $0.element == "bells" }!)
    #expect(moon.motion == .breathe && moon.event == .pulse && !moon.glows.isEmpty)
}

@Test func loungeShowsAVibraphoneThatHopsAndAGuitarThatNods() throws {
    let details = try art("lounge").details

    #expect(details.first { $0.element == "vibes" }?.event == .hop)
    #expect(details.first { $0.element == "guitar" }?.event == .nod)
}

@Test func jamShowsADrumKitThatJoltsAndAHornThatPulses() throws {
    let details = try art("jam").details

    #expect(details.first { $0.element == "drums" }?.event == .jolt)
    #expect(details.first { $0.element == "horn" }?.event == .pulse)
}

@Test(arguments: sceneIDs)
func eachScrollingRidgeEndsAtTheHeightAndSlopeItStartsWith(_ id: String) throws {
    let art = try art(id)
    guard art.scroll != nil else { return }
    let slope = { (a: CGPoint, b: CGPoint) in (b.y - a.y) / (b.x - a.x) }
    for ridge in art.ridges {
        let (first, second) = (ridge[0], ridge[1])
        let (beforeLast, last) = (ridge[ridge.count - 2], ridge[ridge.count - 1])

        #expect(abs(last.y - first.y) < 0.01, "\(id)")
        #expect(abs(slope(beforeLast, last) - slope(first, second)) < 0.05, "\(id)")
    }
}

@Test func anArtWhoseScrollDoesNotGiveEachRidgeASpeedDoesNotDecode() throws {
    let file = try JSONSerialization.jsonObject(with: Data(contentsOf: scenesFolder.appending(path: "train.json")))
    var art = try #require((file as? [String: Any])?["art"] as? [String: Any])
    art["scroll"] = [2, 9]
    let short = try JSONSerialization.data(withJSONObject: art)
    art["scroll"] = [2, 9, 24]
    let full = try JSONSerialization.data(withJSONObject: art)

    #expect(throws: DecodingError.self) { try JSONDecoder().decode(SceneArtSettings.self, from: short) }
    #expect(try JSONDecoder().decode(SceneArtSettings.self, from: full).scroll == [2, 9, 24])
}

/// An art with three flat ridges, no details and the JSON members `extra`.
private func artWith(_ extra: String) throws -> SceneArtSettings {
    let json = """
        {"palette": ["#202020", "#808080", "#e0e0e0"], "details": [],
         "ridges": [[[0, 100], [393, 100]], [[0, 150], [393, 150]], [[0, 200], [393, 200]]], \(extra)}
        """
    return try JSONDecoder().decode(SceneArtSettings.self, from: Data(json.utf8))
}

@Test func aSpotlightAndAWallLampDecodeTheirColourAndStrengthForEachPurpose() throws {
    let spot = try artWith(
        """
        "backWall": {"flatten": 0.6, "darken": [0.42, 0.42, 0.2], "light": {"kind": "spotlight",
          "color": ["#ffd58a", "#fff1c4", "#8ea2ff"], "strength": [1, 1, 0.5], "cone": [1, 1, 0.55]}}
        """)
    let wallLamp = try artWith(
        """
        "backWall": {"flatten": 0.6, "darken": 0.42, "light": {"kind": "wallLamp",
          "color": ["#ffcf87", "#ffe4ad", "#f2b66c"], "strength": [1, 1, 0.55]}}
        """)
    let spotWall = try #require(spot.backWall)
    let wallLampWall = try #require(wallLamp.backWall)

    #expect(spotWall.flatten == 0.6)
    #expect(spotWall.darken == PerLook(PerPurpose(relax: 0.42, focus: 0.42, sleep: 0.2)))
    #expect(spotWall.light.kind == .spotlight)
    #expect(spotWall.light.color[.focus] == ArtColor(hex: "#fff1c4"))
    #expect(spotWall.light.color[.sleep] == ArtColor(hex: "#8ea2ff"))
    #expect(spotWall.light.strength == PerPurpose(relax: 1, focus: 1, sleep: 0.5))
    #expect(spotWall.light.cone == PerPurpose(relax: 1, focus: 1, sleep: 0.55))
    #expect(wallLampWall.light.kind == .wallLamp)
    #expect(wallLampWall.light.color[.relax] == ArtColor(hex: "#ffcf87"))
    #expect(wallLampWall.light.strength[.sleep] == 0.55)
    #expect(wallLampWall.light.cone == nil)
}

@Test func oneDarkenValueAppliesToAllThreePurposes() throws {
    let art = try artWith(
        """
        "backWall": {"flatten": 0.6, "darken": 0.3, "light": {"kind": "wallLamp", "color": "#ffcf87", "strength": 1}}
        """)

    #expect(art.backWall?.darken == PerLook(PerPurpose(0.3)))
}

@Test func aDarkenAndAToneCanDifferInEachLookAndGoTowardWhite() throws {
    let art = try artWith(
        """
        "backWall": {"flatten": 0.6, "darken": {"light": [0.3, -0.2, 0.1], "dark": [0.5, 0.4, 0.1]},
          "light": {"kind": "wallLamp", "color": "#ffcf87", "strength": 1}},
        "farTone": {"light": [0.4, 0, 0.1], "dark": -0.25}
        """)
    let darken = try #require(art.backWall?.darken)
    let tone = try #require(art.farTone)
    let grey = ArtColor(red: 0.5, green: 0.5, blue: 0.5)

    #expect(darken[.focus, .light] == -0.2 && darken[.focus, .dark] == 0.4 && darken[.sleep, .sleep] == 0.1)
    #expect(tone[.relax, .light] == 0.4 && tone[.relax, .dark] == -0.25)
    #expect(grey.toned(-0.5) == ArtColor(red: 0.75, green: 0.75, blue: 0.75))
    #expect(grey.toned(0.5) == ArtColor(red: 0.25, green: 0.25, blue: 0.25))
}

@Test func aWallLampWithAConeAndASpotlightWithNoConeDoNotDecode() {
    #expect(throws: DecodingError.self) {
        try artWith(
            """
            "backWall": {"flatten": 0.6, "darken": 0.42,
              "light": {"kind": "wallLamp", "color": "#ffcf87", "strength": 1, "cone": 1}}
            """)
    }
    #expect(throws: DecodingError.self) {
        try artWith(
            """
            "backWall": {"flatten": 0.6, "darken": 0.42, "light": {"kind": "spotlight", "color": "#ffd58a", "strength": 1}}
            """)
    }
}

@Test func aCityDecodesItsRidgeAndItsColourMix() throws {
    let art = try artWith(
        """
        "city": {"ridge": [[0, 112], [22, 112], [22, 96], [393, 96]], "skyMix": 0.55, "darken": 0.12}
        """)
    let city = try #require(art.city)

    #expect(city.ridge.count == 4 && city.ridge[2] == CGPoint(x: 22, y: 96))
    #expect(city.skyMix == 0.55 && city.darken == 0.12)
}

@Test func onlyTheRoomsWithNoWindowHaveABackWallAndOnlyLofiHasACity() throws {
    for id in sceneIDs {
        let art = try art(id)

        #expect((art.backWall != nil) == ["jam", "lounge"].contains(id), "\(id)")
        #expect((art.city != nil) == (id == "lofi"), "\(id)")
    }
}

/// A detail's place in phone points: its layer, x and y.
private func place(_ shape: String, in art: SceneArtSettings) throws -> (layer: Int, x: Double, y: Double) {
    let detail = try #require(art.details.first { $0.shape == shape }, "\(shape)")
    return (detail.layer, detail.x * SceneArtSettings.phone.width, detail.y * SceneArtSettings.phone.height)
}

/// Whether a detail stands in `layer` at (x, y) in phone points, within 0.1 pt.
private func stands(_ shape: String, in art: SceneArtSettings, layer: Int, x: Double, y: Double) throws -> Bool {
    let at = try place(shape, in: art)
    return at.layer == layer && abs(at.x - x) < 0.1 && abs(at.y - y) < 0.1
}

@Test func jamIsThreeRisersWithASpotlightAndTheDrumKitOnTheMiddleRiser() throws {
    let art = try art("jam")
    let far: [CGPoint] = [
        (0, 146), (30, 146), (30, 128), (58, 128), (58, 112), (335, 112), (335, 128), (363, 128), (363, 146),
        (393, 146),
    ].map { CGPoint(x: $0.0, y: $0.1) }
    let light = try #require(art.backWall?.light)

    #expect(art.ridges[0] == far)
    #expect(art.ridges[1].count == 6 && art.ridges[2].count == 4)
    #expect(light.kind == .spotlight)
    #expect(
        light.color
            == PerPurpose(
                relax: ArtColor(hex: "#ffd58a")!, focus: ArtColor(hex: "#fff1c4")!, sleep: ArtColor(hex: "#8ea2ff")!))
    #expect(light.strength == PerPurpose(relax: 1, focus: 1, sleep: 0.5))
    #expect(light.cone == PerPurpose(relax: 0.2, focus: 0.75, sleep: 0.55))
    #expect(art.backWall?.flatten == 0.6)
    #expect(try stands("drum kit", in: art, layer: 1, x: 130, y: 636))
    #expect(try stands("saxophone", in: art, layer: 2, x: 283, y: 678))
}

/// In the iPhone player, the 72 pt play button sits at the middle of the screen, from x 160.5 to 232.5, and the
/// details that ride the panel stand at their anchors: the grounded near details and the details that follow them.
/// Each stays 4 pt to the side of the button.
@Test(arguments: sceneIDs)
func noDetailOnThePanelComesWithinFourPointsOfThePlayButton(_ id: String) throws {
    let width = SceneArtSettings.phone.width
    let button = (width - PanelLayout.playDiameter) / 2...(width + PanelLayout.playDiameter) / 2
    let details = try art(id).details
    let anchors = PaperGeometry.panelAnchors(details, width: width) { _ in 0 }
    #expect(anchors.keys.sorted() == details.indices.filter { PanelLand.ridesPanel(details[$0]) })
    for (index, anchor) in anchors {
        let detail = details[index]
        let left = anchor.x + detail.bounds.minX * detail.size
        let right = anchor.x + detail.bounds.maxX * detail.size

        #expect(right <= button.lowerBound - 4 || left >= button.upperBound + 4, "\(id): \(detail.shape)")
    }
}

@Test func loungeIsASideboardASofaAndASmallStageWithAWallLamp() throws {
    let art = try art("lounge")
    let light = try #require(art.backWall?.light)

    #expect(art.ridges.map(\.count) == [54, 45, 4])
    #expect(light.kind == .wallLamp && light.cone == nil)
    // The left table lamp stands at x 170, clear of the caption's play circle.
    #expect(art.ridges[0].filter { $0.y == 86 }.map(\.x) == [164, 176, 330, 342])
    #expect(
        light.color
            == PerPurpose(
                relax: ArtColor(hex: "#ffcf87")!, focus: ArtColor(hex: "#ffe4ad")!, sleep: ArtColor(hex: "#f2b66c")!))
    #expect(light.strength == PerPurpose(relax: 1, focus: 1, sleep: 0.55))
    #expect(try stands("nylon guitar", in: art, layer: 2, x: 79, y: 676))
    #expect(try stands("vibraphone", in: art, layer: 1, x: 300, y: 656))
}

/// The lowest point of a ridge: for a window wall, the window's lower edge.
private func lowest(_ ridge: [CGPoint]) -> Double {
    ridge.map { Double($0.y) }.max() ?? 0
}

@Test func lofiIsABedroomDeskWithTheCityBehindTheWindow() throws {
    let art = try art("lofi")
    let city = try #require(art.city)

    #expect(city.ridge.count == 32)
    #expect(city.skyMix == 0.55 && city.darken == 0.12)
    #expect(lowest(art.ridges[0]) == 144)
    #expect(art.ridges[0].map { Double($0.y) }.min() == BackWallView.homeTop)
    #expect(art.ridges[1].count == 45 && art.ridges[2] == [CGPoint(x: 0, y: 206), CGPoint(x: 393, y: 206)])
    #expect(try stands("turntable", in: art, layer: 2, x: 79, y: 678))
    #expect(try stands("eighth notes", in: art, layer: 1, x: 283, y: 560))
}

/// The window of a wall: its top and its lower edge.
private func window(_ wall: [CGPoint]) -> (top: Double, edge: Double) {
    let inside = wall.filter { (24...369).contains($0.x) }
    return (inside.map { Double($0.y) }.min() ?? 0, lowest(wall))
}

@Test func libraryIsAReadingRoomWithTheBooksOnTheTable() throws {
    let art = try art("library")
    let file = try String(contentsOf: scenesFolder.appending(path: "library.json"), encoding: .utf8)

    #expect(!file.contains("\"window\""))
    #expect(window(art.ridges[0]) == (-290, 118))
    // The shelves stand 18 pt lower than the page's, so their top clears the caption.
    #expect(lowest(art.ridges[1]) == 110)
    #expect(art.ridges[1].count == 99 && art.ridges[2] == [CGPoint(x: 0, y: 206), CGPoint(x: 393, y: 206)])
    #expect(try stands("book stack", in: art, layer: 2, x: 330.12, y: 678))
    #expect(try stands("open book", in: art, layer: 2, x: 330.12, y: 641))
}

/// The open book lies on the book stack on Home, and in the player it follows the stack on the panel.
@Test func libraryOpenBookRestsOnTheBookStack() throws {
    let details = try art("library").details
    let stack = try #require(details.firstIndex { $0.shape == "book stack" })
    let book = try #require(details.firstIndex { $0.shape == "open book" })
    let anchors = PaperGeometry.panelAnchors(details, width: 393) { _ in 2 }

    #expect(details[book].follows == details[stack].element)
    #expect(stack < book)
    let lifted = try #require(anchors[book])
    #expect(abs(lifted.x - anchors[stack]!.x) < 0.001 && abs(lifted.y - (anchors[stack]!.y - 37)) < 0.1)
}

@Test func cafeIsACafeRoomWithTheCupAndTheEspressoMachineOnTheCounter() throws {
    let art = try art("cafe")
    let file = try String(contentsOf: scenesFolder.appending(path: "cafe.json"), encoding: .utf8)

    #expect(!file.contains("\"window\""))
    #expect(window(art.ridges[0]) == (-280, 132))
    #expect(art.ridges[1].count == 90 && art.ridges[2] == [CGPoint(x: 0, y: 202), CGPoint(x: 393, y: 202)])
    #expect(try stands("cup and saucer", in: art, layer: 2, x: 58.95, y: 674))
    #expect(try stands("espresso machine", in: art, layer: 2, x: 334.05, y: 674))
}
