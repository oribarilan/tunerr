import Conductor
import CoreGraphics
import PlayerLayout
import SwiftUI
import Testing

@testable import Common

/// The Scenes with a window in their far wall.
let windowScenes = ["lofi", "library", "cafe"]

/// The iPhones: width, height and top inset, in points.
let iPhones: [(width: Double, height: Double, inset: Double)] = [(393, 852, 59), (402, 874, 62), (440, 956, 62)]

private func windowArt(_ id: String, purpose: Purpose = .relax, wordsBottom: Double?) throws -> SceneArt {
    var art = SceneArt(
        settings: try SceneArtSettings.load(file: scenesFolder.appending(path: "\(id).json")), purpose: purpose,
        look: .light)
    art.wordsBottom = wordsBottom
    return art
}

/// The window's top in screen points.
private func windowTop(_ art: SceneArt, screenHeight: Double) throws -> Double {
    PaperGeometry.landTop(screenHeight: screenHeight) + (try #require(art.windowTop(screenHeight: screenHeight)))
}

/// The window stays where the Scene file puts it unless the words reach it; then its top moves down, and the ridge
/// moves its top corners with it.
@Test func theWindowMovesDownOnlyWhereTheWordsReachIt() throws {
    let free = try windowArt("lofi", wordsBottom: 100)
    let reached = try windowArt("lofi", wordsBottom: 230)

    #expect(free.windowTop(screenHeight: 852) == -280)
    #expect(free.ridge(0, screenHeight: 852) == free.settings?.ridges[0])
    #expect(reached.windowTop(screenHeight: 852) == 230 + SceneArt.windowGap - 470)
    #expect(reached.ridge(0, screenHeight: 852)?.filter { $0.y == -232 }.map(\.x) == [369, 24])
    #expect(try windowArt("jam", wordsBottom: 230).windowTop(screenHeight: 852) == nil)
}

/// The far layer draws the moved window: wall just above its new top, and the sky through it just below.
@MainActor
@Test func theFarLayerDrawsTheWindowBelowTheWords() throws {
    let art = try windowArt("library", wordsBottom: ListenLayout.wordsBottom(kindRowY: 175))
    let top = Int(try windowTop(art, screenHeight: 852))
    let image = try Rendered(LandLayerView(art: art, layer: 0, size: SceneArtSettings.phone))

    #expect(top > 180)
    #expect(image.alpha(x: 200, y: top - 2) > 0.99)
    #expect(image.alpha(x: 200, y: top + 2) < 0.01)
}

#if canImport(AppKit)
    import AppKit

    /// The height of one line of the system font of `size` and `weight`, in the serif design if `serif`.
    func lineHeight(size: Double, weight: NSFont.Weight, serif: Bool = false) -> Double {
        var font = NSFont.systemFont(ofSize: size, weight: weight)
        if serif, let descriptor = font.fontDescriptor.withDesign(.serif) {
            font = NSFont(descriptor: descriptor, size: size) ?? font
        }
        return (font.ascender - font.descender + font.leading).rounded(.up)
    }

    /// The bottom of the player's Section: the Scene name in the large title and the Section in the callout style,
    /// at the default text size and two sizes larger.
    private let playerHeadBottoms: [Double] = [(34.0, 16.0), (36, 17), (38, 18)].map { title, callout in
        PanelLayout.headTop + lineHeight(size: title, weight: .semibold, serif: true) + 6
            + lineHeight(size: callout, weight: .medium)
    }

    /// The window's top stays below every word on Home and in the player, on each iPhone, at the default text size
    /// and two sizes larger.
    @Test(arguments: windowScenes)
    func theWindowTopStaysBelowEveryWord(_ id: String) throws {
        for phone in iPhones {
            let kindRowY = ListenLayout.kindRowMiddle(topInset: phone.inset)
            let home = try windowArt(id, wordsBottom: ListenLayout.wordsBottom(kindRowY: kindRowY))

            #expect(try windowTop(home, screenHeight: phone.height) >= kindRowY + 14 + SceneArt.windowGap, "\(id)")
            for headBottom in playerHeadBottoms {
                let player = try windowArt(id, wordsBottom: headBottom)
                #expect(try windowTop(player, screenHeight: phone.height) >= headBottom + SceneArt.windowGap, "\(id)")
            }
        }
    }

    /// In the window Scenes the sun and the moon show whole inside the window, between its sides and below its top,
    /// on Home and in the player, on each iPhone.
    @Test(arguments: windowScenes)
    func theSunAndTheMoonStayInsideTheWindow(_ id: String) throws {
        let settings = try windowArt(id, wordsBottom: nil).settings
        let sides = try #require(settings).ridges[0].filter { $0.y < 0 }.map { Double($0.x) }
            .filter { (0...393).contains($0) }
        let (left, right) = (try #require(sides.min()), try #require(sides.max()))
        let radius = PaperSky.sunRadius

        #expect(settings?.sunAngle == PerPurpose(relax: 141, focus: 90, sleep: 39))
        for phone in iPhones {
            let size = CGSize(width: phone.width, height: phone.height)
            let scale = phone.width / SceneArtSettings.phone.width
            let kindRowY = ListenLayout.kindRowMiddle(topInset: phone.inset)
            for purpose in Purpose.allCases {
                let home = try windowArt(
                    id, purpose: purpose, wordsBottom: ListenLayout.wordsBottom(kindRowY: kindRowY))
                let player = try windowArt(id, purpose: purpose, wordsBottom: playerHeadBottoms[0])
                let suns = [
                    (home, PaperGeometry.Arc.home, Optional(kindRowY)), (player, PaperGeometry.Arc.player, nil),
                ]
                for (art, arc, row) in suns {
                    let floor = art.sunFloor(screenHeight: phone.height)
                    let sun = PaperGeometry.skyBodyCentre(
                        angle: art.sky.angle, arc: arc, in: size, kindRowY: row, floor: floor)
                    let label = "\(id) \(purpose) \(phone.height) \(arc == .home ? "Home" : "player")"

                    #expect(sun.x - radius >= left * scale && sun.x + radius <= right * scale, "\(label)")
                    #expect(sun.y - radius >= (try windowTop(art, screenHeight: phone.height)), "\(label)")
                }
            }
        }
    }

    /// On the Mac card, the words fit above `MenuLayout.cardWordsBottom`, and the window's top and the sun stay below
    /// it.
    @Test(arguments: windowScenes)
    func theCardsWindowStaysBelowTheCardsWords(_ id: String) throws {
        // The Purpose label, the Scene name and the Section, from the card's top padding.
        let words =
            9 + lineHeight(size: 10, weight: .semibold) + 1 + lineHeight(size: 22, weight: .semibold, serif: true) + 1
            + lineHeight(size: 11, weight: .medium)
        let scale = CardArt.scale
        let size = CGSize(width: MenuLayout.cardWidth / scale, height: MenuLayout.cardHeight / scale)
        #expect(words <= MenuLayout.cardWordsBottom - 2)

        for purpose in Purpose.allCases {
            let art = try windowArt(id, purpose: purpose, wordsBottom: MenuLayout.cardWordsBottom / scale)
            let top = try windowTop(art, screenHeight: size.height) * scale
            let sun = PaperGeometry.skyBodyCentre(
                angle: art.sky.angle, arc: .player, in: size, floor: art.sunFloor(screenHeight: size.height))

            #expect(top >= MenuLayout.cardWordsBottom, "\(id) \(purpose)")
            #expect((sun.y - PaperSky.sunRadius) * scale >= top, "\(id) \(purpose)")
        }
    }

    /// The card's drawn art puts the far wall, not the sky, behind the lowest words.
    @MainActor
    @Test func theCardDrawsTheWallBehindItsWords() throws {
        let art = try windowArt("lofi", wordsBottom: nil)
        let card = CGSize(width: MenuLayout.cardWidth, height: MenuLayout.cardHeight)
        let image = try Rendered(CardArt.scaled(art: art, events: [:], playing: false), size: card)
        let wall = art.paper(0)

        #expect(near(image.color(x: 150, y: Int(MenuLayout.cardWordsBottom) - 2), wall, within: 0.06))
        #expect(!near(image.color(x: 150, y: Int(MenuLayout.cardWordsBottom) + 4), wall, within: 0.06))
    }
#endif
