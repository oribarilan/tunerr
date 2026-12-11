import Conductor
import Foundation
import TestSupport
import Testing

@testable import Common

/// Loads a bundled Scene silent, from the repository.
@Sendable func silentPlayer(_ id: String) async throws -> ScenePlayer {
    let player = try await ScenePlayer.load(
        file: scenesFolder.appending(path: "\(id).json"), audioFolder: repo.appending(path: "Resources/Audio/\(id)"))
    await player.setOverallVolume(0)
    return player
}

/// A playback that loads the bundled Scenes silent and saves nothing.
@MainActor
func silentPlayback() -> ScenePlayback {
    ScenePlayback(load: silentPlayer)
}

/// Waits up to `seconds` for the condition, and returns whether it holds.
@MainActor
func waitUntil(seconds: Double = 5, _ condition: () -> Bool) async throws -> Bool {
    for _ in 0..<Int(seconds * 10) where !condition() {
        try await Task.sleep(for: .milliseconds(100))
    }
    return condition()
}

/// The tests that show a Scene in the system's Now Playing run one at a time, because they share it.
@MainActor @Suite(.serialized) struct SystemNowPlaying {}

extension SystemNowPlaying {
    @Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
    func pickingASceneWhileAnotherPlaysShowsItAtOnceAndCrossfades() async throws {
        let playback = silentPlayback()
        await playback.start("forest")
        let forest = try #require(playback.model)
        #expect(playback.sceneID == "forest" && playback.isPlaying)

        let pick = Task { await playback.start("night") }
        #expect(try await waitUntil { playback.sceneID == "night" })
        // The play/pause key already reaches the new Scene while the Forest fades out.
        #expect(NowPlaying.shared.target === playback.model)
        #expect(playback.isPlaying)
        #expect(!forest.playing)
        await pick.value
        await playback.stop()
    }

    @Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
    func aClickOnTheOpenScenePausedResumesIt() async throws {
        let playback = silentPlayback()
        await playback.start("forest")
        let forest = playback.model
        playback.togglePlay()
        #expect(!playback.isPlaying)

        await playback.start("forest")

        #expect(playback.model === forest)
        #expect(playback.isPlaying)
        await playback.stop()
    }

    @Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
    func aSceneStartsInThePurposePickedBeforeItAndSleepStartsTheTimer() async throws {
        let playback = silentPlayback()
        playback.setPurpose(.sleep)
        #expect(playback.purpose == .sleep)

        await playback.start("campfire")

        #expect(playback.model?.purpose == .sleep)
        #expect(playback.timerMinutesLeft != nil)
        await playback.stop()
        #expect(playback.sceneID == nil)
        #expect(playback.purpose == .sleep)
    }

    @Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
    func undoAfterRemixBringsBackTheVolumesAndTheSectionFromBefore() async throws {
        let playback = silentPlayback()
        await playback.start("forest")
        let model = try #require(playback.model)
        let before = model.controls
        let section = model.snapshot.section

        playback.remix()
        #expect(try await waitUntil { playback.undoMessage == "Remixed" })
        playback.undo()

        #expect(try await waitUntil { model.controls == before })
        #expect(playback.undoMessage == nil)
        #expect(try await waitUntil { model.snapshot.section == section })
        await playback.stop()
    }

    @Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
    func resetBringsBackTheDefaultsAndUndoTakesItBack() async throws {
        let playback = silentPlayback()
        await playback.start("forest")
        let model = try #require(playback.model)
        let defaults = model.controls
        model.setPurpose(.focus)

        model.resetToDefaults()
        #expect(model.atDefaults)
        #expect(playback.undoMessage == nil, "A Reset with nothing to reset offers no Undo")

        model.setControl(.volume, of: "birds", to: 0.1)
        let changed = model.controls
        #expect(!model.atDefaults)
        model.resetToDefaults()

        #expect(model.controls == defaults)
        #expect(model.atDefaults)
        #expect(model.purpose == .focus)
        #expect(playback.undoMessage == "Back to defaults")
        #expect(playback.undoLabel == "Undo reset")

        playback.undo()
        #expect(model.controls == changed)
        #expect(playback.undoMessage == nil)
        await playback.stop()
    }

    @Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
    func pausingForMacSleepStopsTheTimerAndWakingDoesNotPlay() async throws {
        let playback = silentPlayback()
        await playback.start("rain")
        playback.setTimer(minutes: 20)

        playback.pause()
        try await Task.sleep(for: .seconds(1.5))

        #expect(!playback.isPlaying)
        #expect(playback.timerMinutesLeft == 20)
        await playback.stop()
        // With nothing open, a pause does nothing.
        playback.pause()
        #expect(!playback.isPlaying)
    }

    @Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
    func afterARestartTheMenuShowsTheLastScenePausedWithItsTuningAndPurpose() async throws {
        let container = Storage.inMemory()
        let defaults = try #require(UserDefaults(suiteName: "restart-\(UUID())"))
        let first = ScenePlayback(context: container.mainContext, defaults: defaults, load: silentPlayer)
        await first.start("forest")
        let element = try #require(first.model?.scene.elements.first?.id)
        first.model?.setControl(.volume, of: element, to: 0.2)
        first.setPurpose(.sleep)
        await first.stop()

        let second = ScenePlayback(context: container.mainContext, defaults: defaults, load: silentPlayer)
        #expect(second.purpose == .sleep)
        await second.restoreLast(in: try SceneCatalog(folder: scenesFolder))

        #expect(second.sceneID == "forest")
        #expect(!second.isPlaying)
        #expect(second.model?.controls[element]?[.volume] == 0.2)
        #expect(second.model?.purpose == .sleep)
        // The restored Sleep has its timer, as picking Sleep gives one.
        #expect(second.timerMinutesLeft != nil)
        await second.stop()
    }

    @Test func withNoLastSceneTheRestoreOpensNothing() async throws {
        let defaults = try #require(UserDefaults(suiteName: "empty-\(UUID())"))
        let playback = ScenePlayback(context: Storage.inMemory().mainContext, defaults: defaults, load: silentPlayer)
        await playback.restoreLast(in: try SceneCatalog(folder: scenesFolder))
        #expect(playback.sceneID == nil)
        #expect(playback.purpose == .relax)
    }
}

extension SystemNowPlaying {
    /// Before a relaunch for an update, the Scene fades out but stays open, so it can play on if the install fails.
    @Test(.enabled(if: hasAudioOutput, "Needs an audio output device"))
    func theFadeBeforeARelaunchPausesAndKeepsTheSceneOpen() async throws {
        let playback = silentPlayback()
        await playback.start("drift")
        #expect(playback.isPlaying)
        await playback.fadeOutForRelaunch()
        #expect(!playback.isPlaying)
        #expect(playback.sceneID == "drift")
        await playback.stop()
    }
}
