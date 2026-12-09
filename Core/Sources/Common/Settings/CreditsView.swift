import SwiftUI
import os

/// Every bundled sound by Scene, in the order of the scene list, with its title, author and license, and the licenses
/// with their pages. A tap on a sound opens its Freesound page in the browser. The Mac app adds the licenses of the
/// software it bundles under Software.
public struct CreditsView: View {
    private struct SceneCredits: Identifiable {
        var scene: SceneSummary
        var credits: [Credit]
        var id: String { scene.id }
    }

    /// The Scenes as the scene list loaded them. Nil when they could not load.
    let catalog: SceneCatalog?
    /// The full license text of the bundled software. Nil shows no Software section.
    let software: String?
    @State private var sections: [SceneCredits] = []
    /// Each license once, with its page.
    @State private var licenses: [(name: String, url: URL)] = []
    @State private var failed = false

    public init(catalog: SceneCatalog?, software: String? = nil) {
        self.catalog = catalog
        self.software = software
    }

    public var body: some View {
        List {
            ForEach(sections) { section in
                Section(section.scene.title) {
                    if section.scene.kind == .noise {
                        Text("Made on the device, with no recordings.").foregroundStyle(.secondary)
                    }
                    ForEach(section.credits, id: \.url) { credit in
                        row(credit)
                    }
                }
            }
            if !licenses.isEmpty {
                Section("Licenses") {
                    ForEach(licenses, id: \.name) { license in
                        Link(license.name, destination: license.url)
                            .accessibilityHint("Opens the license")
                            .accessibilityIdentifier("license.\(license.name)")
                    }
                }
            }
            if let software {
                Section("Software") {
                    Text(software)
                        .font(.footnote)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("credits.software")
                }
            }
        }
        .overlay {
            if failed { Text("The credits could not load.") }
        }
        .navigationTitle("Credits")
        .task {
            do {
                guard let catalog else { throw CocoaError(.fileReadCorruptFile) }
                let credits = try Credit.bundled()
                sections = catalog.scenes.map { scene in
                    SceneCredits(scene: scene, credits: credits.filter { $0.scene == scene.id })
                }
                let pages = Dictionary(credits.map { ($0.license, $0.licenseURL) }) { first, _ in first }
                licenses = pages.sorted { $0.key < $1.key }.map { (name: $0.key, url: $0.value) }
            } catch {
                Logger(subsystem: "app.tunerr", category: "App").error(
                    "Could not read the credits: \(error, privacy: .public)")
                failed = true
            }
        }
    }

    /// The title shows in the tint colour, as a link does.
    private func row(_ credit: Credit) -> some View {
        Link(destination: credit.url) {
            VStack(alignment: .leading, spacing: 2) {
                Text(credit.title)
                // A plain colour, so the line stays grey inside the link.
                Text(details(credit)).font(.footnote).foregroundStyle(Color.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("\(credit.title), by \(credit.author), \(credit.license)")
        .accessibilityHint("Opens the sound's Freesound page")
        // The identifier carries the page that a tap opens, so a UI test can check it without leaving the app.
        .accessibilityIdentifier("credit.\(credit.scene):\(credit.url.absoluteString)")
    }

    /// The author and the license, and the number of bundled clips when the app cut the sound into several.
    private func details(_ credit: Credit) -> String {
        let clips = credit.files.count > 1 ? " · \(credit.files.count) clips" : ""
        return "\(credit.author) · \(credit.license)\(clips)"
    }
}
