import AppKit
import Common

/// The Mac app lives in the menu bar and has no window. The playing Scene sits in `ScenePlayback`, outside every
/// view, so it outlives the menu panel. A launch opens the last Scene, paused, or playing after a relaunch for an
/// update.
@main
@MainActor
final class TunerrApp: NSObject, NSApplicationDelegate {
    private let playback = ScenePlayback()
    /// Nil when the Scenes could not load.
    private let catalog = try? SceneCatalog.bundled()
    private var system: MacSystem?
    private var statusItem: StatusItemController?
    private var settings: SettingsWindowController?
    #if TUNERR_UPDATES
        private var updater: MacUpdater?
    #endif

    static func main() {
        let app = NSApplication.shared
        // As the host of the Mac tests, the app runs with no menu bar icon and opens no Scene.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return app.run() }
        let delegate = TunerrApp()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if TUNERR_UPDATES
            let updater = MacUpdater(playback: playback)
            self.updater = updater
            let settings = SettingsWindowController(catalog: catalog, updates: UpdateSettings(updater: updater.updater))
        #else
            let settings = SettingsWindowController(catalog: catalog)
        #endif
        self.settings = settings
        system = MacSystem(playback: playback)
        let contextMenu = NSMenu()
        MainMenu.add(MainMenu.commands(target: self), to: contextMenu)
        #if TUNERR_UPDATES
            statusItem = StatusItemController(
                playback: playback, catalog: catalog, contextMenu: contextMenu, notice: updater.notice,
                openUpdate: { updater.checkForUpdates(nil) }, openSettings: { settings.show(pane: nil) })
            statusItem?.menuVisibilityChanged = { updater.menuChanged(open: $0) }
        #else
            statusItem = StatusItemController(
                playback: playback, catalog: catalog, contextMenu: contextMenu,
                openSettings: { settings.show(pane: nil) })
        #endif
        NSApp.mainMenu = MainMenu.make(target: self)
        // After a relaunch for an update, the Scene that played before plays again.
        let resume = ResumeMark().take()
        if let catalog {
            Task {
                await playback.restoreLast(in: catalog)
                if resume, let id = playback.sceneID { await playback.start(id) }
            }
        }
    }

    /// "Check for Updates…", in a build with the updater. Each menu gets its own item.
    var updateItem: NSMenuItem? {
        #if TUNERR_UPDATES
            updater?.menuItem()
        #else
            nil
        #endif
    }

    @objc func openSettings(_ sender: Any?) {
        settings?.show(pane: nil)
    }

    @objc func openAbout(_ sender: Any?) {
        settings?.show(pane: .about)
    }

    /// Fades the Scene out over about a second, then quits.
    @objc func quit(_ sender: Any?) {
        Task {
            await playback.stop()
            NSApp.terminate(nil)
        }
    }
}

/// The menus behind the keyboard while Tunerr is the active app: the menu bar does not show them, because Tunerr is a
/// menu bar app, but Command-Comma, Command-Q and Command-W still reach them.
@MainActor
enum MainMenu {
    static func make(target: TunerrApp) -> NSMenu {
        let main = NSMenu()
        let app = NSMenu(title: "Tunerr")
        add(commands(target: target), to: app)
        main.addItem(withTitle: "Tunerr", action: nil, keyEquivalent: "").submenu = app
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        main.addItem(withTitle: "Window", action: nil, keyEquivalent: "").submenu = window
        return main
    }

    /// Settings…, About Tunerr, Check for Updates… in a build with the updater, and Quit Tunerr, the same in the main
    /// menu and in the menu bar icon's menu.
    static func commands(target: TunerrApp) -> [NSMenuItem] {
        let settings = NSMenuItem(title: "Settings…", action: #selector(TunerrApp.openSettings(_:)), keyEquivalent: ",")
        let about = NSMenuItem(title: "About Tunerr", action: #selector(TunerrApp.openAbout(_:)), keyEquivalent: "")
        let quit = NSMenuItem(title: "Quit Tunerr", action: #selector(TunerrApp.quit(_:)), keyEquivalent: "q")
        for item in [settings, about, quit] { item.target = target }
        return [settings, about] + [target.updateItem].compactMap(\.self) + [.separator(), quit]
    }

    static func add(_ items: [NSMenuItem], to menu: NSMenu) {
        for item in items { menu.addItem(item) }
    }
}
