import Foundation
import SwiftData
import os

/// The app's store. Each app entry gives `container` to its views.
public enum Storage {
    static let models: [any PersistentModel.Type] = [SceneState.self, NamedMix.self, PlayRecord.self]
    static let log = Logger(subsystem: "app.tunerr", category: "Storage")

    /// The store on disk. If it cannot open, the app keeps its changes in memory for this launch only. In a debug
    /// build the launch argument `-emptyStore` starts with an empty store, so that UI tests do not depend on each other.
    @MainActor
    public static let container: ModelContainer = {
        do {
            let container = try ModelContainer(for: Schema(models))
            #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-emptyStore") {
                    for model in models { try container.mainContext.delete(model: model) }
                    try container.mainContext.save()
                }
            #endif
            return container
        } catch {
            log.error("Could not open the store: \(error, privacy: .public)")
            return inMemory()
        }
    }()

    /// A store that keeps nothing after the app quits.
    static func inMemory() -> ModelContainer {
        // An in-memory store with these models has nothing that can fail.
        try! ModelContainer(for: Schema(models), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }
}

/// Reads and writes the changes the app saves on its own for each Scene.
@MainActor
struct SceneStore {
    let context: ModelContext

    /// Nil when the Scene has no saved changes.
    func changes(of scene: String) -> SceneChanges? {
        state(of: scene)?.changes
    }

    func save(_ changes: SceneChanges, of scene: String) throws {
        let state =
            state(of: scene)
            ?? {
                let state = SceneState(sceneID: scene)
                context.insert(state)
                return state
            }()
        state.changes = changes
        state.updated = .now
        try context.save()
    }

    private func state(of scene: String) -> SceneState? {
        var fetch = FetchDescriptor<SceneState>(predicate: #Predicate { $0.sceneID == scene })
        fetch.fetchLimit = 1
        do {
            return try context.fetch(fetch).first
        } catch {
            Storage.log.error("Could not read the saved \(scene, privacy: .public): \(error, privacy: .public)")
            return nil
        }
    }
}
