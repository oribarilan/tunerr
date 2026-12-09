import Conductor
import Foundation
import TestSupport
import Testing

@testable import Common

/// What Home's dock reads from the session: the open Scene's name and Purpose, and its play/pause toggle.
extension SystemNowPlaying {
    @Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
    func theDockNameIsTheMixNameOrTheSceneTitleAndTheToggleKeepsTheScene() async throws {
        let container = Storage.inMemory()
        let library = MixLibrary(context: container.mainContext)
        let session = ListenSession(
            context: container.mainContext, history: nil, library: library, deactivate: {}, load: silentPlayer)
        #expect(session.name == nil)
        #expect(session.purpose == nil)

        let forest = try summary("forest")
        await session.start(forest, purpose: .focus)
        let model = try #require(session.model)
        #expect(session.name == "Forest")
        #expect(session.purpose == .focus)

        session.togglePlay()
        #expect(!session.isPlaying)
        session.togglePlay()
        #expect(session.isPlaying)
        #expect(session.model === model)

        let mix = try #require(library.save(SceneChanges(purpose: .relax), of: "forest", named: "Forest, few birds"))
        await session.start(forest, purpose: nil, mix: mix)
        let mixModel = try #require(session.model)
        #expect(session.name == "Forest, few birds")
        library.rename(mix.id, to: "Quiet forest")
        #expect(session.name == "Quiet forest")
        // A deleted Mix leaves the Scene's own title.
        library.delete(mix.id)
        #expect(session.name == "Forest")

        NowPlaying.shared.release(mixModel)
        await mixModel.stop()
        withExtendedLifetime(container) {}
    }
}
