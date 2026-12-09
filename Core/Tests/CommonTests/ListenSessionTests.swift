import Conductor
import Foundation
import SwiftData
import TestSupport
import Testing

@testable import Common
@testable import Renderer

/// The players that a test's session loaded, newest last.
@MainActor
final class LoadedPlayers {
    var players: [ScenePlayer] = []
}

/// A session over an in-memory store that loads the bundled Scenes silent. It calls `deactivate` to end the audio
/// session.
@MainActor
func silentSession(
    deactivate: @escaping @MainActor () -> Void = {}
) -> (session: ListenSession, history: PlayHistory, container: ModelContainer, loaded: LoadedPlayers) {
    let container = Storage.inMemory()
    let history = PlayHistory(context: container.mainContext)
    let loaded = LoadedPlayers()
    let session = ListenSession(
        context: container.mainContext, history: history, library: nil, deactivate: deactivate
    ) { id in
        let player = try await silentPlayer(id)
        await MainActor.run { loaded.players.append(player) }
        return player
    }
    return (session, history, container, loaded)
}

func summary(_ id: String) throws -> SceneSummary {
    try #require(try SceneCatalog(folder: scenesFolder).scene(id))
}

/// Ends the open Scene's timer now, as when its time has run out.
func endTimer(of player: ScenePlayer) async {
    let now = await player.renderer.time
    await player.setTimer(SleepTimer(minutes: 1, start: now - 60))
}

extension SystemNowPlaying {
    @Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
    func aSleepSceneStartedAgainAfterItsTimerEndedGetsANewTimerAndANewHistorySession() async throws {
        let (session, history, container, loaded) = silentSession()
        let rain = try summary("rain")
        await session.start(rain, purpose: .sleep)
        let model = try #require(session.model)
        let player = try #require(loaded.players.last)
        #expect(model.snapshot.timerMinutesLeft != nil)

        await endTimer(of: player)
        #expect(try await waitUntil { !model.playing && model.snapshot.timerMinutesLeft == nil })
        await session.start(rain, purpose: nil)

        #expect(session.model === model)
        #expect(model.playing)
        #expect(model.snapshot.timerMinutesLeft != nil)
        #expect(try await waitUntil { history.entries.count == 2 })
        let timer = await player.timer

        // A tap on the Scene that plays keeps its timer and its session.
        await session.start(rain, purpose: .sleep)
        #expect(await player.timer == timer)
        #expect(history.entries.count == 2)
        NowPlaying.shared.release(model)
        await model.stop()
        withExtendedLifetime(container) {}
    }

    @Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
    func aPauseEndsTheAudioSessionOnceNoSceneFades() async throws {
        var ended = 0
        let (session, _, container, loaded) = silentSession { ended += 1 }
        await session.start(try summary("forest"), purpose: .relax)
        let forest = try #require(session.model)
        forest.pause()
        try await Task.sleep(for: .milliseconds(500))
        // The fade-out still plays.
        #expect(ended == 0)
        #expect(try await waitUntil { ended == 1 })

        // While the Forest fades out after a switch, a paused Night keeps the session.
        forest.play()
        #expect(try await waitUntil { session.isPlaying })
        let pick = Task { await session.start(try summary("night"), purpose: .relax) }
        #expect(try await waitUntil { loaded.players.count == 2 })
        let nightPlayer = loaded.players[1]
        for _ in 0..<100 where await !nightPlayer.renderer.playing {
            try await Task.sleep(for: .milliseconds(50))
        }
        let night = try #require(session.model)
        night.pause()
        try await Task.sleep(for: .milliseconds(1500))
        #expect(ended == 1)
        try await pick.value
        #expect(try await waitUntil { ended == 2 })

        // The system's pause, as for a call, leaves the session to the system.
        night.play()
        #expect(try await waitUntil { session.isPlaying })
        night.apply(.paused)
        try await Task.sleep(for: .milliseconds(1500))
        #expect(ended == 2)
        NowPlaying.shared.release(night)
        await night.stop()
        withExtendedLifetime(container) {}
    }

    @Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
    func duringASwitchTheLockScreenControlsTheNewScene() async throws {
        let (session, _, container, _) = silentSession()
        await session.start(try summary("forest"), purpose: .relax)
        let pick = Task { await session.start(try summary("night"), purpose: .relax) }
        #expect(try await waitUntil { session.sceneID == "night" })

        #expect(NowPlaying.shared.target === session.model)
        try await pick.value
        let night = try #require(session.model)
        NowPlaying.shared.release(night)
        await night.stop()
        withExtendedLifetime(container) {}
    }

    @Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
    func withNoPurposeASceneStartsInItsSavedPurposeOrInTheFirstPurposeItFits() async throws {
        let train = try summary("train")
        let (fresh, _, freshContainer, _) = silentSession()
        await fresh.start(train, purpose: nil)
        let unsaved = try #require(fresh.model)
        // Train ride does not fit Relax.
        #expect(unsaved.purpose == .focus)
        NowPlaying.shared.release(unsaved)
        await unsaved.stop()

        let (saved, _, savedContainer, _) = silentSession()
        try SceneStore(context: savedContainer.mainContext).save(SceneChanges(purpose: .sleep), of: "train")
        await saved.start(train, purpose: nil)
        let restored = try #require(saved.model)
        #expect(restored.purpose == .sleep)
        NowPlaying.shared.release(restored)
        await restored.stop()
        withExtendedLifetime((freshContainer, savedContainer)) {}
    }

    @Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
    func whenTheTimerPausesTheSceneItsPlayingTimeIsSaved() async throws {
        let (session, _, container, loaded) = silentSession()
        await session.start(try summary("rain"), purpose: .sleep)
        let model = try #require(session.model)
        let player = try #require(loaded.players.last)
        try await Task.sleep(for: .milliseconds(500))

        await endTimer(of: player)
        #expect(try await waitUntil { !model.playing })

        // A fresh context reads only what the History saved.
        let stored = { try ModelContext(container).fetch(FetchDescriptor<PlayRecord>()).first?.seconds ?? 0 }
        #expect(try await waitUntil { (try? stored()) ?? 0 > 0 })
        NowPlaying.shared.release(model)
        await model.stop()
    }
}
