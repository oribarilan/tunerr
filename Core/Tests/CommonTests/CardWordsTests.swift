import Conductor
import Foundation
import PlayerLayout
import SwiftUI
import Testing

@testable import Common

enum CardWords {
    /// The right edge of the card's words: they stop 4 pt left of the play button.
    static let right = MenuLayout.playX - MenuLayout.playDiameter / 2 - 4

    /// The Mac card's words, in card points: the Purpose label, the Scene name and the Section, from 9 pt below the
    /// card's top down to `MenuLayout.cardWordsBottom`. A long name reaches `right`.
    static let bands = [
        WordBand(name: "card Purpose label", top: 9, bottom: 22, left: 12, right: right, small: true),
        WordBand(name: "card Scene name", top: 23, bottom: 51, left: 12, right: right, small: false),
        WordBand(name: "card Section", top: 52, bottom: 66, left: 12, right: right, small: true),
    ]

    /// The card's art, as `CardArt` draws it while the Scene plays.
    @MainActor
    static func image(_ art: SceneArt) throws -> Rendered {
        let view = CardArt.scaled(art: art, events: [:], playing: false)
        return try Rendered(
            view.environment(\.colorScheme, art.look.scheme),
            size: CGSize(width: MenuLayout.cardWidth, height: MenuLayout.cardHeight))
    }

    /// The card's bands whose contrast with its ink is below what they need, or below `needed` when it is given.
    @MainActor
    static func failures(
        _ settings: SceneArtSettings, _ purpose: Purpose, _ look: PlayerLook, needed: Double? = nil
    ) throws -> [String] {
        let art = SceneArt(settings: settings, purpose: purpose, look: look)
        let image = try image(art)
        let ink = IndoorWords.ink(art)
        return bands.compactMap { band in
            guard let value = IndoorWords.contrast(image, band, bottom: band.bottom, ink: ink, square: 4),
                value < needed ?? band.needed
            else { return nil }
            return "\(band.name) \(String(format: "%.2f", value))"
        }
    }
}

/// The sun, or a room's light, stays below the card's words, so each band keeps 4.5:1 in every Purpose and look over
/// every Scene with no window wall behind the words. The soft Relax and Focus glow keeps the light Relax Section there.
@MainActor
@Test(arguments: sceneIDs)
func theCardsWordsReadOverTheSun(_ id: String) throws {
    let settings = try SceneArtSettings.load(file: scenesFolder.appending(path: "\(id).json"))
    guard settings.window == nil else { return }
    for (purpose, look) in indoorLooks {
        let failures = try CardWords.failures(settings, purpose, look, needed: 4.5)
        #expect(failures.isEmpty, "\(id) \(purpose) \(look): \(failures)")
    }
}
