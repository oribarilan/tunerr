import Foundation

/// The pages of Home's stream for each Purpose.
public enum ListenStream {
    /// The order of the scene-library spec. A Scene missing here comes after these, in the catalog's order.
    static let order = ["forest", "rain", "tent", "night", "campfire", "ocean", "cafe", "library", "train", "noise"]

    /// The Purposes in the order that a swipe to the left goes through them. The order wraps.
    public static let purposes: [Purpose] = [.relax, .focus, .sleep]

    /// Every Scene that fits `purpose`, in the stream's order.
    public static func scenes(for purpose: Purpose, in catalog: [SceneSummary]) -> [SceneSummary] {
        let rank = { (scene: SceneSummary) in order.firstIndex(of: scene.id) ?? order.count }
        return catalog.enumerated()
            .filter { $0.element.fit[purpose] == .fits }
            .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }
            .map(\.element)
    }

    /// The Purpose that Home opens on: the Purpose of the latest session, or Relax on the first launch. In a debug
    /// build the launch argument `-homePurpose sleep`, read from `defaults`, picks one for the UI tests.
    @MainActor
    public static func firstPurpose(history: PlayHistory, defaults: UserDefaults = .standard) -> Purpose {
        #if DEBUG
            if let name = defaults.string(forKey: "homePurpose"),
                let purpose = purposes.first(where: { $0.name.lowercased() == name })
            {
                return purpose
            }
        #endif
        return history.lastPurpose ?? .relax
    }

    /// One Purpose's stream as Home shows it, built in one pass over the catalog.
    public struct Shown {
        /// The kinds that have a Scene in the full stream, in the order of `SceneKind.allCases`.
        public let kinds: [SceneKind]
        /// The kind that shows, or nil for All.
        public let kind: SceneKind?
        /// The stream with only `kind`, or the full stream for All.
        public let scenes: [SceneSummary]
    }

    /// The stream of `purpose` for the `saved` kind: the saved kind while the stream has a Scene of it, else All.
    public static func shown(for purpose: Purpose, saved: SceneKind?, in catalog: [SceneSummary]) -> Shown {
        let full = scenes(for: purpose, in: catalog)
        let present = Set(full.map(\.kind))
        let kinds = SceneKind.allCases.filter(present.contains)
        let kind = saved.flatMap { kinds.contains($0) ? $0 : nil }
        return Shown(kinds: kinds, kind: kind, scenes: kind.map { kind in full.filter { $0.kind == kind } } ?? full)
    }

    /// The kinds that have a Scene in the stream of `purpose`, in the order of `SceneKind.allCases`.
    public static func kinds(for purpose: Purpose, in catalog: [SceneSummary]) -> [SceneKind] {
        shown(for: purpose, saved: nil, in: catalog).kinds
    }

    /// The stream of `purpose` with only the Scenes of `kind`, in the full stream's order. Nil is All: the full stream.
    public static func scenes(for purpose: Purpose, kind: SceneKind?, in catalog: [SceneSummary]) -> [SceneSummary] {
        let stream = scenes(for: purpose, in: catalog)
        guard let kind else { return stream }
        return stream.filter { $0.kind == kind }
    }

    /// The kind that Home shows for a `saved` kind: the saved kind while the stream of `purpose` has a Scene of it,
    /// else nil (All).
    public static func shownKind(_ saved: SceneKind?, for purpose: Purpose, in catalog: [SceneSummary]) -> SceneKind? {
        shown(for: purpose, saved: saved, in: catalog).kind
    }

    /// The index of the Scene `sceneID` in `stream`, or 0 when the stream does not have it.
    public static func page(of sceneID: String?, in stream: [SceneSummary]) -> Int {
        stream.firstIndex { $0.id == sceneID } ?? 0
    }

    /// The page that a Purpose change lands on in `stream`, the Scene ids of the new Purpose's shown stream: the
    /// page of `anchor` when the stream has it, else `page`, the index of the page that showed before the change,
    /// clamped to the stream's last page.
    public static func swipePage(anchor: String?, from page: Int, in stream: [String]) -> Int {
        anchor.flatMap(stream.firstIndex(of:)) ?? min(max(page, 0), max(stream.count - 1, 0))
    }

    /// The Purpose `steps` places after `purpose`, wrapping: one step after Sleep is Relax.
    public static func purpose(_ steps: Int, after purpose: Purpose) -> Purpose {
        let index = purposes.firstIndex(of: purpose)! + steps
        return purposes[(index % purposes.count + purposes.count) % purposes.count]
    }
}
