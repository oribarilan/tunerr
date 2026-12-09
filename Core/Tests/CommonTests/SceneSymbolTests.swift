import Foundation
import Testing

@testable import Common

#if os(macOS)
    import AppKit
#endif

@Test func everyBundledSceneHasASymbol() throws {
    let catalog = try SceneCatalog(folder: scenesFolder)
    #expect(catalog.scenes.count == sceneIDs.count)
    for scene in catalog.scenes {
        #expect(!scene.symbol.isEmpty, "\(scene.id) has no symbol")
    }
}

#if os(macOS)
    @Test func theSystemKnowsEverySceneSymbol() throws {
        for scene in try SceneCatalog(folder: scenesFolder).scenes {
            #expect(
                NSImage(systemSymbolName: scene.symbol, accessibilityDescription: nil) != nil,
                "\(scene.id): \(scene.symbol) is not a system symbol")
        }
    }
#endif
