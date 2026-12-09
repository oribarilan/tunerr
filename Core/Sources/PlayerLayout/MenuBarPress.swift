/// A press on the Mac menu bar icon, as the event that sent it.
public enum MenuBarPress: Equatable, Sendable {
    case leftMouse(control: Bool)
    case rightMouse
    /// Any other event, such as a key press that is still the current event.
    case other

    /// What the press opens. Only a right click or a Control-click opens the menu with Settings, About and Quit.
    /// Everything else, with no event at all as from VoiceOver or the keyboard, opens or closes the Tunerr menu.
    public static func opensContextMenu(_ press: MenuBarPress?) -> Bool {
        press == .rightMouse || press == .leftMouse(control: true)
    }
}
