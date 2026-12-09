import PlayerLayout
import Renderer
import SwiftData
import SwiftUI
import os

/// The Scene that plays on the iPhone, with its player. It outlives Home's views, so closing the player keeps the
/// Scene playing. Starting another Scene crossfades from the one that plays. Each change is saved for the Scene, and
/// the saved changes come back when the Scene starts again.
@MainActor @Observable
public final class ListenSession {
    private static let log = Logger(subsystem: "app.tunerr", category: "App")
    static let couldNotLoad = "The scene could not load."

    /// The open Scene's id. Nil until a Scene starts.
    public private(set) var sceneID: String?
    /// The id of the named Mix that the open Scene started from. Nil for the Scene's own saved changes.
    public private(set) var mixID: UUID?
    /// A short message when the last start could not load its Scene.
    public private(set) var failure: String?
    private(set) var model: PlayerModel?

    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let load: @Sendable (String) async throws -> ScenePlayer
    @ObservationIgnored private let deactivate: @MainActor () -> Void
    @ObservationIgnored private let history: PlayHistory?
    @ObservationIgnored private let library: MixLibrary?
    @ObservationIgnored private var saver: SceneSaver?
    @ObservationIgnored private var saving: Task<Void, Never>?
    /// A newer start makes an older one that is still loading give up.
    @ObservationIgnored private var generation = 0
    /// The open Scene's session in History, and since when it plays. Nil since while it is paused.
    @ObservationIgnored private var record: PlayRecord?
    @ObservationIgnored private var playingSince: Date?
    @ObservationIgnored private var timing: Task<Void, Never>?
    /// The Scenes that still fade out after a switch.
    @ObservationIgnored private var fadingOut = 0
    @ObservationIgnored private var ending: Task<Void, Never>?

    /// Each start writes a session to `history`. With a `library`, the player's Save button saves named Mixes to it.
    public convenience init(
        context: ModelContext = Storage.container.mainContext, history: PlayHistory? = nil, library: MixLibrary? = nil
    ) {
        self.init(context: context, history: history, library: library) { try await ScenePlayer.load(scene: $0) }
    }

    /// `load` loads a Scene's player by id. `deactivate` ends the audio session once no Scene plays.
    init(
        context: ModelContext, history: PlayHistory?, library: MixLibrary?,
        deactivate: @escaping @MainActor () -> Void = AudioSession.deactivate,
        load: @escaping @Sendable (String) async throws -> ScenePlayer
    ) {
        self.context = context
        self.history = history
        self.library = library
        self.deactivate = deactivate
        self.load = load
    }

    /// The open Scene's player screen.
    public var screen: PlayerScreen? { model.map { PlayerScreen(model: $0) } }
    public var isPlaying: Bool { model?.playing ?? false }
    /// The open Scene's Purpose. Nil until a Scene starts.
    public var purpose: Purpose? { model?.purpose }
    /// The open Scene's name on Home: the name of the Mix it started from, or the Scene's title after the Mix was
    /// deleted or with no Mix. Nil until a Scene starts.
    public var name: String? {
        guard let model else { return nil }
        return library?.mix(mixID)?.name ?? model.scene.title
    }

    /// Plays or pauses the open Scene, as the player's play button does.
    public func togglePlay() {
        model?.togglePlay()
    }

    /// The colour of the text on the open player's sky, for the buttons that Home puts over the player.
    public func skyInk(dark: Bool) -> Color {
        guard let model else { return .white }
        return SceneArt.of(
            model.scene.id, purpose: model.purpose, look: PlayerLook(sleep: false, scheme: dark ? .dark : .light)
        )
        .skyInk
    }

    /// The bottom of the sky above the open player's panel, from the top of a screen `height` tall: a drag that starts
    /// above it closes the player rather than moving the panel.
    public func skyBottom(screenHeight height: Double) -> Double {
        guard let model else { return height }
        let crest = PanelLayout.crestY(
            screenHeight: height, lift: PanelLayout.lift(model.panel.height, screenHeight: height))
        return crest - PanelLayout.playAboveCrest - PanelLayout.playDiameter / 2 - 6
    }

    /// Counts a touch on the player, so that its resting controls come back.
    public func wake() {
        model?.touch()
    }

