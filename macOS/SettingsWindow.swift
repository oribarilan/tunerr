import AppKit
import Common
import ServiceManagement
import SwiftUI
import os

/// The Settings window: General with Open at login, the other-audio mode and the update options, Credits and About, as
/// panes in the toolbar. The window's title is the open pane's name, and it reopens on the pane that was open last. It
/// is an AppKit window, because a SwiftUI `Settings` scene opens only from a SwiftUI view, and the menu bar icon's menu
/// is AppKit.
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let tabs = NSTabViewController()
    private lazy var window: NSWindow = {
        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        window.center()
        window.setFrameAutosaveName("Settings")
        return window
    }()

    /// `updates` are the update rows of General, in a build with the updater.
    init(catalog: SceneCatalog?, updates: some View = EmptyView()) {
        super.init()
        tabs.tabStyle = .toolbar
        add(.general, GeneralPane(updates: updates))
        add(.credits, CreditsView(catalog: catalog, software: Self.thirdPartyNotices))
        add(.about, AboutView())
        tabs.selectedTabViewItemIndex = SettingsPane.stored.index
        observePane()
    }

    /// Opens the window in front of the other apps' windows, on `pane` or else on the pane open last. A menu bar app is
    /// not the active app, so it activates first.
    func show(pane: SettingsPane?) {
        if let pane { tabs.selectedTabViewItemIndex = pane.index }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.title = tabs.tabViewItems[tabs.selectedTabViewItemIndex].label
    }

    /// THIRD-PARTY-NOTICES from the repository root, with Sparkle's full license.
    static var thirdPartyNotices: String? {
        Bundle.main.url(forResource: "THIRD-PARTY-NOTICES", withExtension: nil).flatMap {
            try? String(contentsOf: $0, encoding: .utf8)
        }
    }

    private func add(_ pane: SettingsPane, _ view: some View) {
        let host = NSHostingController(rootView: view.frame(width: 480, height: 440))
        let item = NSTabViewItem(viewController: host)
        item.label = pane.title
        item.image = NSImage(systemSymbolName: pane.symbol, accessibilityDescription: pane.title)
        host.title = pane.title
        tabs.addTabViewItem(item)
    }

    /// Keeps the open pane for the next time and names the window after it.
    private func observePane() {
        selection = tabs.observe(\.selectedTabViewItemIndex) { tabs, _ in
            MainActor.assumeIsolated {
                let index = tabs.selectedTabViewItemIndex
                guard SettingsPane.allCases.indices.contains(index) else { return }
                SettingsPane.allCases[index].store()
                tabs.view.window?.title = tabs.tabViewItems[index].label
            }
        }
    }

    private var selection: NSKeyValueObservation?
}

/// The panes of the Settings window, in toolbar order.
enum SettingsPane: String, CaseIterable {
    case general, credits, about

    var title: String { rawValue.capitalized }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .credits: "music.note.list"
        case .about: "info.circle"
        }
    }

    var index: Int { Self.allCases.firstIndex(of: self)! }

    /// Where the window keeps the pane that was open last.
    private static let storageKey = "settingsPane"

    static var stored: SettingsPane {
        UserDefaults.standard.string(forKey: storageKey).flatMap(SettingsPane.init(rawValue:)) ?? .general
    }

    func store() {
        UserDefaults.standard.set(rawValue, forKey: Self.storageKey)
    }
}

/// Open at login, off until the listener turns it on. Tunerr then starts with nothing playing and the menu closed.
/// The other-audio mode offers only the Mac's choices, Duck under other audio by default. The update rows follow.
private struct GeneralPane<Updates: View>: View {
    let updates: Updates
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled
    @Bindable private var settings = PlaybackSettings.shared

    var body: some View {
        Form {
            Section {
                Toggle("Open at login", isOn: $openAtLogin)
            }
            Section {
                Picker("Other audio", selection: $settings.otherAudio) {
                    ForEach(settings.otherAudioChoices.modes, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
            } footer: {
                Text("For this Mac only. Duck lowers Tunerr while another app plays sound.")
            }
            updates
        }
        .formStyle(.grouped)
        .onChange(of: openAtLogin) { _, on in
            do {
                if on {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                Logger(subsystem: "app.tunerr", category: "App").error(
                    "Could not change Open at login: \(error, privacy: .public)")
                openAtLogin = SMAppService.mainApp.status == .enabled
            }
        }
    }
}
