import Common
import PlayerLayout
import SwiftUI

/// The Tunerr menu: a line about a found update, the open Scene's card and volume slider (or a short line before the
/// first Scene), the control row, and the section that is open, which scrolls when the menu would be taller than the
/// screen. Its panel sets `MenuState`'s rule each time it opens. While it is open, the keys of `MenuKeys.swift` act on
/// it.
struct TunerrMenu: View {
    let playback: ScenePlayback
    let catalog: SceneCatalog?
    @Bindable var model: MenuModel
    /// Nil in a build without the updater.
    let notice: UpdateNotice?
    let actions: MenuActions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool
    /// The Scene that was picked while no Scene was open, while it loads. Another click on it does not load it again.
    @State private var pendingPick: String?

    var body: some View {
        VStack(alignment: .leading, spacing: MenuLayout.inset) {
            if let version = notice?.version {
                UpdateLine(version: version) {
                    actions.close()
                    actions.openUpdate()
                }
            }
            if catalog?.scene(playback.sceneID) != nil {
                HorizonCard(playback: playback) {
                    PurposeMenu(playback: playback, catalog: catalog, style: .card, animation: animation)
                }
                VolumeSlider(playback: playback)
            } else {
                Text("Silence is overrated.")
                    .font(.system(size: 13, design: .serif).italic())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.top, 4)
                    .transition(.opacity)
                    .accessibilityIdentifier("firstLine")
            }
            ControlRow(
                playback: playback, catalog: catalog, menu: $model.state, animation: animation,
                sectionAnimation: sectionAnimation)
            if model.state.section != .none {
                Divider().padding(.horizontal, 4)
                FittingScroll { section }
            }
        }
        // The first Scene's card fades in over the first line, in one animation with the list that folds away.
        .animation(animation, value: playback.sceneID != nil)
        .padding(MenuLayout.inset)
        .frame(width: MenuLayout.width)
        .overlay(alignment: .top) {
            // The offer comes and goes outside any transaction, also when it expires, so it animates here.
            ZStack {
                if let message = playback.undoMessage {
                    UndoOffer(playback: playback, message: message).padding(.top, MenuLayout.cardHeight - 40)
                        .transition(.opacity)
                }
            }
            .animation(animation, value: playback.undoMessage)
        }
        .onGeometryChange(for: Double.self) {
            $0.size.height
        } action: {
            actions.heightChanged($0)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(phases: .down, action: handle)
        .onChange(of: model.opens, initial: true) { focused = true }
        // The list opens on its first Scene, and starts there again when the Purpose changes its rows.
        .onChange(of: rows, initial: true) { model.state.startRow = SceneListRow.firstScene(in: rows) }
        .onChange(of: playback.purpose) { model.state.select(row: SceneListRow.firstScene(in: rows), rows: rows.count) }
    }

    /// Tune and Scenes replace each other without overlap: the old section goes at once and the new one fades in, so
    /// two lists never show on top of each other while the panel grows.
    @ViewBuilder
    private var section: some View {
        let swap = AnyTransition.asymmetric(insertion: .opacity, removal: .identity)
        if model.state.section == .tune {
            TuneSection(playback: playback).transition(swap)
        } else if model.state.section == .scenes {
            Group {
                if let catalog {
                    ScenesSection(
                        playback: playback, catalog: catalog, rows: rows, collapsed: collapsedKinds,
                        selection: model.state.selection, pick: pick,
                        toggle: toggleFold)
                } else {
                    Text("The scenes could not load.").foregroundStyle(.secondary).padding(8)
                }
            }
            .transition(swap)
        }
    }

    /// Starts the Scene and folds the list away. The menu stays open. While no Scene is open, the list folds once the
    /// Scene has loaded, together with the card that comes in, so the window changes its height once.
    private func pick(_ scene: SceneSummary) {
        guard playback.sceneID == nil else {
            Task { await playback.start(scene.id) }
            withAnimation(sectionAnimation) { model.state.scenePicked() }
            return
        }
        guard pendingPick != scene.id else { return }
        pendingPick = scene.id
        Task {
            // For a first Scene, `start` returns as soon as the Scene is open, so the fold lands in the same update.
            await playback.start(scene.id)
            if pendingPick == scene.id { pendingPick = nil }
            if playback.sceneID == scene.id { withAnimation(animation) { model.state.scenePicked() } }
        }
    }

    private var collapsedKinds: Set<SceneKind> { model.folds.collapsedKinds(in: playback.purpose) }

    private var rows: [SceneListRow] { model.rows(catalog, playback.purpose) }

    /// Collapses or expands the group of `kind` for the current Purpose. A selected row inside a group that collapses
    /// moves to the group's header.
    private func fold(_ kind: SceneKind, collapsed: Bool) {
        let old = rows
        withAnimation(animation) { model.folds.setCollapsed(collapsed, kind, in: playback.purpose) }
        let new = rows
        if let index = SceneListRow.selection(afterFolding: kind, from: model.state.selection, in: old, to: new) {
            model.state.select(row: index, rows: new.count)
        }
    }

