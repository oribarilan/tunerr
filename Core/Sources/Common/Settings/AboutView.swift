import Foundation
import SwiftUI

/// The app's name and its line, the app version, the core version, the license of the code, the source repository,
/// what Tunerr is not and the line that credits the sound makers.
public struct AboutView: View {
    /// The source repository. It has no public address yet, so About shows no link until this is set.
    static let repositoryURL: URL? = nil
    public init() {}

    public var body: some View {
        Form {
            Section {
                VStack(spacing: 2) {
                    Text("Tunerr")
                        .font(.system(.title, design: .serif, weight: .semibold))
                    Text("Silence is overrated.")
                        .font(.system(.callout, design: .serif).italic())
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("appName")
                .listRowBackground(Color.clear)
            }
            if let version = Self.version {
                LabeledContent("Version", value: version)
                    .accessibilityIdentifier("version")
            }
            LabeledContent("Core", value: CoreVersion.current)
                .accessibilityIdentifier("coreVersion")
            Section {
                Text("The code is open source under the Mozilla Public License 2.0.")
                if let url = Self.repositoryURL {
                    Link("Source code", destination: url)
                }
            }
            Section {
                Text(
                    "Tunerr plays sounds for relaxing, focusing and sleeping. It is not a medical device and does not "
                        + "diagnose or treat any condition.")
            }
            Section {
                Text("Sounds from the Freesound community")
                    .accessibilityIdentifier("freesoundCredit")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("About")
    }

    /// The app's version and build from the bundle, such as "1.0.0 (1)". Nil when the bundle has no version.
    static var version: String? {
        let info = Bundle.main.infoDictionary ?? [:]
        guard let version = info["CFBundleShortVersionString"] as? String else { return nil }
        guard let build = info["CFBundleVersion"] as? String else { return version }
        return "\(version) (\(build))"
    }
}
