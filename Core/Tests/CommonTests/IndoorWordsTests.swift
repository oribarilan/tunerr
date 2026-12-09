import Conductor
import CoreGraphics
import Foundation
import PlayerLayout
import SwiftUI
import Testing

@testable import Common

/// The indoor Scenes, whose words sit on a wall.
let indoorScenes = ["jam", "lounge", "lofi", "library", "cafe"]

/// The looks of each Purpose: light and dark, and Sleep's night.
let indoorLooks: [(Purpose, PlayerLook)] = [
    (.relax, .light), (.relax, .dark), (.focus, .light), (.focus, .dark), (.sleep, .sleep),
]

/// A band of words on Home, in the player or on the Mac card, in screen points from the top left, from `left` to
/// `right` across. Small text needs 4.5:1 with what lies behind it; a band of only large text needs 3:1.
struct WordBand {
    var name: String
    var top: Double
    var bottom: Double
    var left: Double
    var right: Double
    var small: Bool

    var needed: Double { small ? 4.5 : 3 }
}

/// An iPhone: its size and its top inset, in points.
struct Phone {
    var size: CGSize
    var inset: Double

    var kindRowY: Double { ListenLayout.kindRowMiddle(topInset: inset) }

    static let all = iPhones.map { Phone(size: CGSize(width: $0.width, height: $0.height), inset: $0.inset) }
}

enum IndoorWords {
    /// Home: the swipe hint, the Purpose words, the kind row and the caption's lines. The caption starts 24 pt from
    /// the left and ends 30 pt from the right; the hint's text follows its 40 pt play circle.
    static func home(_ phone: Phone) -> [WordBand] {
        let (width, words, kindRowY) = (phone.size.width, phone.inset + ListenLayout.purposeWordsTop, phone.kindRowY)
        let caption = phone.size.height - 424
        return [
            WordBand(
                name: "swipe hint", top: words + ListenLayout.swipeHintY - 8, bottom: words, left: width / 2 - 71,
                right: width / 2 + 71, small: true),
            WordBand(
                name: "Purpose words", top: words + 4, bottom: words + 56, left: width / 2 - 141,
                right: width / 2 + 141,
                small: false),
            WordBand(
                name: "kind row", top: kindRowY - 10, bottom: kindRowY + 10, left: 24, right: width - 24, small: true),
            WordBand(name: "caption kind line", top: caption, bottom: caption + 16, left: 24, right: 220, small: true),
            WordBand(
                name: "caption name", top: caption + 18, bottom: caption + 70, left: 24, right: width - 30,
                small: false),
            WordBand(
                name: "caption line", top: caption + 72, bottom: caption + 114, left: 24, right: width - 30,
                small: true),
            WordBand(
                name: "caption hint", top: caption + 120, bottom: caption + 162, left: 72, right: 160, small: true),
        ]
    }

    /// The player: the Purpose label, the Scene name and the Section, from the head's top.
    static func player(_ phone: Phone) -> [WordBand] {
        let top = PanelLayout.headTop
        return [
            WordBand(name: "Purpose label", top: top - 20, bottom: top - 4, left: 24, right: 300, small: true),
            WordBand(
                name: "Scene name", top: top, bottom: top + 42, left: 24, right: phone.size.width - 24, small: false),
            WordBand(name: "Section", top: top + 46, bottom: top + 68, left: 24, right: 300, small: true),
        ]
    }

    /// Today's ink of the words on Home and in the player.
    static func ink(_ art: SceneArt) -> ArtColor {
        HomeInk.home(art.purpose, dark: art.look == .dark).ink
    }

    /// The bottom of the wall behind the words, in screen points: the far layer's top under a back wall, or the
    /// window's top. Nil without a wall.
    static func wallBottom(_ art: SceneArt, screenHeight: Double) -> Double? {
        guard let settings = art.settings else { return nil }
        let landTop = PaperGeometry.landTop(screenHeight: screenHeight)
        if settings.backWall != nil { return landTop + (settings.ridges[0].map { Double($0.y) }.min() ?? 0) }
        return art.windowTop(screenHeight: screenHeight).map { landTop + $0 }
    }

    /// Home's art at rest, as `ListenSky`, `ListenLand` and `ListenGrain` draw it.
    @MainActor
    static func homeImage(_ art: SceneArt, _ phone: Phone) throws -> Rendered {
        let (size, kindRowY) = (phone.size, phone.kindRowY)
        let view = ZStack(alignment: .topLeading) {
            if let wall = art.settings?.backWall {
                BackWallView(
                    art: art, wall: wall, arc: .home, kindRowY: kindRowY,
                    above: BackWallView.homeAbove(screenHeight: size.height))
            } else {
                PaperSky(sky: art.sky, arc: .home, kindRowY: kindRowY, floor: art.sunFloor(screenHeight: size.height))
            }
            ForEach(0..<3, id: \.self) { LandLayerView(art: art, layer: $0, size: size) }
            if let cone = SpotlightCone.home(art: art, size: size, rise: 0, kindRowY: kindRowY) {
                SpotlightConeView(cone: cone, art: art, size: size)
            }
            GrainView()
        }
        return try Rendered(view.environment(\.colorScheme, art.look.scheme), size: size)
    }

