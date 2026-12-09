import SwiftUI

/// The hidden test panel. A long press on the Scene name opens it, and so does the test panel button while Show test
/// panel is on.
struct TestPanel: View {
    @Bindable var model: PlayerModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Toggle(
                    "Fast-forward", isOn: Binding(get: { model.fastForward }, set: { model.setFastForward($0) })
                )
                .accessibilityIdentifier("fastForward")
                SwiftUI.Section("Latest event") {
                    Text(model.snapshot.latestLine ?? "None yet").accessibilityIdentifier("latestEvent")
                }
                LabeledContent(
                    "Sleep settle", value: model.snapshot.settle.formatted(.percent.precision(.fractionLength(0))))
            }
            .navigationTitle("Test panel")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                Button("Done") { dismiss() }.accessibilityIdentifier("testPanelDone")
            }
        }
        .presentationDetents([.medium])
    }
}
