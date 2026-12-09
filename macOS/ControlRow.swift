import Common
import PlayerLayout
import SwiftUI

/// The row under the card: Remix, Sleep timer, Tune and Scenes. With no card it shows only the Purpose menu, the card's
/// place for it. Tune and Scenes show as pressed while their section is open, and keep their words at the menu's
/// width.
struct ControlRow: View {
    let playback: ScenePlayback
    let catalog: SceneCatalog?
    @Binding var menu: MenuState
    let animation: Animation?
    /// How the Tune and Scenes sections open and close.
    let sectionAnimation: Animation?

    /// The Custom submenu: lengths that the presets lack, inside the custom range.
    private static let customLengths = [5, 10, 20, 120, 180, 240, 360, 480].filter {
        ScenePlayback.customTimerMinutes.contains($0)
    }

    var body: some View {
        HStack(spacing: 2) {
            if playback.sceneID != nil {
                Button("Remix", systemImage: "arrow.triangle.2.circlepath") { playback.remix() }
                    .labelStyle(.iconOnly)
                    .help("Remix (R)")
                    .accessibilityLabel("Remix \(playback.title ?? "")")
                    .accessibilityHint("New Element levels and a new Section")
                timerMenu
                Spacer(minLength: 4)
                Toggle(isOn: sectionBinding(.tune, toggle: { $0.tuneClicked() })) {
                    Label("Tune", systemImage: "slider.horizontal.3")
                }
                .fixedSize()
                .help("Tune (T)")
                .accessibilityLabel("Tune \(playback.title ?? "")")
                Toggle(isOn: sectionBinding(.scenes, toggle: { $0.scenesClicked() })) {
                    Label("Scenes", systemImage: "list.bullet")
                }
                .fixedSize()
                .help("Scenes (L)")
                .accessibilityLabel("Scenes for \(playback.purpose.name)")
            } else {
                PurposeMenu(playback: playback, catalog: catalog, style: .row, animation: animation)
                Spacer()
            }
        }
        .labelStyle(.titleAndIcon)
        .toggleStyle(.button)
        .buttonStyle(.accessoryBar)
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .controlSize(.regular)
    }

    private var timerMenu: some View {
        let left = playback.timerMinutesLeft
        return Menu {
            ForEach(ScenePlayback.timerPresets, id: \.self) { minutes in
                Button("\(minutes) minutes") { playback.setTimer(minutes: minutes) }
            }
            Menu("Custom") {
                ForEach(Self.customLengths, id: \.self) { minutes in
                    Button(Self.length(minutes)) { playback.setTimer(minutes: minutes) }
                }
            }
            Divider()
            Toggle("Off", isOn: Binding(get: { left == nil }, set: { _ in playback.setTimer(minutes: nil) }))
        } label: {
            if let left {
                Label("\(left) min", systemImage: "timer").labelStyle(.titleAndIcon).monospacedDigit()
            } else {
                Label("Sleep timer", systemImage: "timer").labelStyle(.iconOnly)
            }
        }
        .fixedSize()
        .help("Sleep timer")
        .accessibilityLabel("Sleep timer")
        .accessibilityValue(left.map { "\($0) minutes left" } ?? "Off")
    }

    /// "20 minutes", or "2 hours" for whole hours.
    private static func length(_ minutes: Int) -> String {
        minutes >= 60 && minutes % 60 == 0 ? "\(minutes / 60) hours" : "\(minutes) minutes"
    }

    /// On while `section` is open; a click sends the button's event to the menu state.
    private func sectionBinding(_ section: MenuState.Section, toggle: @escaping (inout MenuState) -> Void) -> Binding<
        Bool
    > {
        Binding(
            get: { menu.section == section },
            set: { _ in withAnimation(sectionAnimation) { toggle(&menu) } })
    }
}
