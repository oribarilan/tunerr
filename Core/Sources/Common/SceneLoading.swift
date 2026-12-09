import Conductor
import Foundation
import Renderer

extension ScenePlayer {
    /// Decodes the Scene file and every event clip, away from the main thread.
    @concurrent
    static func load(file: URL, audioFolder: URL) async throws -> ScenePlayer {
        let scene = try Conductor.Scene(file: file, audioFolder: audioFolder)
        let renderer = try SceneRenderer(scene: scene) { clip in
            try SceneRenderer.decodeClip(at: audioFolder.appending(path: clip))
        }
        return ScenePlayer(scene: scene, renderer: renderer)
    }

    /// Loads a Scene that the app bundles in `Scenes/<id>.json` and `Audio/<id>/`.
    @concurrent
    static func load(scene id: String, from bundle: Bundle = .main) async throws -> ScenePlayer {
        guard let file = bundle.url(forResource: id, withExtension: "json", subdirectory: "Scenes"),
            let resources = bundle.resourceURL
        else { throw CocoaError(.fileNoSuchFile) }
        return try await load(file: file, audioFolder: resources.appending(path: "Audio/\(id)"))
    }
}
