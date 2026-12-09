import Renderer
import SwiftUI

/// The Settings screen: the other-audio mode, Credits, the Show test panel switch and About. It is a plain form, so
/// that either app can show it. The host gives it a navigation stack for Credits and About, and the Scenes it loaded,
/// which the Credits page lists.
public struct SettingsView: View {
    private let catalog: SceneCatalog?
    @Bindable private var settings: PlaybackSettings

    public init(catalog: SceneCatalog?, settings: PlaybackSettings = .shared) {
        self.catalog = catalog
        self.settings = settings
    }

    public var body: some View {
        Form {
            Section {
                Picker("Other audio", selection: $settings.otherAudio) {
                    ForEach(OtherAudioMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("Other audio")
            } footer: {
                Text(
                    "For this iPhone only. The lock screen, Control Center and AirPods control Tunerr only with Pause "
                        + "other audio."
                )
                .accessibilityIdentifier("otherAudioNote")
            }
            // The add-sound-profile change adds Sound setup here.
            Section {
                NavigationLink("Credits") { CreditsView(catalog: catalog) }
                    .accessibilityIdentifier("credits")
                Toggle("Show test panel", isOn: $settings.showTestPanel)
                    .accessibilityIdentifier("showTestPanel")
                NavigationLink("About") { AboutView() }
                    .accessibilityIdentifier("about")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
    }
}
