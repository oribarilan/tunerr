import Conductor
import Observation
import Renderer
import SwiftData
import SwiftUI
import os

/// The Purpose, for the apps, which import only Common.
public typealias Purpose = Conductor.Purpose

/// The one playing Scene of an app that has no page to hold it, such as the Mac menu. It outlives any view. Starting a
/// Scene fades the old one out first, and the lock screen and play/pause key follow the open Scene. Each Scene's tuning
/// is saved as it changes, and the last Scene and Purpose are kept for the next launch.
@MainActor @Observable
public final class ScenePlayback {
    private static let log = Logger(subsystem: "app.tunerr", category: "App")

    /// The open Scene's id and title. Nil when none is open.
    public private(set) var sceneID: String?
    public private(set) var title: String?
    public var isPlaying: Bool { model?.playing ?? false }
    /// The open Scene's Purpose. With no Scene, the Purpose the next Scene starts in.
    public var purpose: Purpose { model?.purpose ?? chosenPurpose }

    /// The open Scene's model, for the Common views that show it.
    private(set) var model: PlayerModel?
    private var chosenPurpose = Purpose.relax
    /// A newer `start` or `stop` makes an older `start` that is still loading give up.
    @ObservationIgnored private var generation = 0

    @ObservationIgnored private let load: @Sendable (String) async throws -> ScenePlayer
    @ObservationIgnored private let store: SceneStore?
    @ObservationIgnored private let defaults: UserDefaults?
    @ObservationIgnored private var saver: SceneSaver?
    @ObservationIgnored private var saveWatch: Task<Void, Never>?

    static let lastSceneKey = "lastScene"
    static let lastPurposeKey = "lastPurpose"

    /// Saves to the app's store and its user defaults.
    public convenience init() {
        self.init(context: Storage.container.mainContext, defaults: .standard) { try await ScenePlayer.load(scene: $0) }
    }

    /// `load` loads a Scene's player by id. With no `context` nothing is saved per Scene; with no `defaults` the last
    /// Scene and Purpose are not kept.
    init(
        context: ModelContext? = nil, defaults: UserDefaults? = nil,
        load: @escaping @Sendable (String) async throws -> ScenePlayer
    ) {
        self.load = load
        store = context.map(SceneStore.init)
        self.defaults = defaults
        chosenPurpose = defaults?.string(forKey: Self.lastPurposeKey).flatMap(Purpose.init(storedName:)) ?? .relax
    }

    /// Opens the Scene in the current Purpose and plays it. While another Scene plays, the new one fades in as the old
    /// one fades out. The open Scene resumes if it is paused. For a first Scene it returns as soon as the Scene is open
    /// and plays, with no wait after `open`: the Mac menu folds its list in that same update.
    public func start(_ id: String) async {
        if id == sceneID, let model {
            model.play()
            return
        }
        generation += 1
        let mine = generation
        do {
            let next = try await prepare(id)
            guard mine == generation else {
                await next.stop()
                return
            }
            let previous = model
            open(next)
            // The play/pause key moves to the new Scene before the crossfade, so it never reaches the fading one.
            if let previous {
                NowPlaying.shared.release(previous)
                attachNowPlaying()
                await previous.crossfade(to: next)
            } else {
                attachNowPlaying()
                next.play()
            }
        } catch {
            Self.log.error("Could not load the scene \(id, privacy: .public): \(error, privacy: .public)")
        }
    }

    /// Opens the last Scene of the last launch, paused, with its saved tuning and the last Purpose. A Scene that is not
    /// in `catalog`, such as a recorded scene in a build without the recordings, opens nothing, as on a first launch.
    public func restoreLast(in catalog: SceneCatalog) async {
        guard model == nil, let id = defaults?.string(forKey: Self.lastSceneKey), catalog.scene(id) != nil else {
            return
        }
        generation += 1
        let mine = generation
        do {
            let next = try await prepare(id)
            guard mine == generation, model == nil else {
                await next.stop()
                return
            }
            open(next)
            attachNowPlaying()
        } catch {
            Self.log.error("Could not restore the scene \(id, privacy: .public): \(error, privacy: .public)")
        }
    }

