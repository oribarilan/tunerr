import Conductor
import CoreGraphics
import PlayerLayout
import Testing

@testable import Common

@Test func inTheMenuCardTheSunAndTheMoonStandInTheSkyAboveTheLand() {
    let scale = CardArt.scale
    let screen = CGSize(width: MenuLayout.cardWidth / scale, height: MenuLayout.cardHeight / scale)
    let landTop = MenuLayout.cardHeight * (1 - MenuLayout.landShare)
    for purpose in [Purpose.relax, .focus, .sleep] {
        let centre = PaperGeometry.Arc.player.centre(angle: PurposeSky.of(purpose).angle, in: screen)
        let x = centre.x * scale
        let y = centre.y * scale
        #expect(x > 0 && x < MenuLayout.cardWidth, "\(purpose)")
        #expect(y > 0 && y < landTop, "\(purpose)")
    }
}

@Test func theCardsNearCrestLiesInItsLandBelowTheLandsTop() {
    let landTop = MenuLayout.cardHeight * (1 - MenuLayout.landShare)
    #expect(landTop < MenuLayout.crest)
    #expect(MenuLayout.crest < MenuLayout.cardHeight)
}

@Test func theMenuCardsPlayButtonSitsInsideTheCardRightOfTheWords() {
    let radius = MenuLayout.playDiameter / 2
    let centreY = MenuLayout.crest - MenuLayout.playAboveCrest
    #expect(centreY + radius <= MenuLayout.cardHeight)
    #expect(MenuLayout.playX + radius <= MenuLayout.cardWidth)
    #expect(MenuLayout.playX - radius > MenuLayout.cardWidth / 2)
}

@MainActor @Test func theCardArtIsDrawnOnceForEachSceneAndPurpose() throws {
    let relax = SceneArt(settings: nil, purpose: .relax, look: .light)
    let first = try #require(CardArtCache.image(scene: "test", art: relax, scale: 1))
    let again = try #require(CardArtCache.image(scene: "test", art: relax, scale: 1))
    let focus = try #require(
        CardArtCache.image(scene: "test", art: SceneArt(settings: nil, purpose: .focus, look: .light), scale: 1))

    #expect(first === again)
    #expect(first !== focus)
    #expect(first.width == Int(MenuLayout.cardWidth))
}

@MainActor @Test func theCardsDetailsStandLargerWhileThePlayersArtKeepsItsSizes() throws {
    let settings = try SceneArtSettings.load(file: scenesFolder.appending(path: "forest.json"))
    let player = SceneArt(settings: settings, purpose: .relax, look: .light)
    let card = player.withDetails(scaledBy: MenuLayout.cardDetailScale)

    #expect(player.settings?.details.map(\.size) == settings.details.map(\.size))
    #expect(card.settings?.details.map(\.size) == settings.details.map { $0.size * MenuLayout.cardDetailScale })
    #expect(card.settings?.details.map(\.x) == settings.details.map(\.x))
    #expect(card.settings?.ridges == settings.ridges)
}
