#if TUNERR_UPDATES
    import Sparkle
    import SwiftUI

    /// The update rows of Settings General: automatic checks, on by default, and automatic download and install, off by
    /// default and disabled while checks are off. Check Now shows the result in Sparkle's window.
    struct UpdateSettings: View {
        let updater: SPUUpdater
        @State private var checks: Bool
        @State private var downloads: Bool
        @State private var canCheck = false
        @State private var lastCheck: Date?

        init(updater: SPUUpdater) {
            self.updater = updater
            _checks = State(initialValue: updater.automaticallyChecksForUpdates)
            _downloads = State(initialValue: updater.automaticallyDownloadsUpdates)
        }

        var body: some View {
            Section {
                Toggle("Check for updates automatically", isOn: $checks)
                Toggle("Download and install updates automatically", isOn: $downloads)
                    .disabled(!checks)
                LabeledContent {
                    Button("Check Now") { updater.checkForUpdates() }
                        .disabled(!canCheck)
                } label: {
                    Text("Last checked")
                    Text(lastCheck?.formatted(date: .abbreviated, time: .shortened) ?? "Never")
                }
            }
            .onChange(of: checks) { _, on in updater.automaticallyChecksForUpdates = on }
            .onChange(of: downloads) { _, on in updater.automaticallyDownloadsUpdates = on }
            // Sparkle can change both settings too, as when the user answers its own window.
            .onReceive(updater.publisher(for: \.automaticallyChecksForUpdates)) { checks = $0 }
            .onReceive(updater.publisher(for: \.automaticallyDownloadsUpdates)) { downloads = $0 }
            .onReceive(updater.publisher(for: \.canCheckForUpdates)) { canCheck = $0 }
            .onReceive(updater.publisher(for: \.lastUpdateCheckDate)) { lastCheck = $0 }
        }
    }
#endif
