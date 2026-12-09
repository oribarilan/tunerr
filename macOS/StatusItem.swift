import AppKit
import Common
import PlayerLayout

/// The menu bar icon and what its clicks open. A click opens the Tunerr menu, or closes it when it is open. A right
/// click or a Control-click opens a standard menu with the commands of `MainMenu.commands`.
@MainActor
final class StatusItemController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let contextMenu: NSMenu
    private let panel: MenuPanelController
    private var watch: Task<Void, Never>?
    /// Told when the Tunerr menu opens or closes.
    var menuVisibilityChanged: (Bool) -> Void = { _ in }

    /// `notice` and `openUpdate` show a found update in the Tunerr menu and open it, in a build with the updater.
    init(
        playback: ScenePlayback, catalog: SceneCatalog?, contextMenu: NSMenu, notice: UpdateNotice? = nil,
        openUpdate: @escaping () -> Void = {}, openSettings: @escaping () -> Void
    ) {
        self.contextMenu = contextMenu
        var closePanel: () -> Void = {}
        panel = MenuPanelController(
            playback: playback, catalog: catalog, notice: notice, openUpdate: openUpdate,
            openSettings: {
                closePanel()
                openSettings()
            })
        super.init()
        closePanel = { [weak self] in self?.panel.close() }
        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(clicked(_:))
        button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        panel.visibilityChanged = { [weak self, weak button] open in
            button?.highlight(open)
            self?.menuVisibilityChanged(open)
        }
        // The system makes this button, so it cannot take an AXShowMenu override; VoiceOver gets the menu as an action.
        button.setAccessibilityCustomActions([
            NSAccessibilityCustomAction(name: "Show Menu") { [weak self, weak button] in
                guard let self, let button else { return false }
                showContextMenu(button)
                return true
            }
        ])
        watch = Task { [weak self] in
            for await icon in Observations({
                MenuBarIcon(playing: playback.isPlaying, scene: playback.title, minutes: playback.timerMinutesLeft)
            }) {
                self?.show(icon)
            }
        }
    }

    /// A press with no mouse event, as from VoiceOver or the keyboard, opens or closes the Tunerr menu.
    @objc private func clicked(_ button: NSStatusBarButton) {
        if MenuBarPress.opensContextMenu(Self.press(NSApp.currentEvent)) {
            showContextMenu(button)
        } else if panel.isOpen {
            panel.close()
        } else {
            panel.open(below: button)
        }
    }

    /// A status item shows its menu, placed and highlighted as the system's own, while it has one.
    private func showContextMenu(_ button: NSStatusBarButton) {
        panel.close()
        item.menu = contextMenu
        button.performClick(nil)
        item.menu = nil
    }

    private static func press(_ event: NSEvent?) -> MenuBarPress? {
        switch event?.type {
        case nil: nil
        case .leftMouseDown: .leftMouse(control: event?.modifierFlags.contains(.control) == true)
        case .rightMouseDown: .rightMouse
        default: .other
        }
    }

    private func show(_ icon: MenuBarIcon) {
        guard let button = item.button else { return }
        let image = NSImage(systemSymbolName: icon.symbol, accessibilityDescription: nil)
        image?.isTemplate = true
        button.image = image
        button.title = icon.timer ?? ""
        button.imagePosition = icon.timer == nil ? .imageOnly : .imageLeading
        button.setAccessibilityLabel(icon.label)
    }
}

/// What the menu bar icon shows: a filled horizon while a Scene plays, an outline when it is paused or nothing plays,
/// and the minutes left beside it while the sleep timer runs. The symbol is a template image, so the menu bar colours
/// it.
struct MenuBarIcon: Equatable, Sendable {
    var playing: Bool
    var scene: String?
    var minutes: Int?

    var symbol: String { playing ? "sun.horizon.fill" : "sun.horizon" }
    var timer: String? { MenuBarText.timer(minutes: minutes) }
    var label: String { MenuBarText.label(scene: scene, playing: playing, timerMinutes: minutes) }
}
