import Common
import PlayerLayout
import SwiftUI

/// The Scenes section: the Scenes that fit the card's Purpose grouped by kind, and one line that names the Scenes that
/// do not fit. A click on a Scene picks it, and a click on a group's header collapses or expands the group.
/// `selection` is the row the arrow keys selected, among `rows`.
struct ScenesSection: View {
    let playback: ScenePlayback
    let catalog: SceneCatalog
    let rows: [SceneListRow]
    let collapsed: Set<SceneKind>
    let selection: Int?
    let pick: (SceneSummary) -> Void
    let toggle: (SceneKind) -> Void

    var body: some View {
        let purpose = playback.purpose
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                switch row {
                case .header(let kind):
                    GroupHeader(
                        kind: kind, collapsed: collapsed.contains(kind), selected: index == selection,
                        playing: playingHidden(in: kind)
                    ) { toggle(kind) }
                case .scene(let scene):
                    SceneRow(
                        scene: scene, current: scene.id == playback.sceneID, playing: playback.isPlaying,
                        selected: index == selection
                    ) { pick(scene) }
                }
            }
            HiddenScenesLine(purpose: purpose, unfit: catalog.unfit(for: purpose))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Scenes for \(purpose.name)")
    }

    /// The playing Scene's title when its group is `kind` and collapsed.
    private func playingHidden(in kind: SceneKind) -> String? {
        guard collapsed.contains(kind), playback.isPlaying, catalog.scene(playback.sceneID)?.kind == kind else {
            return nil
        }
        return playback.title
    }
}

/// A group's header: the kind's name and a disclosure chevron that turns down while the group is expanded. The whole
/// row is the click target, and it highlights as a selected row for the arrow keys. While the group is collapsed over
/// the playing Scene, it shows the Scene's level indicator, so the menu still says what plays.
struct GroupHeader: View {
    let kind: SceneKind
    let collapsed: Bool
    let selected: Bool
    /// The title of the playing Scene when it is hidden in this collapsed group.
    let playing: String?
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(kind.title)
                Spacer(minLength: 8)
                if playing != nil {
                    Image(systemName: "speaker.wave.3.fill")
                        .font(.system(size: 10))
                        .symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .rotationEffect(.degrees(collapsed ? 0 : 90))
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(selected ? Color.white : Color.secondary)
            .padding(.leading, 10)
            .padding(.trailing, 10)
            .padding(.top, 6)
            .padding(.bottom, 2)
            .background(selected ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(collapsed ? "Expand \(kind.title)" : "Collapse \(kind.title)")
        .accessibilityLabel(kind.title)
        .accessibilityValue(
            [collapsed ? "collapsed" : "expanded", playing.map { "\($0) playing" }].compactMap { $0 }
                .joined(separator: ", ")
        )
        .accessibilityAddTraits(.isHeader)
    }
}

/// One Scene as a menu item: the check mark of the open Scene, the Scene's symbol and name, and a level indicator
/// while it plays. It highlights under the pointer.
struct SceneRow: View {
    let scene: SceneSummary
    let current: Bool
    let playing: Bool
    /// Highlighted as under the pointer, for the arrow keys.
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 14)
                    .opacity(current ? 1 : 0)
                Image(systemName: scene.symbol)
                    .frame(width: 18)
                    .opacity(highlighted ? 1 : 0.75)
                Text(scene.title)
                Spacer(minLength: 8)
                if current, playing {
                    Image(systemName: "speaker.wave.3.fill")
                        .font(.system(size: 10))
                        .symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
                }
            }
            .font(.system(size: 13))
            .padding(.leading, 4)
            .padding(.trailing, 10)
            .frame(height: MenuLayout.rowHeight)
            .foregroundStyle(highlighted ? Color.white : Color.primary)
            .background(highlighted ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(current ? "\(scene.title), \(playing ? "playing" : "paused")" : scene.title)
        .accessibilityAddTraits(current ? .isSelected : [])
    }

    private var highlighted: Bool { hovering || selected }
}

/// "Hidden for Sleep: Cafe, Library". Pointing at it shows each Scene's reason; VoiceOver reads the names and reasons.
struct HiddenScenesLine: View {
    let purpose: Purpose
    let unfit: [(scene: SceneSummary, reason: String)]

    var body: some View {
        if !unfit.isEmpty {
            let names = unfit.map(\.scene.title).joined(separator: ", ")
            let reasons = unfit.map { "\($0.scene.title): \($0.reason)" }
            Text("Hidden for \(purpose.name): \(names)")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .padding(.horizontal, 8)
                .padding(.top, 6)
                .padding(.bottom, 2)
                .help(reasons.joined(separator: "\n"))
                .accessibilityLabel("Hidden for \(purpose.name): \(reasons.joined(separator: ". "))")
        }
    }
}
