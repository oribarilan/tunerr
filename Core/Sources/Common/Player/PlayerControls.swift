import Conductor
import SwiftUI

/// A slider that VoiceOver reads with its label and its value in words.
struct LabelledSlider: View {
    let label: String
    let valueText: String
    @Binding var value: Double

    var body: some View {
        Slider(value: $value, in: 0...1)
            .accessibilityLabel(label)
            .accessibilityValue(valueText)
    }
}

/// A slider for each Dial that the user sets. A Scene with none, such as the Forest, shows nothing here.
struct UserDials: View {
    @Bindable var model: PlayerModel
    let ink: Color

    var body: some View {
        HStack(spacing: 10) {
            ForEach(model.scene.dials.filter { $0.user != nil }, id: \.id) { dial in
                let value = model.userDials[dial.id] ?? 0
                let words = dial.user?.valueText(value) ?? ""
                VStack(spacing: 0) {
                    HStack {
                        Text(dial.label)
                        Spacer()
                        Text(words).opacity(0.8)
                    }
                    .font(.subheadline.weight(.semibold))
                    .accessibilityHidden(true)
                    LabelledSlider(
                        label: dial.label, valueText: words,
                        value: Binding(get: { value }, set: { model.setUserDial(dial.id, to: $0) }))
                }
            }
        }
        .padding(.horizontal, 24)
        .foregroundStyle(ink)
        .tint(ink)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// One user Dial in Tune: its name, its slider and its value in words.
struct DialRow: View {
    @Bindable var model: PlayerModel
    let dial: Dial
    let labelWidth: Double
    let wordsWidth: Double

    var body: some View {
        let value = model.userDials[dial.id] ?? 0
        let words = dial.user?.valueText(value) ?? ""
        HStack(spacing: 10) {
            Text(dial.label).frame(width: labelWidth, alignment: .leading).accessibilityHidden(true)
            LabelledSlider(
                label: dial.label, valueText: words,
                value: Binding(get: { value }, set: { model.setUserDial(dial.id, to: $0) }))
            Text(words).foregroundStyle(.secondary).frame(width: wordsWidth, alignment: .trailing)
                .accessibilityHidden(true)
        }
    }
}

extension Control {
    /// The setting in the Control's own words, or as a percentage when it has none.
    func valueText(_ value: Double) -> String {
        guard !words.isEmpty else { return Self.percent(value) }
        return words[min(words.count - 1, Int(value * Double(words.count)))]
    }

    static func percent(_ value: Double) -> String {
        "\(Int((value * 100).rounded())) percent"
    }
}
