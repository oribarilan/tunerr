import SwiftUI

/// The Timer choices: the presets, a custom time and Off.
struct TimerMenu: View {
    @Bindable var model: PlayerModel
    @State private var customOpen = false
    @State private var customMinutes = 20

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(SleepTimer.presets, id: \.self) { minutes in
                row("\(minutes) minutes", identifier: "timer.\(minutes)") { model.setTimer(minutes: minutes) }
            }
            row("Custom", identifier: "timer.custom") { customOpen.toggle() }
            if customOpen {
                HStack(spacing: 12) {
                    Stepper(
                        "\(customMinutes) minutes", value: $customMinutes, in: SleepTimer.customMinutes, step: 5)
                    Button("Start") { model.setTimer(minutes: customMinutes) }
                        .accessibilityIdentifier("timer.start")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            row("Off", identifier: "timer.off", checked: model.snapshot.timerMinutesLeft == nil) {
                model.setTimer(minutes: nil)
            }
        }
        .padding(.vertical, 6)
        .frame(minWidth: 260)
    }

    private func row(
        _ title: String, identifier: String, checked: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack {
                Text(title).font(.body)
                Spacer(minLength: 12)
                Image(systemName: "checkmark").opacity(checked ? 1 : 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(checked ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}
