/// Saves one Scene's changes once they have stayed the same for `quiet`, so that a slider drag writes once.
@MainActor
final class SceneSaver {
    private let scene: String
    private let store: SceneStore
    private let quiet: Duration
    /// The changes in the store, or the defaults when it holds none.
    private var saved: SceneChanges
    private var pending: SceneChanges?
    private(set) var timer: Task<Void, Never>?

    init(scene: String, store: SceneStore, saved: SceneChanges, quiet: Duration = .milliseconds(500)) {
        self.scene = scene
        self.store = store
        self.saved = saved
        self.quiet = quiet
    }

    /// Saves `changes` after `quiet`, unless newer changes come first.
    func schedule(_ changes: SceneChanges) {
        pending = changes
        timer?.cancel()
        timer = Task { [weak self, quiet] in
            try? await Task.sleep(for: quiet)
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    /// Saves the pending changes now.
    func flush() {
        timer?.cancel()
        guard let changes = pending else { return }
        pending = nil
        guard changes != saved else { return }
        do {
            try store.save(changes, of: scene)
            saved = changes
        } catch {
            Storage.log.error("Could not save \(self.scene, privacy: .public): \(error, privacy: .public)")
        }
    }
}
