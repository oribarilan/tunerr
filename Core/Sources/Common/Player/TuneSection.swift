import Conductor
import PlayerLayout
import SwiftUI

/// Tune at the Mac menu's size: the user Dials and the phone's Element rows. The overall volume has its own slider
/// under the menu's card, so Tune leaves it out. The Scene keeps playing while the listener tunes. It shows nothing
/// while no Scene is open.
public struct TuneSection: View {
    private let playback: ScenePlayback
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(playback: ScenePlayback) {
        self.playback = playback
    }

    public var body: some View {
        if let model = playback.model {
            let dials = model.scene.dials.filter { $0.user != nil }
            VStack(alignment: .leading, spacing: 0) {
                if !dials.isEmpty {
                    heading("Dials")
                    group {
                        ForEach(dials, id: \.id) { dial in
                            DialRow(model: model, dial: dial, labelWidth: 74, wordsWidth: 64)
                                .font(.system(size: 13))
                                .padding(.vertical, 4)
                        }
                    }
                }
                HStack(alignment: .firstTextBaseline) {
                    heading("Elements")
                    Spacer()
                    Button("Reset") { model.resetToDefaults() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(model.atDefaults ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.tint))
                        .disabled(model.atDefaults)
                        .padding(.trailing, 6)
                        .help("Bring back the default levels of \(model.scene.title)")
                        .accessibilityLabel("Reset to defaults")
                        .accessibilityIdentifier("tuneReset")
                }
                group {
                    let elements = model.scene.elements.filter(\.inTune)
                    ForEach(elements, id: \.id) { element in
                        if element.id != elements.first?.id { Divider() }
                        ElementRow(
                            model: model, element: element, ink: .accentColor, land: .white, metrics: .menu)
                    }
                }
            }
            .padding(.horizontal, 2)
            // An Element row opens with the menu's curve and time, so the menu's window grows and shrinks with it.
            .animation(reduceMotion ? nil : .easeInOut(duration: MenuLayout.sectionSeconds), value: model.expanded)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Tune \(model.scene.title)")
        }
    }

    private func group(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(spacing: 0, content: content)
            .padding(.horizontal, 10)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.leading, 6)
            .padding(.top, 8)
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }

}
