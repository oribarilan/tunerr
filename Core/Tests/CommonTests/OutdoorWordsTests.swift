import Conductor
import Foundation
import Testing

@testable import Common

/// The Scenes with open land, whose sun shines behind the words on Home and in the player.
let outdoorScenes = sceneIDs.filter { !indoorScenes.contains($0) }

/// The bands of words that stand nearest the sun or the moon.
private let nearTheSun: Set = ["kind row", "swipe hint", "Section"]

/// Today's ink reads near the sun or the moon over every outdoor Scene, in every Purpose and look, with the glow and
/// the grain: the kind row and the swipe hint on Home and the player's Section keep 4.5:1 on each iPhone.
@MainActor
@Test(arguments: outdoorScenes)
func whiteTextReadsNearTheSun(_ id: String) throws {
    let settings = try SceneArtSettings.load(file: scenesFolder.appending(path: "\(id).json"))
    for (purpose, look) in indoorLooks {
        for phone in Phone.all {
            let low = try IndoorWords.measure(settings, purpose, look, on: phone, onWall: false).filter {
                nearTheSun.contains($0.band.name) && $0.contrast < 4.5
            }
            #expect(
                low.isEmpty,
                "\(id) \(purpose) \(look) \(Int(phone.size.height)): \(low.map { ($0.band.name, $0.contrast) })")
        }
    }
}
