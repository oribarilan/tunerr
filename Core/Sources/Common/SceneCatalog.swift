import Conductor
import Foundation

/// The kind of a Scene. Each Scene has one.
public enum SceneKind: String, CaseIterable, Decodable, Sendable {
    case nature, urban, music, noise

    /// Whether the Scene's audio is recordings by other people, which live in the private repo and are missing from a
    /// clone without access. Only the music, rendered by tools/music-render, and Noise, made on the device, are ours.
    /// `scripts/recorded_scenes.py` has the same rule for the scripts.
    public var isRecorded: Bool { self != .music && self != .noise }
}

/// Whether a Scene fits a Purpose. The file gives `true`, or a reason in plain sound words why it does not fit.
public enum Fit: Equatable, Sendable, Decodable {
    case fits
    case unfit(reason: String)

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let reason = try? container.decode(String.self) {
            self = .unfit(reason: reason)
        } else if try container.decode(Bool.self) {
            self = .fits
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "A fit is true or a reason")
        }
    }
}

/// A bundled Scene as a list shows it, read from the fields of its Scene file that the conductor ignores.
public struct SceneSummary: Identifiable, Sendable, Decodable {
    public var id: String
    public var title: String
    /// One short line about the Scene, as Home's caption shows it.
    public var line: String
    public var kind: SceneKind
    /// The name of the scene's SF Symbol.
    public var symbol: String
    /// A value for every Purpose.
    public var fit: [Purpose: Fit]

    private struct FitFile: Decodable {
        var relax: Fit
        var focus: Fit
        var sleep: Fit
    }

    private enum CodingKeys: CodingKey {
        case id, title, line, kind, symbol, fit
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        line = try container.decode(String.self, forKey: .line)
        kind = try container.decode(SceneKind.self, forKey: .kind)
        symbol = try container.decode(String.self, forKey: .symbol)
        let fit = try container.decode(FitFile.self, forKey: .fit)
        self.fit = [.relax: fit.relax, .focus: fit.focus, .sleep: fit.sleep]
    }
}

/// The Scenes in a folder of Scene files, such as the app's `Scenes/`.
public struct SceneCatalog: Sendable {
    /// In the order of the kinds, each kind by title.
    public var scenes: [SceneSummary]

    /// `audio` is the folder that holds each Scene's `<id>/manifest.json`, as the app's `Audio/` does. With it, a
    /// recorded Scene (see `SceneKind.isRecorded`) that has no manifest there is left out.
    public init(folder: URL, audio: URL? = nil) throws {
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
        let order = { (scene: SceneSummary) in (SceneKind.allCases.firstIndex(of: scene.kind)!, scene.title) }
        let hasAudio = { (scene: SceneSummary) in
            guard let audio, scene.kind.isRecorded else { return true }
            return FileManager.default.fileExists(atPath: audio.appending(path: "\(scene.id)/manifest.json").path)
        }
        scenes = try files.map { try JSONDecoder().decode(SceneSummary.self, from: Data(contentsOf: $0)) }
            .filter(hasAudio)
            .sorted { order($0) < order($1) }
    }

    /// The Scenes that the app bundles in `Scenes/`. A build without the private recordings has no audio folder for the
    /// recorded scenes, so they are hidden; Noise and the music scenes stay.
    public static func bundled(in bundle: Bundle = .main) throws -> SceneCatalog {
        guard let resources = bundle.resourceURL else { throw CocoaError(.fileNoSuchFile) }
        return try SceneCatalog(folder: resources.appending(path: "Scenes"), audio: resources.appending(path: "Audio"))
    }
}

extension SceneCatalog {
    /// The Scenes that fit `purpose`, grouped by kind in the order of the kinds, each group in the catalog's order.
    /// A kind with no Scene that fits has no group.
    public func groups(fitting purpose: Purpose) -> [(kind: SceneKind, scenes: [SceneSummary])] {
        SceneKind.allCases.compactMap { kind in
            let scenes = scenes.filter { $0.kind == kind && $0.fit[purpose] == .fits }
            return scenes.isEmpty ? nil : (kind, scenes)
        }
    }

    /// The Scenes that do not fit `purpose`, each with its reason, in the catalog's order.
    public func unfit(for purpose: Purpose) -> [(scene: SceneSummary, reason: String)] {
        scenes.compactMap { scene in scene.unfitReason(purpose).map { (scene, $0) } }
    }

    public func scene(_ id: String?) -> SceneSummary? {
        scenes.first { $0.id == id }
    }
}

extension SceneSummary {
    /// Nil when the Scene fits `purpose`, or else why it does not.
    public func unfitReason(_ purpose: Purpose) -> String? {
        guard case .unfit(let reason) = fit[purpose] else { return nil }
        return reason
    }
}

extension SceneKind {
    /// The kind's name, such as "Nature", as Home, All scenes and the Mac menu show it.
    public var title: String { rawValue.capitalized }

    /// The name of no kind filter, as Home's kind row and All scenes show it.
    public static let allTitle = "All"
}
