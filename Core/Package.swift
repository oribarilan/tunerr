// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Core",
    platforms: [.iOS("27.0"), .macOS("27.0")],
    products: [
        // The apps import only Common. The UI tests also import PlayerLayout to check the control places, and Common to
        // read the bundled Scenes.
        .library(name: "Common", targets: ["Common"]),
        .library(name: "PlayerLayout", targets: ["PlayerLayout"]),
    ],
    targets: [
        // The scene logic. It does not import AVFoundation, so its tests run fast and make no sound.
        .target(name: "Conductor"),
        // Plays the conductor's commands through AVAudioEngine.
        .target(name: "Renderer", dependencies: ["Conductor"]),
        // The player screen's logic and layout, without UI.
        .target(name: "PlayerLayout"),
        // The parts that the iPhone app and the Mac app share: scene loading, the player and its views.
        .target(name: "Common", dependencies: ["Conductor", "Renderer", "PlayerLayout"]),
        // What the tests share: whether the private recordings are here, and the trait that skips a test without them.
        .target(name: "TestSupport", dependencies: ["Common"], path: "Tests/TestSupport"),
        .testTarget(name: "ConductorTests", dependencies: ["Conductor", "TestSupport"]),
        .testTarget(name: "RendererTests", dependencies: ["Renderer", "Conductor", "TestSupport"]),
        .testTarget(name: "PlayerLayoutTests", dependencies: ["PlayerLayout"]),
        // Tests of the Forest that the app bundles, with its real scene file and audio.
        .testTarget(name: "ForestTests", dependencies: ["Renderer", "Conductor", "TestSupport"]),
        .testTarget(name: "CommonTests", dependencies: ["Common", "Conductor", "Renderer", "TestSupport"]),
    ],
    swiftLanguageModes: [.v6]
)