    /// Loads the Scene with its saved tuning, in the current Purpose. A Sleep that comes back with the saved tuning
    /// starts its timer as picking Sleep does.
    private func prepare(_ id: String) async throws -> PlayerModel {
        let model = PlayerModel(player: try await load(id))
        if let saved = store?.changes(of: id) { await model.restore(saved) }
        if model.purpose != chosenPurpose { model.setPurpose(chosenPurpose) }
        model.startSleepTimer()
        return model
    }

    private func open(_ model: PlayerModel) {
        closeSaver()
        self.model = model
        sceneID = model.scene.id
        title = model.scene.title
        defaults?.set(model.scene.id, forKey: Self.lastSceneKey)
        CardArtCache.prepare(scene: model.scene.id, purpose: model.purpose)
        guard let store else { return }
        let saver = SceneSaver(scene: model.scene.id, store: store, saved: model.changes)
        self.saver = saver
        saveWatch = Task {
            for await changes in Observations({ model.changes }) {
                saver.schedule(changes)
            }
        }
    }

    /// Saves the open Scene's changes now, as before the app quits, without waiting for the quiet time.
    public func saveNow() {
        guard let model, let saver else { return }
        saver.schedule(model.changes)
        saver.flush()
    }

    private func closeSaver() {
        saveNow()
        saver = nil
        saveWatch?.cancel()
        saveWatch = nil
    }

    private func attachNowPlaying() {
        guard let model else { return }
        NowPlaying.shared.attach(model, look: PlayerLook(sleep: false, scheme: .light))
    }

    public func togglePlay() {
        model?.togglePlay()
    }

    /// Pauses the Scene with a fade, unless it is paused already. The sleep timer stands still while it is paused.
    public func pause() {
        model?.pause()
    }

    /// Pauses with the fade, waits until it ends and saves the tuning, as before a relaunch for an update. The Scene
    /// stays open, so it can play on if the relaunch does not come.
    public func fadeOutForRelaunch() async {
        pause()
        try? await Task.sleep(for: .seconds(SceneRenderer.playFadeSeconds))
        saveNow()
    }

    /// Changes the Purpose of the open Scene and of the Scenes started after it. Picking Sleep starts the timer.
    public func setPurpose(_ purpose: Purpose) {
        chosenPurpose = purpose
        defaults?.set(purpose.storedName, forKey: Self.lastPurposeKey)
        guard let model else { return }
        model.setPurpose(purpose)
        CardArtCache.prepare(scene: model.scene.id, purpose: purpose)
    }

    /// The open Scene's overall volume, from 0 to 1. With no Scene, 1.
    public var overallVolume: Double { model?.overallVolume ?? 1 }

    /// Sets the open Scene's overall volume, which every Element follows. It is saved with the Scene's tuning.
    public func setOverallVolume(_ volume: Double) {
        model?.setOverallVolume(volume)
    }

    // MARK: Timer, Remix and Undo

    /// The whole minutes left on the sleep timer. Nil while no timer runs.
    public var timerMinutesLeft: Int? { model?.snapshot.timerMinutesLeft }

    /// The timer lengths that the Timer button offers, in minutes.
    public static let timerPresets = SleepTimer.presets
    /// The lengths a custom timer can have, in minutes.
    public static let customTimerMinutes = SleepTimer.customMinutes

    /// Starts a timer of `minutes` in place of any timer that runs, or turns the timer off with nil.
    public func setTimer(minutes: Int?) {
        model?.setTimer(minutes: minutes)
    }

    /// New Volumes, and new Amounts for composed Elements, inside the Purpose's limits and a new Section, with Undo for
    /// 5 s. A music Scene's beds keep their Volumes.
    public func remix() {
        model?.remix()
    }

    /// The toast's message while Remix or Reset offers Undo, else nil.
    public var undoMessage: String? { model?.undoOffer?.message }

    /// The Undo button's VoiceOver label.
    public var undoLabel: String { model?.undoOffer?.actionLabel ?? "Undo" }

    /// Takes back the last Remix or Reset: the Volumes and the Section from before a Remix, or the tuning from before a
    /// Reset.
    public func undo() {
        model?.undo()
    }

    /// Fades the Scene out over about a second and closes it. The next launch opens it again.
    public func stop() async {
        generation += 1
        await release()
    }

    private func release() async {
        guard let model else { return }
        closeSaver()
        self.model = nil
        sceneID = nil
        title = nil
        NowPlaying.shared.release(model)
        await model.stop()
    }
}
