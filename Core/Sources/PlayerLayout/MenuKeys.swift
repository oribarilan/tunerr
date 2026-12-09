/// A key that the Mac menu handles.
public enum MenuKey: Equatable, Sendable {
    case character(Character)
    case up, down, left, right, enter, escape
}

/// What a key does in the Mac menu.
public enum MenuCommand: Equatable, Sendable {
    case togglePlay
    /// 0 Relax, 1 Focus, 2 Sleep.
    case purpose(Int)
    case toggleTune, toggleScenes, remix, openSettings, close
    /// Moves the selected row of the scene list by this many rows.
    case moveSelection(Int)
    /// Starts the Scene in the selected row, or opens or closes the group of a selected header.
    case startSelection
    /// Collapses the group of the selected row, as Left does in a Finder list.
    case collapseSelection
    /// Expands the group of the selected header, as Right does in a Finder list.
    case expandSelection
}

extension MenuState {
    /// The command for `key`, or nil when the key does nothing here. `command` is true while Command is held. While a
    /// slider has focus only Esc and Command-W act, so that the slider keeps its own keys.
    public func command(for key: MenuKey, command: Bool, sliderFocused: Bool) -> MenuCommand? {
        if key == .escape || (command && key == .character("w")) || (command && key == .character("W")) {
            return .close
        }
        guard !sliderFocused else { return nil }
        switch key {
        case .character(let character) where command:
            return character == "," ? .openSettings : nil
        case .character(let character):
            switch character.lowercased() {
            case " ": return .togglePlay
            case "1": return .purpose(0)
            case "2": return .purpose(1)
            case "3": return .purpose(2)
            case "t": return .toggleTune
            case "l": return .toggleScenes
            case "r": return .remix
            default: return nil
            }
        case .up:
            return section == .scenes ? .moveSelection(-1) : nil
        case .down:
            return section == .scenes ? .moveSelection(1) : nil
        case .left:
            return section == .scenes && selection != nil ? .collapseSelection : nil
        case .right:
            return section == .scenes && selection != nil ? .expandSelection : nil
        case .enter:
            return section == .scenes && selection != nil ? .startSelection : nil
        case .escape:
            return .close
        }
    }
}
