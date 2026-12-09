import Conductor
import Foundation
import Renderer
import Testing

@testable import Common

/// The repository root. The tests read the files that the apps bundle.
let repo = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

let scenesFolder = repo.appending(path: "Resources/Scenes")

/// The ids of the bundled Scenes: the names of the Scene files, so a new file needs no edit here.
let sceneIDs = try! FileManager.default.contentsOfDirectory(atPath: scenesFolder.path)
    .filter { $0.hasSuffix(".json") }.map { String($0.dropLast(".json".count)) }.sorted()

/// A bundled Scene file as plain JSON, read without the app's decoders.
func sceneFile(_ id: String) throws -> [String: Any] {
    let object = try JSONSerialization.jsonObject(with: Data(contentsOf: scenesFolder.appending(path: "\(id).json")))
    return try #require(object as? [String: Any], "\(id)")
}

/// What a bundled Scene file says about `purpose`: nil when the Scene fits, or else the reason it gives.
func unfitReasonInFile(_ id: String, _ purpose: Purpose) throws -> String? {
    let fit = try #require(try sceneFile(id)["fit"] as? [String: Any], "\(id)")
    return fit["\(purpose)"] as? String
}

/// A bundled Scene, loaded as the app loads it.
func bundledScene(_ id: String) throws -> Conductor.Scene {
    try Conductor.Scene(
        file: scenesFolder.appending(path: "\(id).json"), audioFolder: repo.appending(path: "Resources/Audio/\(id)"))
}

func credits() throws -> [Credit] {
    try Credit.list(file: repo.appending(path: "Resources/credits.json"))
}
