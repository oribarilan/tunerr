import Foundation
import TestSupport
import Testing

@Test func aSceneFileThatFailsToDecodeFailsTheCheckInsteadOfTheProcess() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "broken-scenes-\(UUID())")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    try Data("{ not json".utf8).write(to: folder.appending(path: "forest.json"))

    let scenes = BundledScenes(folder: folder)

    #expect(scenes.fileIDs == ["forest"])
    #expect(scenes.recordedIDs.isEmpty)
    #expect(throws: (any Error).self) { try scenes.check() }
}

@Test func theRepositorysSceneFilesDecode() throws {
    try BundledScenes(folder: scenesFolder).check()
}