    private func toggleFold(_ kind: SceneKind) {
        fold(kind, collapsed: !collapsedKinds.contains(kind))
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        let key: MenuKey? =
            switch press.key {
            case .upArrow: .up
            case .downArrow: .down
            case .leftArrow: .left
            case .rightArrow: .right
            case .return: .enter
            case .escape: .escape
            default: press.characters.first.map(MenuKey.character)
            }
        // A slider keeps its own keys.
        let sliderFocused = NSApplication.shared.keyWindow?.firstResponder is NSSlider
        guard let key,
            let command = model.state.command(
                for: key, command: press.modifiers.contains(.command), sliderFocused: sliderFocused)
        else { return .ignored }
        perform(command)
        return .handled
    }

    private func perform(_ command: MenuCommand) {
        let open = playback.sceneID != nil
        switch command {
        case .togglePlay where open:
            playback.togglePlay()
        case .purpose(let index):
            let purpose = Purpose.allCases[index]
            if catalog?.scene(playback.sceneID)?.unfitReason(purpose) == nil {
                withAnimation(animation) { playback.setPurpose(purpose) }
            }
        case .toggleTune where open:
            withAnimation(sectionAnimation) { model.state.tuneClicked() }
        case .toggleScenes:
            withAnimation(sectionAnimation) { model.state.scenesClicked() }
        case .remix where open:
            playback.remix()
        case .openSettings:
            actions.openSettings()
        case .close:
            actions.close()
        case .moveSelection(let step):
            model.state.moveSelection(by: step, rows: rows.count)
        case .startSelection:
            switch selectedRow {
            case .header(let kind): toggleFold(kind)
            case .scene(let scene): pick(scene)
            case nil: break
            }
        case .collapseSelection:
            if let kind = selectedRow?.kind { fold(kind, collapsed: true) }
        case .expandSelection:
            if case .header(let kind) = selectedRow { fold(kind, collapsed: false) }
        default:
            break
        }
    }

    private var selectedRow: SceneListRow? {
        model.state.selection.flatMap { rows.indices.contains($0) ? rows[$0] : nil }
    }

    /// The card coming in, the Undo offer, Purpose changes, group folds and the first pick: a short height animation, or at once with
    /// Reduce Motion. The curve is the one that the panel's window uses as it grows and shrinks, so the content and the
    /// window edge move together.
    private var animation: Animation? {
        reduceMotion ? nil : .easeInOut(duration: MenuLayout.sectionSeconds)
    }

    /// Tune and Scenes as they open, close or replace each other. With Reduce Motion a section fades in over 0.16 s, as
    /// on the iPhone, and closes at once, because the window snaps shorter.
    private var sectionAnimation: Animation? {
        reduceMotion ? .easeInOut(duration: 0.16) : animation
    }
}

/// Its content at its own height, or at the height that fits on the screen under the card and the row, with scrolling.
struct FittingScroll<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var height = 0.0

    var body: some View {
        // The card, the volume slider, the row and the menu bar take about 290 pt of the screen.
        let limit = (NSScreen.main?.visibleFrame.height ?? 800) - 290
        ScrollView {
            content.onGeometryChange(for: Double.self) {
                $0.size.height
            } action: { new in
                // With Reduce Motion a section only fades: its frame does not grow or shrink.
                if reduceMotion { withAnimation(nil) { height = new } } else { height = new }
            }
        }
        .frame(height: min(height, limit))
        .scrollBounceBehavior(.basedOnSize)
    }
}

/// The gentle reminder of a found update: the new version and an Update button that opens Sparkle's window.
struct UpdateLine: View {
    let version: String
    let update: () -> Void

    var body: some View {
        HStack {
            Label("Tunerr \(version) is available", systemImage: "arrow.down.circle")
            Spacer(minLength: 8)
            Button("Update", action: update)
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .accessibilityHint("Shows the update and its notes")
        }
        .font(.system(size: 13))
        .padding(.horizontal, 4)
    }
}

/// "Remixed" or "Back to defaults" with Undo, while Remix or Reset offers it. Command-Z also undoes.
struct UndoOffer: View {
    let playback: ScenePlayback
    let message: String

    var body: some View {
        HStack(spacing: 8) {
            Text(message).padding(.leading, 10)
            Button("Undo") { playback.undo() }
                .keyboardShortcut("z", modifiers: .command)
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .help("Undo (⌘Z)")
                .accessibilityLabel(playback.undoLabel)
        }
        .font(.system(size: 13, weight: .medium))
        .padding(4)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.2), radius: 8, y: 3)
        .task(id: message) { AccessibilityNotification.Announcement(message).post() }
    }
}
