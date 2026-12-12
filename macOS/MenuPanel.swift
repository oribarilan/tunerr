import AppKit
import Common
import PlayerLayout
import SwiftUI

/// The Tunerr menu's window: a borderless panel under the menu bar icon, on the menu material, that takes keyboard
/// focus without making Tunerr the active app. A click outside it, Esc or another click on the icon closes it, and it
/// grows and shrinks from its top edge with its content.
@MainActor
final class MenuPanelController: NSObject, NSWindowDelegate {
    private let panel = MenuPanel()
    /// The menu's content at the height it reports, pinned to the panel's top edge. While the panel grows, its bottom
    /// edge reveals the content; the content never moves.
    let host: NSHostingView<TunerrMenu>
    let model: MenuModel
    private let playback: ScenePlayback
    private let catalog: SceneCatalog?
    private var outsideClicks: Any?
    /// False from an open until the panel's first fit to its content, which does not animate, or until
    /// `MenuLayout.settleDelay` has passed, whichever comes first.
    private var settled = false
    /// The last height the content reported, kept while the panel is closed.
    private var contentHeight = 0.0
    private var spaceChanges: (any NSObjectProtocol)?
    /// The moves and resizes of the menu bar icon's window while the panel is open. The icon grows and shrinks as the
    /// sleep timer shows and hides its minutes.
    private var iconChanges: [any NSObjectProtocol] = []
    /// The menu bar icon's window while the panel is open under it.
    private weak var icon: NSWindow?
    private var appearance: Task<Void, Never>?
    /// Told when the panel opens or closes, so the icon shows as pressed while it is open.
    var visibilityChanged: (Bool) -> Void = { _ in }
    /// Where the panel is on the screen, open or closed.
    var frame: CGRect { panel.frame }
    /// True while the panel is on the screen.
    var isVisible: Bool { panel.isVisible }

    /// True while the panel shows, and for a moment after it closes, so that a click on the icon that took the
    /// keyboard from the panel does not open it again.
    var isOpen: Bool { panel.isVisible || Date.now.timeIntervalSince(closedAt) < 0.3 }
    private var closedAt = Date.distantPast

    /// `notice` and `openUpdate` show a found update and open it, in a build with the updater.
    init(
        playback: ScenePlayback, catalog: SceneCatalog?, defaults: UserDefaults = .standard,
        notice: UpdateNotice? = nil, openUpdate: @escaping () -> Void = {}, openSettings: @escaping () -> Void
    ) {
        let model = MenuModel(defaults: defaults)
        self.model = model
        self.playback = playback
        self.catalog = catalog
        var close: () -> Void = {}
        var resize: (Double) -> Void = { _ in }
        host = NSHostingView(
            rootView: TunerrMenu(
                playback: playback, catalog: catalog, model: model, notice: notice,
                actions: MenuActions(
                    close: { close() }, openSettings: openSettings, openUpdate: openUpdate,
                    heightChanged: { resize($0) })))
        super.init()
        close = { [weak self] in self?.close() }
        resize = { [weak self] in self?.fit(height: $0) }
        host.sizingOptions = []
        let background = NSVisualEffectView()
        background.material = .menu
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = MenuLayout.panelCorner
        background.layer?.masksToBounds = true
        host.frame = background.bounds
        host.autoresizingMask = [.width, .minYMargin]
        background.addSubview(host)
        panel.contentView = background
        panel.delegate = self
        panel.cancel = { [weak self] in self?.close() }
        spaceChanges = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        // With Sleep the menu is dark whatever the system setting is.
        appearance = Task { [weak self] in
            for await sleep in Observations({ playback.purpose == .sleep }) {
                self?.panel.appearance = sleep ? NSAppearance(named: .darkAqua) : nil
            }
        }
    }

    /// Opens the menu under `button`, starting from `MenuState`'s rule for a new open, with the keyboard in it.
    func open(below button: NSStatusBarButton) {
        if let window = button.window { open(below: window) }
    }

    /// Opens the menu under the icon in `window`, and keeps it under the icon until it closes.
    func open(below window: NSWindow) {
        guard let screen = window.screen ?? NSScreen.main else { return }
        open(under: window.frame, on: screen)
        follow(window)
    }

