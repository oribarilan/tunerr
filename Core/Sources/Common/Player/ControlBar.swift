import SwiftUI

/// The bar on the panel: the Timer, Remix, Tune and, where the app keeps named Mixes, Save.
struct ControlBar: View {
    @Bindable var model: PlayerModel
    let ink: Color
    @State private var mixName = ""

    var body: some View {
        HStack(spacing: 0) {
            barButton(model.snapshot.timerMinutesLeft.map { "\($0) min" } ?? "Timer", icon: "timer") {
                model.timerMenuOpen = true
            }
            .accessibilityLabel("Timer")
            .accessibilityValue(model.snapshot.timerMinutesLeft.map { "\($0) minutes left" } ?? "Off")
            .accessibilityIdentifier("timer")
            .popover(isPresented: $model.timerMenuOpen) {
                TimerMenu(model: model).presentationCompactAdaptation(.popover)
            }
            barButton("Remix", icon: "arrow.triangle.2.circlepath") { model.remix() }
                .accessibilityHint("New Element levels and a new Section")
                .accessibilityIdentifier("remix")
            barButton("Tune", icon: "slider.horizontal.3", selected: model.panel.isTuning) {
                model.setTuning(!model.panel.isTuning)
            }
            .accessibilityAddTraits(model.panel.isTuning ? .isSelected : [])
            .accessibilityIdentifier("tune")
            if model.mixes != nil {
                barButton("Save", icon: "bookmark") {
                    mixName = model.suggestedMixName
                    model.saveOpen = true
                }
                .accessibilityHint("Saves this sound as a named Mix")
                .accessibilityIdentifier("save")
            }
        }
        .alert("Save Mix", isPresented: $model.saveOpen) {
            TextField("Name", text: $mixName)
                .accessibilityIdentifier("mixName")
            Button("Save") { model.saveMix(named: mixName) }
                .accessibilityIdentifier("saveMix")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The Mix keeps your changes to \(model.scene.title) and the Purpose.")
        }
        .foregroundStyle(ink)
        .overlay(alignment: .top) {
            Rectangle().fill(ink.opacity(0.18)).frame(height: 0.5)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// A selected button underlines its title.
    private func barButton(
        _ title: String, icon: String, selected: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 21)).frame(height: 24)
                Text(title).font(.caption.weight(.semibold)).underline(selected).lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // The bar caps its text size, so a long press shows the button large.
        .accessibilityShowsLargeContentViewer()
    }
}
