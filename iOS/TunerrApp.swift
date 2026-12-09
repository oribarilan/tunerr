import Common
import SwiftUI
import os

@main
struct TunerrApp: App {
    /// Read before the first frame, so that Home's first frame shows its Scenes. Nil when they could not load.
    private let catalog: SceneCatalog? = {
        do {
            return try SceneCatalog.bundled()
        } catch {
            Logger(subsystem: "app.tunerr", category: "App").error(
                "Could not read the scenes: \(error, privacy: .public)")
            return nil
        }
    }()

    var body: some SwiftUI.Scene {
        WindowGroup {
            HomeView(catalog: catalog)
                .modelContainer(Storage.container)
                .environment(\.headEstimate, HeadEstimate.bottom(title:screenWidth:typeSize:))
        }
    }
}