    /// The player's art with the panel at rest.
    @MainActor
    static func playerImage(_ art: SceneArt, _ phone: Phone) throws -> Rendered {
        let view = PlayerArt(
            art: art, size: phone.size, lift: 0, crest: PanelLayout.crestY(screenHeight: phone.size.height, lift: 0),
            events: [:], playing: false)
        return try Rendered(view.environment(\.colorScheme, art.look.scheme), size: phone.size)
    }

    /// The lowest contrast of `ink` in a band, over 6 x 6 pt squares, so the grain's single pixels average out but a
    /// light or a detail still counts. The band stops at `bottom`.
    @MainActor
    static func contrast(_ image: Rendered, _ band: WordBand, bottom: Double, ink: ArtColor, square: Int = 6)
        -> Double?
    {
        let rows = stride(from: Int(band.top), through: Int(min(band.bottom, bottom)) - square, by: max(1, square / 2))
        var worst: Double?
        for y in rows {
            for x in stride(from: Int(band.left), through: Int(band.right) - square, by: max(1, square / 2)) {
                var sum = (0.0, 0.0, 0.0)
                for dy in 0..<square {
                    for dx in 0..<square {
                        let c = image.color(x: x + dx, y: y + dy)
                        sum = (sum.0 + c.red, sum.1 + c.green, sum.2 + c.blue)
                    }
                }
                let n = Double(square * square)
                let ratio = HomeInk.ratio(ink, ArtColor(red: sum.0 / n, green: sum.1 / n, blue: sum.2 / n))
                worst = min(worst ?? ratio, ratio)
            }
        }
        return worst
    }

    /// Each band with today's ink's lowest contrast there, on Home and in the player of `phone`. With `onWall`, only
    /// the bands on the wall count, down to the wall's bottom.
    @MainActor
    static func measure(
        _ settings: SceneArtSettings, _ purpose: Purpose, _ look: PlayerLook, on phone: Phone, onWall: Bool = true
    ) throws -> [(band: WordBand, contrast: Double)] {
        var homeArt = SceneArt(settings: settings, purpose: purpose, look: look)
        var playerArt = homeArt
        homeArt.wordsBottom = ListenLayout.wordsBottom(kindRowY: phone.kindRowY)
        playerArt.wordsBottom = player(phone).last?.bottom
        let ink = ink(homeArt)
        let surfaces = [
            (home(phone), homeArt, try homeImage(homeArt, phone)),
            (player(phone), playerArt, try playerImage(playerArt, phone)),
        ]
        return surfaces.flatMap { bands, art, image in
            bands.compactMap { band in
                let wall = wallBottom(art, screenHeight: phone.size.height)
                guard let bottom = onWall ? wall : band.bottom,
                    let value = contrast(image, band, bottom: bottom, ink: ink)
                else { return nil }
                return (band, value)
            }
        }
    }

    /// The bands on the wall whose contrast is below what they need, on any iPhone or on the Mac card.
    @MainActor
    static func failures(_ settings: SceneArtSettings, _ purpose: Purpose, _ look: PlayerLook) throws -> [String] {
        try Phone.all.flatMap { phone in
            try measure(settings, purpose, look, on: phone).filter { $0.contrast < $0.band.needed }.map {
                "\(Int(phone.size.height)) \($0.band.name) \(String(format: "%.2f", $0.contrast))"
            }
        } + CardWords.failures(settings, purpose, look)
    }
}

private func settings(_ id: String) throws -> SceneArtSettings {
    try SceneArtSettings.load(file: scenesFolder.appending(path: "\(id).json"))
}

/// The wall value that the Scene tunes for one Purpose and look, and the same art with another value there.
private func tuned(_ settings: SceneArtSettings, _ purpose: Purpose, _ look: PlayerLook) -> Double {
    settings.backWall?.darken[purpose, look] ?? settings.farTone?[purpose, look] ?? 0
}

private func with(_ value: Double, _ settings: SceneArtSettings) -> SceneArtSettings {
    var copy = settings
    if copy.backWall != nil {
        copy.backWall?.darken = PerLook(PerPurpose(value))
    } else {
        copy.farTone = PerLook(PerPurpose(value))
    }
    return copy
}

/// Today's ink reads on every indoor wall, with its lights and the grain, on each iPhone: 4.5:1 where small text sits
/// and 3:1 where only large text sits.
@MainActor
@Test(arguments: indoorScenes)
func todaysInkReadsOnEveryWall(_ id: String) throws {
    let settings = try settings(id)
    for (purpose, look) in indoorLooks {
        let failures = try IndoorWords.failures(settings, purpose, look)
        #expect(failures.isEmpty, "\(id) \(purpose) \(look): \(failures)")
    }
}

/// Each tuned wall is the smallest change from the design's value that reaches the targets: one step of 0.005 back
/// toward it misses them.
@MainActor
@Test(arguments: indoorScenes)
func eachWallIsTunedByTheSmallestChange(_ id: String) throws {
    let settings = try settings(id)
    let start = { (purpose: Purpose) in settings.backWall == nil ? 0 : purpose == .sleep ? 0.2 : 0.42 }
    for (purpose, look) in indoorLooks {
        let value = tuned(settings, purpose, look)
        guard abs(value - start(purpose)) > 0.0001 else { continue }
        let back = value + (start(purpose) > value ? 0.005 : -0.005)

        #expect(try !IndoorWords.failures(with(back, settings), purpose, look).isEmpty, "\(id) \(purpose) \(look)")
    }
}
