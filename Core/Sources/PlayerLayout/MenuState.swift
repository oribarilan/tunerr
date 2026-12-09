/// Which section of the Mac menu is open. Only one is open at a time, and it changes only through these events.
public struct MenuState: Equatable, Sendable {
    public enum Section: Sendable {
        case none, scenes, tune
    }

    public private(set) var section = Section.none {
        didSet { selection = section == .scenes ? startRow : nil }
    }
    /// The row of the scene list that the arrow keys select, from `startRow` each time the list opens. Nil while the
    /// list is closed.
    public private(set) var selection: Int?
    /// The row the selection starts on when the list opens, such as the first Scene under the first header.
    public var startRow = 0

    public init() {}

    /// The menu opens on the scene list when no scene plays, and on the card alone while one plays.
    public mutating func menuOpened(playing: Bool) {
        section = playing ? .none : .scenes
    }

    /// A pick starts the scene and folds the list away.
    public mutating func scenePicked() {
        section = .none
    }

    public mutating func tuneClicked() {
        section = section == .tune ? .none : .tune
    }

    public mutating func scenesClicked() {
        section = section == .scenes ? .none : .scenes
    }

    /// Selects `row` within a list of `rows` rows, as a collapse selects its group's header. It stops at the last row,
    /// and does nothing while the list is closed.
    public mutating func select(row: Int, rows: Int) {
        guard selection != nil, rows > 0 else { return }
        selection = min(max(row, 0), rows - 1)
    }

    /// Moves the selected row by `step` within a list of `rows` rows. It stops at the first and the last row.
    public mutating func moveSelection(by step: Int, rows: Int) {
        guard let selection, rows > 0 else { return }
        self.selection = min(max(selection + step, 0), rows - 1)
    }
}