    /// Opens the menu under `item`, a frame in screen coordinates, kept inside the visible part of `screen`.
    func open(under item: CGRect, on screen: NSScreen) {
        model.state.startRow = SceneListRow.firstScene(in: model.rows(catalog, playback.purpose))
        model.state.menuOpened(playing: playback.isPlaying)
        model.opens += 1
        // This layout runs the content's height report at once when the content changed while the panel was closed,
        // so the panel opens at the right height. With no sizing options the host's fittingSize is zero, and the
        // content reports its height only when it changes, so with no change it opens at the last height reported.
        host.layoutSubtreeIfNeeded()
        let height = max(contentHeight, 1)
        panel.setFrame(
            CGRect(
                x: Self.x(under: item, on: screen), y: item.minY - MenuLayout.panelGap - height,
                width: MenuLayout.width, height: height),
            display: true)
        pinContent(height: height)
        settled = false
        // An open that needs no fit settles after a moment, so the next section change animates. The moment is long
        // enough for the first geometry report of an open that does need one, such as on the scene list.
        let open = model.opens
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: MenuLayout.settleDelay)
            if self?.model.opens == open { self?.settled = true }
        }
        panel.makeKeyAndOrderFront(nil)
        watchOutsideClicks()
        visibilityChanged(true)
    }

    func close() {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        closedAt = .now
        if let outsideClicks { NSEvent.removeMonitor(outsideClicks) }
        outsideClicks = nil
        iconChanges.forEach(NotificationCenter.default.removeObserver)
        iconChanges = []
        icon = nil
        visibilityChanged(false)
    }

    /// The panel's left edge under `item`, kept inside the visible part of `screen`.
    private static func x(under item: CGRect, on screen: NSScreen) -> Double {
        let visible = screen.visibleFrame
        return min(max(item.minX, visible.minX + 8), visible.maxX - MenuLayout.width - 8)
    }

    /// Keeps the panel under the icon in `window` as the icon moves, until the panel closes.
    private func follow(_ window: NSWindow) {
        guard iconChanges.isEmpty else { return }
        icon = window
        iconChanges = [NSWindow.didMoveNotification, NSWindow.didResizeNotification].map { name in
            NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.placeX() }
            }
        }
    }

    /// The panel's left edge under the icon it follows, or nil when it follows none or the icon is on no screen or
    /// on another screen than the panel.
    private var iconX: Double? {
        guard let icon, let screen = icon.screen, screen.frame == panel.screen?.frame else { return nil }
        return Self.x(under: icon.frame, on: screen)
    }

    /// Moves the panel under its icon again. When the icon is now on another screen, as after a display was
    /// unplugged, the panel closes instead. An icon on no screen, as while the menu bar hides, changes nothing.
    private func placeX() {
        guard panel.isVisible, icon?.screen != nil else { return }
        guard let x = iconX else { return close() }
        panel.setFrameOrigin(CGPoint(x: x, y: panel.frame.minY))
    }

    /// Keeps the top edge where it is. The first fit after the menu opens is its first layout, so it does not
    /// animate; later changes, as a section opens or closes, animate unless Reduce Motion is on.
    private func fit(height: Double) {
        contentHeight = height
        guard panel.isVisible, abs(panel.frame.height - height) > 0.5 else { return }
        // The content takes its new height at once. Pinned to the top, it does not move while the panel's edge does.
        pinContent(height: height)
        let animates = settled
        settled = true
        var frame = panel.frame
        frame.origin.x = iconX ?? frame.origin.x
        frame.origin.y = frame.maxY - height
        frame.size.height = height
        if animates, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = MenuLayout.sectionSeconds
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                panel.animator().setFrame(frame, display: true)
            } completionHandler: { [weak self] in
                // The icon may have moved while the frame animated toward its old x.
                MainActor.assumeIsolated {
                    self?.placeX()
                    self?.panel.invalidateShadow()
                }
            }
        } else {
            panel.setFrame(frame, display: true)
            panel.invalidateShadow()
        }
    }

    /// Sizes the content to `height` with its top at the panel's top edge. The panel clips what is below its bottom.
    private func pinContent(height: Double) {
        guard let bounds = panel.contentView?.bounds else { return }
        host.frame = CGRect(x: 0, y: bounds.maxY - height, width: bounds.width, height: height)
    }

    /// A click in another app closes the menu. A click in one of Tunerr's own windows takes the keyboard from the
    /// panel, which closes it too (`windowDidResignKey`).
    private func watchOutsideClicks() {
        guard outsideClicks == nil else { return }
        outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown])
        { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        close()
    }
}

/// The open section of the menu, the collapsed groups of its scene list and a count of its opens. It lives outside the
/// view, so the panel can set the rule for a new open and measure the result before it shows.
@MainActor @Observable
final class MenuModel {
    var state = MenuState()
    /// One more each time the menu opens; the menu takes the keyboard on each.
    var opens = 0
    /// The collapsed groups of the scene list for each Purpose, kept between launches in `defaults`.
    var folds: SceneGroupFolds {
        didSet { defaults.set(folds.stored, forKey: SceneGroupFolds.storageKey) }
    }
    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        folds = SceneGroupFolds(
            stored: defaults.dictionary(forKey: SceneGroupFolds.storageKey) as? [String: [String]] ?? [:])
    }

    /// The rows of the scene list in `purpose`, headers included, in the order the arrow keys move through them.
    func rows(_ catalog: SceneCatalog?, _ purpose: Purpose) -> [SceneListRow] {
        catalog?.rows(fitting: purpose, collapsed: folds.collapsedKinds(in: purpose)) ?? []
    }
}

/// What the menu asks of its panel.
struct MenuActions {
    var close: () -> Void
    var openSettings: () -> Void
    /// Shows the found update in Sparkle's window.
    var openUpdate: () -> Void
    /// The height the menu's content needs, in points.
    var heightChanged: (Double) -> Void
}

/// A borderless panel that can take the keyboard, as a menu does. Esc reaches `cancel` when no view handles it.
final class MenuPanel: NSPanel {
    var cancel: () -> Void = {}

    init() {
        super.init(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        cancel()
    }
}
