import Common
import Foundation
import Testing

/// The Scene files and the audio that the apps bundle, in the repository's `Resources/`.
private let bundledResources = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "Resources")

/// The Scene files of a folder, decoded without hiding any. A file that fails to decode does not stop the test
/// process: `check()` throws it, so only the tests that need the Scenes fail.
public struct BundledScenes: Sendable {
    /// The names of the Scene files, without `.json`.
    public let fileIDs: [String]
    /// The recorded scenes (see `SceneKind.isRecorded`). Empty when a file fails to decode.
    public let recordedIDs: [String]
    private let scenes: Result<[SceneSummary], any Error>

    public init(folder: URL) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        fileIDs = names.filter { $0.hasSuffix(".json") }.map { String($0.dropLast(".json".count)) }.sorted()
        scenes = Result { try SceneCatalog(folder: folder).scenes }
        recordedIDs = ((try? scenes.get()) ?? []).filter(\.kind.isRecorded).map(\.id).sorted()
    }

    /// Throws the error of a Scene file that failed to decode.
    public func check() throws {
        _ = try scenes.get()
    }
}

private let bundledScenes = BundledScenes(folder: bundledResources.appending(path: "Scenes"))

/// The recorded scenes of the repository, whose audio lives in a private repo.
public let recordedSceneIDs = bundledScenes.recordedIDs

/// Whether every recorded scene has its audio folder. A clone without access to the private repo has none until
/// `scripts/fetch-recordings.py` copies them.
public let recordingsPresent = recordedSceneIDs.allSatisfy {
    FileManager.default.fileExists(atPath: bundledResources.appending(path: "Audio/\($0)/manifest.json").path)
}

/// The bundled Scene ids, without the recorded scenes when the recordings are missing: the arguments of a test over
/// every Scene that loads its audio, so the music scenes and Noise still run.
public let playableSceneIDs = bundledScenes.fileIDs.filter { recordingsPresent || !recordedSceneIDs.contains($0) }

extension Trait where Self == ConditionTrait {
    /// Skips a test that reads the audio of a recorded scene when the recordings are missing. When a Scene file fails
    /// to decode, the test fails with that error.
    public static var needsRecordings: Self {
        .enabled("Run python3 -I scripts/fetch-recordings.py to fetch the recordings") {
            try bundledScenes.check()
            return recordingsPresent
        }
    }
}
