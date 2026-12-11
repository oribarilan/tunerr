import Conductor
import SwiftUI

/// Tune on the raised panel: the overall volume, the user Dials, which the panel hides while Tune is open, and one row
/// per Element. The Scene keeps playing.
struct TuneView: View {
    @Bindable var model: PlayerModel
    let ink: Color
    let land: Color

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Tune").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Reset") { model.resetToDefaults() }
                    .opacity(model.atDefaults ? 0.4 : 0.78)
                    .disabled(model.atDefaults)
                    .padding(.trailing, 18)
                    .accessibilityLabel("Reset to defaults")
                    .accessibilityHint("Brings back the default levels of \(model.scene.title)")
                    .accessibilityIdentifier("tuneReset")
                Button("Done") { model.setTuning(false) }
                    .font(.body.weight(.semibold))
                    .accessibilityLabel("Close Tune")
                    .accessibilityIdentifier("tuneDone")
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        Image(systemName: "speaker.wave.2.fill").opacity(0.72).accessibilityHidden(true)
                        LabelledSlider(
                            label: "Overall volume", valueText: Control.percent(model.overallVolume),
                            value: Binding(get: { model.overallVolume }, set: { model.setOverallVolume($0) }))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(ink.opacity(0.08), in: RoundedRectangle(cornerRadius: 22))
                    let dials = model.scene.dials.filter { $0.user != nil }
                    if !dials.isEmpty {
                        heading("Dials")
                        VStack(spacing: 0) {
                            ForEach(dials, id: \.id) { dial in
                                DialRow(model: model, dial: dial, labelWidth: 108, wordsWidth: 80)
                                    .font(.subheadline)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                            }
                        }
                        .background(ink.opacity(0.08), in: RoundedRectangle(cornerRadius: 22))
                    }
                    heading("Elements")
                    VStack(spacing: 0) {
                        let elements = model.scene.elements.filter(\.inTune)
                        ForEach(elements, id: \.id) { element in
                            if element.id != elements.first?.id { Divider().overlay(ink.opacity(0.18)) }
                            ElementRow(model: model, element: element, ink: ink, land: land)
                        }
                    }
                    .background(ink.opacity(0.08), in: RoundedRectangle(cornerRadius: 22))
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 20)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .foregroundStyle(ink)
        .tint(ink)
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .textCase(.uppercase)
            .opacity(0.72)
            .padding(.leading, 16)
            .padding(.top, 12)
            .accessibilityAddTraits(.isHeader)
    }
}

/// One Element: its name, Volume and activity dot, and behind the expand button its other Controls in slot order and
/// its variant toggles. An Element with neither, such as a noise, has no expand button.
struct ElementRow: View {
    @Bindable var model: PlayerModel
    let element: SceneElement
    let ink: Color
    let land: Color
    var metrics = Metrics.phone

    /// The row's sizes: the phone's Tune panel, or the smaller Mac menu.
    struct Metrics {
        var nameWidth: Double
        var buttonSize: Double
        var leading: Double
        var trailing: Double
        var nameFont: Font

        static let phone = Metrics(nameWidth: 118, buttonSize: 32, leading: 16, trailing: 12, nameFont: .subheadline)
        static let menu = Metrics(nameWidth: 84, buttonSize: 22, leading: 10, trailing: 4, nameFont: .system(size: 13))
    }
    @Environment(\.dynamicTypeSize) private var typeSize

    private var state: ControlState? { model.controls[element.id] }
    private var expanded: Bool { model.expanded == element.id }
    private var active: Bool { model.snapshot.active.contains(element.id) }
    /// A composed Element's recordings are the pitches of its notes, which the composer picks, so it has no toggles.
    private var hasToggles: Bool {
        let composed = if case .composed = element.timing { true } else { false }
        return !element.sound.variants.isEmpty && !composed
    }
    private var expands: Bool { element.controls.slots != [.volume] || hasToggles }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            let layout =
                typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                HStack(spacing: 8) {
                    Circle()
                        .fill(ink)
                        .frame(width: 8, height: 8)
                        .opacity(active ? 1 : 0.22)
                        .scaleEffect(active ? 1.35 : 1)
                        .animation(.easeOut(duration: active ? 0.08 : 0.5), value: active)
                        .accessibilityHidden(true)
                    Text(element.name).font(metrics.nameFont)
                }
                .frame(minWidth: metrics.nameWidth, alignment: .leading)
                HStack(spacing: 10) {
                    slider(.volume)
                    if expands {
                        expandButton
                    } else {
                        Color.clear.frame(width: metrics.buttonSize, height: metrics.buttonSize)
                    }
                }
            }
            if expanded {
                ForEach(element.controls.slots.filter { $0 != .volume }, id: \.self) { slot in
                    HStack(spacing: 10) {
                        Text(element.controls[slot]?.label ?? "").font(.footnote).frame(
                            minWidth: 80, alignment: .leading
                        )
                        .accessibilityHidden(true)
                        slider(slot)
                    }
                }
                if hasToggles { variantToggles }
            }
        }
        .padding(.vertical, 8)
        .padding(.leading, metrics.leading)
        .padding(.trailing, metrics.trailing)
    }

    private var expandButton: some View {
        Button {
            model.expanded = expanded ? nil : element.id
        } label: {
            Image(systemName: "chevron.right")
                .rotationEffect(.degrees(expanded ? 90 : 0))
                .frame(width: metrics.buttonSize, height: metrics.buttonSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("More for \(element.name)")
        .accessibilityValue(expanded ? "Shown" : "Hidden")
        .accessibilityIdentifier("\(element.id).expand")
    }

    private func slider(_ slot: ControlSlot) -> some View {
        let control = element.controls[slot]
        let value = state?[slot] ?? 0
        return LabelledSlider(
            label: "\(element.name), \(control?.label ?? "")", valueText: control?.valueText(value) ?? "",
            value: Binding(get: { value }, set: { model.setControl(slot, of: element.id, to: $0) })
        )
        .accessibilityIdentifier("\(element.id).\(slot)")
    }

    private var variantToggles: some View {
        HStack(spacing: 6) {
            Text("Recordings").font(.footnote).opacity(0.72).accessibilityHidden(true)
            ForEach(element.sound.variants.indices, id: \.self) { index in
                let letter = String(UnicodeScalar(UInt8(65 + index)))
                Toggle(
                    letter,
                    isOn: Binding(
                        get: { state?.variantsOn[index] ?? false },
                        set: { model.setVariant(index, of: element.id, on: $0) })
                )
                .toggleStyle(RecordingToggleStyle(ink: ink, land: land))
                .accessibilityLabel("\(element.name), recording \(letter)")
                .accessibilityIdentifier("\(element.id).recording\(letter)")
            }
        }
        .padding(.vertical, 2)
    }
}

/// A recording that is on is filled with the ink; one that is off is not.
private struct RecordingToggleStyle: ToggleStyle {
    let ink: Color
    let land: Color

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            configuration.label
                .font(.footnote.weight(.semibold))
                .foregroundStyle(configuration.isOn ? land : ink)
                .frame(minWidth: 34, minHeight: 30)
                .padding(.horizontal, 4)
                .background(configuration.isOn ? ink : ink.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}
