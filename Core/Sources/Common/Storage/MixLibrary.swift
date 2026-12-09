import Foundation
import Observation
import SwiftData

/// The listener's named Mixes as Home and My mixes show them. It reads the store again after each change it makes.
@MainActor @Observable
public final class MixLibrary {
    /// A named Mix: a Scene with the changes the listener saved under a name.
    public struct Mix: Identifiable, Equatable, Sendable {
        public let id: UUID
        public var name: String
        public let sceneID: String
        let changes: SceneChanges
    }

    /// Every named Mix, oldest first.
    public private(set) var mixes: [Mix] = []

    @ObservationIgnored let context: ModelContext

    public init(context: ModelContext = Storage.container.mainContext) {
        self.context = context
        reload()
    }

    /// The Mixes of one Scene, oldest first.
    public func mixes(of scene: String) -> [Mix] {
        mixes.filter { $0.sceneID == scene }
    }

    /// The Mixes whose Scene is in `scenes`, oldest first. A build without the recordings hides the recorded scenes, and
    /// with them their Mixes.
    public func mixes(among scenes: [SceneSummary]) -> [Mix] {
        let shown = Set(scenes.map(\.id))
        return mixes.filter { shown.contains($0.sceneID) }
    }

    /// The Mix with `id`. Nil after it was deleted.
    public func mix(_ id: UUID?) -> Mix? {
        mixes.first { $0.id == id }
    }

    /// The name that Save suggests for a new Mix of the Scene called `title`, such as "Forest 2".
    public func suggestedName(for title: String) -> String {
        MixName.suggested(for: title, taken: mixes.map(\.name))
    }

    /// Saves `changes` of `scene` as a Mix called `name`. Returns nil when the store could not save it.
    @discardableResult
    func save(_ changes: SceneChanges, of scene: String, named name: String) -> Mix? {
        let stored = NamedMix(name: name, sceneID: scene, changes: changes)
        context.insert(stored)
        guard commit("save the Mix \(name)") else { return nil }
        return mix(stored.id)
    }

    public func rename(_ id: UUID, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let stored = stored(id) else { return }
        stored.name = name
        commit("rename the Mix")
    }

    public func delete(_ id: UUID) {
        guard let stored = stored(id) else { return }
        context.delete(stored)
        commit("delete the Mix")
    }

    private func stored(_ id: UUID) -> NamedMix? {
        var fetch = FetchDescriptor<NamedMix>(predicate: #Predicate { $0.id == id })
        fetch.fetchLimit = 1
        return try? context.fetch(fetch).first
    }

    /// Saves the store and reads the Mixes again. Returns false when the save failed.
    @discardableResult
    private func commit(_ action: String) -> Bool {
        defer { reload() }
        do {
            try context.save()
            return true
        } catch {
            Storage.log.error("Could not \(action, privacy: .public): \(error, privacy: .public)")
            context.rollback()
            return false
        }
    }

    func reload() {
        do {
            let stored = try context.fetch(FetchDescriptor<NamedMix>(sortBy: [SortDescriptor(\.created)]))
            mixes = stored.map { Mix(id: $0.id, name: $0.name, sceneID: $0.sceneID, changes: $0.changes) }
        } catch {
            Storage.log.error("Could not read the Mixes: \(error, privacy: .public)")
        }
    }
}
