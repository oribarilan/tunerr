import Foundation

/// Which kind groups of the Mac menu's scene list are collapsed, kept apart for each Purpose. Every group starts
/// expanded.
public struct SceneGroupFolds: Equatable, Sendable {
    private var collapsed: [Purpose: Set<SceneKind>] = [:]

    /// Where the app keeps the folds between launches.
    public static let storageKey = "collapsedSceneKinds"

    public init() {}

    /// The folds from `stored`. A Purpose or a kind that the app does not know is ignored.
    public init(stored: [String: [String]]) {
        for (name, kinds) in stored {
            let known = Set(kinds.compactMap(SceneKind.init(rawValue:)))
            guard let purpose = Purpose(storedName: name), !known.isEmpty else { continue }
            collapsed[purpose] = known
        }
    }

    /// Each Purpose's stored name with the names of its collapsed kinds, in the order of the kinds.
    public var stored: [String: [String]] {
        var result: [String: [String]] = [:]
        for (purpose, kinds) in collapsed where !kinds.isEmpty {
            result[purpose.storedName] = SceneKind.allCases.filter(kinds.contains).map(\.rawValue)
        }
        return result
    }

    public func collapsedKinds(in purpose: Purpose) -> Set<SceneKind> {
        collapsed[purpose] ?? []
    }

    public func isCollapsed(_ kind: SceneKind, in purpose: Purpose) -> Bool {
        collapsedKinds(in: purpose).contains(kind)
    }

    public mutating func setCollapsed(_ isCollapsed: Bool, _ kind: SceneKind, in purpose: Purpose) {
        if isCollapsed {
            collapsed[purpose, default: []].insert(kind)
        } else {
            collapsed[purpose]?.remove(kind)
            if collapsed[purpose]?.isEmpty == true { collapsed[purpose] = nil }
        }
    }

    public mutating func toggle(_ kind: SceneKind, in purpose: Purpose) {
        setCollapsed(!isCollapsed(kind, in: purpose), kind, in: purpose)
    }
}

/// A row of the Mac menu's scene list: a kind's header, or a Scene under it.
public enum SceneListRow: Equatable, Sendable, Identifiable {
    case header(SceneKind)
    case scene(SceneSummary)

    public var id: String {
        switch self {
        case .header(let kind): "kind:\(kind.rawValue)"
        case .scene(let scene): scene.id
        }
    }

    /// The kind of the group that the row belongs to.
    public var kind: SceneKind {
        switch self {
        case .header(let kind): kind
        case .scene(let scene): scene.kind
        }
    }

    public static func == (a: SceneListRow, b: SceneListRow) -> Bool { a.id == b.id }

    /// The row the selection starts on: the first Scene, or the first row when every group is collapsed.
    public static func firstScene(in rows: [SceneListRow]) -> Int {
        rows.firstIndex { if case .scene = $0 { true } else { false } } ?? 0
    }

    /// Where the selection goes when the group of `kind` collapses or expands, from row `selection` of `old` to a row
    /// of `new`: a row of that group moves to its header, and any other row keeps its row.
    public static func selection(
        afterFolding kind: SceneKind, from selection: Int?, in old: [SceneListRow], to new: [SceneListRow]
    ) -> Int? {
        guard let selection, old.indices.contains(selection) else { return selection }
        let row = old[selection].kind == kind ? .header(kind) : old[selection]
        return new.firstIndex(of: row)
    }
}

extension SceneCatalog {
    /// The rows of the scene list for `purpose`, in the order the arrow keys move through them: each group's header,
    /// then its Scenes unless the group is in `collapsed`.
    public func rows(fitting purpose: Purpose, collapsed: Set<SceneKind>) -> [SceneListRow] {
        groups(fitting: purpose).flatMap { group in
            [.header(group.kind)] + (collapsed.contains(group.kind) ? [] : group.scenes.map(SceneListRow.scene))
        }
    }
}