    /// Starts `scene` on its saved changes, or on the changes of `mix`, with `purpose`, and plays it. With no `purpose`
    /// it starts with the saved Purpose, or with no saved changes in the first Purpose it fits. When the Scene is open
    /// already from the same Mix or none, it plays on, with `purpose` if one is given. A paused or stopped open Scene
    /// starts again as a new session, with its Sleep timer. Changes made while a Mix plays are saved as the Scene's
    /// own; the Mix keeps its values.
    public func start(_ scene: SceneSummary, purpose: Purpose?, mix: MixLibrary.Mix? = nil) async {
        if scene.id == sceneID, mix?.id == mixID, let model {
            if model.playing {
                if let purpose, model.purpose != purpose { model.begin(with: purpose) }
            } else {
                model.begin(with: purpose ?? model.purpose)
                record = history?.record(scene: scene.id, purpose: model.purpose, kind: scene.kind, mix: mixID)
            }
            model.play()
            return
        }
        generation += 1
        let mine = generation
        failure = nil
        let store = SceneStore(context: context)
        do {
            let player = try await load(scene.id)
            let next = PlayerModel(player: player)
            next.fit = scene.fit
            next.mixes = library
            let saved = mix?.changes ?? store.changes(of: scene.id)
            if let saved { await next.restore(saved) }
            guard mine == generation else {
                await next.stop()
                return
            }
            let firstFit = saved == nil ? ListenStream.purposes.first { scene.fit[$0] == .fits } : nil
            next.begin(with: purpose ?? firstFit ?? next.purpose)
            await open(next, scene: scene, mix: mix?.id, saved: saved ?? SceneChanges(), store: store)
        } catch {
            Self.log.error("Could not load the scene \(scene.id, privacy: .public): \(error, privacy: .public)")
            if mine == generation { failure = Self.couldNotLoad }
        }
    }

    /// The listener has seen the failure message.
    public func dismissFailure() {
        failure = nil
    }

    /// Saves the pending changes and the session's playing time now, as when the app leaves the foreground.
    public func flush() {
        saver?.flush()
        countPlayingTime()
        history?.save()
    }

    /// The app came back to the foreground: the engine starts again if it stopped.
    public func resume() {
        model?.resume()
    }

    /// Shows `next` on the player and the lock screen and plays it. A Scene that plays fades out as `next` fades in.
    private func open(
        _ next: PlayerModel, scene: SceneSummary, mix: UUID?, saved: SceneChanges, store: SceneStore
    ) async {
        let id = scene.id
        saver?.flush()
        saving?.cancel()
        timing?.cancel()
        countPlayingTime()
        playingSince = nil
        record = history?.record(scene: id, purpose: next.purpose, kind: scene.kind, mix: mix)
        let previous = model
        model = next
        sceneID = id
        mixID = mix
        let saver = SceneSaver(scene: id, store: store, saved: saved)
        self.saver = saver
        saving = Task {
            for await changes in Observations({ next.changes }) {
                saver.schedule(changes)
            }
        }
        timing = Task { [weak self] in
            for await playing in Observations({ next.playing }) {
                self?.notePlaying(playing)
            }
        }
        // The lock screen moves to `next` before the crossfade, so it never controls the Scene that fades out.
        if let previous { NowPlaying.shared.release(previous) }
        NowPlaying.shared.attach(next, look: .light)
        guard let previous else {
            next.play()
            return
        }
        fadingOut += 1
        await previous.crossfade(to: next)
        fadingOut -= 1
        if !isPlaying { endSessionAfterFade() }
    }

    private func notePlaying(_ playing: Bool) {
        if playing {
            ending?.cancel()
            if playingSince == nil { playingSince = .now }
        } else {
            // A pause or stop, also by the timer in the background, saves the session's playing time.
            countPlayingTime()
            playingSince = nil
            history?.save()
            endSessionAfterFade()
        }
    }

    /// Ends the audio session once the paused Scene has faded out, so that audio which it paused in another app can
    /// resume. The session stays while a Scene plays or fades out after a switch, and after the system paused the
    /// Scene, as for a call.
    private func endSessionAfterFade() {
        ending?.cancel()
        ending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(SceneRenderer.playFadeSeconds + 0.25))
            guard !Task.isCancelled, let self, let model, !model.playing, !model.pausedBySystem, fadingOut == 0
            else { return }
            deactivate()
        }
    }

    /// Adds the time since the Scene started playing to its session. A Scene that plays on counts from now.
    private func countPlayingTime() {
        guard let since = playingSince, let record else { return }
        record.seconds += Date.now.timeIntervalSince(since)
        playingSince = .now
    }
}
