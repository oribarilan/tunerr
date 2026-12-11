import Conductor
import Foundation
import Observation
import PlayerLayout
import Renderer
import os

/// The state of the player screen. It sends each change to the `ScenePlayer` and shows its snapshots.
@MainActor @Observable
final class PlayerModel {
    /// How long Remix and Reset offer Undo.
    static let undoSeconds = 5.0
    private static let restCheck = Duration.milliseconds(250)
    private static let log = Logger(subsystem: "app.tunerr", category: "Player")

    let scene: Scene
    private(set) var playing = false
    private(set) var purpose = Purpose.relax
    private(set) var snapshot: PlayerSnapshot
    /// Each Element's Controls, by Element id.
    private(set) var controls: [String: ControlState]
    /// The value of each Dial the user sets, by Dial id.
    private(set) var userDials: [String: Double]
    private(set) var overallVolume = 1.0
    private(set) var fastForward = false
    private(set) var panel = Panel(at: PlayerModel.now)
    /// Set while Remix or Reset offers Undo.
    private(set) var undoOffer: UndoOffer?
    /// True when the system paused the Scene, as for a call, until it plays again.
    private(set) var pausedBySystem = false
    /// A short message when the sound could not start or stopped on its own. The screen shows it with a way to retry.
    private(set) var failure: String?
    /// The id of the Element row that shows its other Controls.
    var expanded: String?
    /// Whether the Scene fits each Purpose. The Purpose control disables the ones it does not fit. Empty: all fit.
    var fit: [Purpose: Fit] = [:]
    /// Where Save keeps named Mixes. Without it the control bar shows no Save button.
    @ObservationIgnored var mixes: MixLibrary?
    /// While the listener names a new Mix.
    var saveOpen = false
    var purposeMenuOpen = false
    var timerMenuOpen = false
    var testPanelOpen = false
    /// VoiceOver needs the controls in place, so they do not rest while it runs.
    var voiceOverRunning = false

    @ObservationIgnored private let player: ScenePlayer
    @ObservationIgnored private let settings: PlaybackSettings
    @ObservationIgnored private var undoTask: Task<Void, Never>?
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []

    /// The Scene follows `settings` from the start and on each change.
    init(player: ScenePlayer, settings: PlaybackSettings = .shared) {
        self.player = player
        self.settings = settings
        scene = player.scene
        controls = player.initialControls
        userDials = Dictionary(
            uniqueKeysWithValues: player.scene.dials.compactMap { dial in dial.user.map { (dial.id, $0.initial) } })
        snapshot = PlayerSnapshot(section: player.startSection, sectionID: player.scene.start)
        tasks.append(
            Task { [weak self] in
                for await snapshot in player.snapshots {
                    self?.receive(snapshot)
                }
            })
        tasks.append(
            Task { [weak self] in
                for await change in player.playbackChanges {
                    self?.apply(change)
                }
            })
        tasks.append(
            Task {
                for await mode in Observations({ settings.otherAudio }) {
                    await player.setOtherAudioMode(mode)
                }
            })
        tasks.append(
            Task { [weak self] in
                while !Task.isCancelled {
                    self?.updateRest()
                    try? await Task.sleep(for: Self.restCheck)
                }
            })
    }

    isolated deinit {
        for task in tasks { task.cancel() }
    }

    private static var now: Double { ProcessInfo.processInfo.systemUptime }

    // MARK: Panel

    /// Counts a touch anywhere on the screen. Returns true when the touch only woke the resting controls.
    @discardableResult
    func touch() -> Bool {
        panel.touch(at: Self.now)
    }

    func setTuning(_ on: Bool) {
        panel.setTuning(on, at: Self.now)
    }

    func endDrag(distance: Double, velocity: Double) {
        panel.endDrag(distance: distance, velocity: velocity, at: Self.now)
    }

    private func updateRest() {
        let held =
            purposeMenuOpen || timerMenuOpen || testPanelOpen || undoOffer != nil || failure != nil
            || voiceOverRunning || saveOpen
        panel.update(at: Self.now, playing: playing, held: held)
    }

    // MARK: Playback

    func togglePlay() {
        playing.toggle()
        pausedBySystem = false
        failure = nil
        if playing {
            Task.immediate {
                do {
                    try await player.play()
                } catch {
                    Self.log.error("Could not play the Scene: \(error, privacy: .public)")
                    failure = Self.couldNotStart
                    playing = false
                }
            }
        } else {
            Task.immediate { await player.pause() }
        }
    }

    /// Plays unless the Scene plays already, as the play button does.
    func play() {
        if !playing { togglePlay() }
    }

    /// Pauses unless the Scene is paused already, as the pause button does.
    func pause() {
        if playing { togglePlay() }
    }

    /// The listener left the player: the Scene fades out and stops for good. Returns after the fade-out.
    func stop() async {
        playing = false
        await player.stop()
    }

    /// The listener started `next` from Home or the Mac menu. While this Scene plays, `next` fades in over 4 s as this
    /// one fades out and stops; otherwise this one stops and `next` plays with its usual fade-in. Returns when this
    /// Scene has stopped, so that the caller can let this model go. If `next` cannot start, both are silent and `next`
    /// shows the failure with its retry.
    func crossfade(to next: PlayerModel) async {
        guard playing else {
            await stop()
            next.play()
            return
        }
        playing = false
        next.playing = true
        next.failure = nil
        do {
            try await next.player.takeOver(from: player)
        } catch {
            Self.log.error("Could not start the next Scene: \(error, privacy: .public)")
            next.playing = false
            next.failure = Self.couldNotStart
            await stop()
        }
    }

    static let couldNotStart = "The sound could not start."
    static let stopped = "The sound stopped."

    /// The play button follows the renderer when the system pauses or resumes the Scene, so it never shows Pause
    /// over silence.
    func apply(_ change: PlaybackChange) {
        switch change {
        case .paused:
            playing = false
            pausedBySystem = true
        case .resumed:
            playing = true
            pausedBySystem = false
            failure = nil
        case .restartFailed:
            playing = false
            failure = Self.stopped
        }
    }

    /// Plays again after the sound could not start or stopped.
    func retry() {
        failure = nil
        if !playing { togglePlay() }
    }

    /// The app came back to the foreground: the engine starts again if it stopped.
    func resume() {
        Task.immediate { await player.restartIfStopped() }
    }

    /// Picking Sleep starts the listener's Sleep timer choice, or 45 minutes before the first choice, unless a timer
    /// runs already.
    func setPurpose(_ purpose: Purpose) {
        let startsSleep = purpose == .sleep && self.purpose != .sleep
        self.purpose = purpose
        purposeMenuOpen = false
        Task.immediate { await player.setPurpose(purpose) }
        if startsSleep { startSleepTimer() }
    }

    /// With Sleep and no timer running, starts the listener's Sleep timer choice, or 45 minutes before the first
    /// choice. A restore that sets Sleep calls it, since it does not go through `setPurpose`.
    func startSleepTimer() {
        guard purpose == .sleep, snapshot.timerMinutesLeft == nil,
            let minutes = SleepTimer.sleepStart(savedChoice: settings.sleepTimerMinutes)
        else { return }
        startTimer(minutes: minutes)
    }

    /// Home starts the Scene with `purpose`. With Sleep the Sleep timer starts as when the listener picks Sleep, also
    /// when the restored Purpose was Sleep already.
    func begin(with purpose: Purpose) {
        let wasSleep = self.purpose == .sleep
        setPurpose(purpose)
        if wasSleep, purpose == .sleep, snapshot.timerMinutesLeft == nil,
            let minutes = SleepTimer.sleepStart(savedChoice: settings.sleepTimerMinutes)
        {
            startTimer(minutes: minutes)
        }
    }

    // MARK: Timer

    /// Starts a timer of `minutes`, or turns the timer off with nil. With Sleep the choice is saved for the next
    /// Sleep session.
    func setTimer(minutes: Int?) {
        timerMenuOpen = false
        if purpose == .sleep { settings.sleepTimerMinutes = minutes ?? 0 }
        startTimer(minutes: minutes)
    }

    /// The button shows the new timer at once; the player's snapshots count it down.
    private func startTimer(minutes: Int?) {
        snapshot.timerMinutesLeft = minutes
        Task.immediate { await player.setTimer(minutes: minutes) }
    }

    /// What the Scene's scrolling land follows: the playing Section's own speed, the user's Speed dial and Sleep.
    var landPace: LandPace {
        LandPace(scene: scene, section: snapshot.sectionID, userDials: userDials, sleep: purpose == .sleep)
    }

    /// When the timer ends the player pauses the Scene, and the play button follows.
    func receive(_ snapshot: PlayerSnapshot) {
        if snapshot.timerEnded, !self.snapshot.timerEnded { playing = false }
        self.snapshot = snapshot
    }

    func setControl(_ slot: ControlSlot, of element: String, to value: Double) {
        guard var state = controls[element] else { return }
        state.set(slot, to: value)
        send(state, of: element)
    }

    func setVariant(_ variant: Int, of element: String, on: Bool) {
        guard var state = controls[element] else { return }
        state.setVariant(variant, on: on)
        send(state, of: element)
    }

    private func send(_ state: ControlState, of element: String) {
        controls[element] = state
        Task.immediate { await player.setControls(state, of: element) }
    }

    func setUserDial(_ dial: String, to value: Double) {
        userDials[dial] = value
        Task.immediate { await player.setUserDial(dial, to: value) }
    }

    func setOverallVolume(_ volume: Double) {
        overallVolume = volume
        Task.immediate { await player.setOverallVolume(volume) }
    }

    func setFastForward(_ on: Bool) {
        fastForward = on
        Task.immediate { await player.setFastForward(on) }
    }

    // MARK: Saving

    /// What differs from the Scene's defaults, plus the Purpose: what the app saves for the Scene.
    var changes: SceneChanges {
        SceneChanges(
            SceneTuning(controls: controls, userDials: userDials), purpose: purpose, defaults: player.defaultTuning)
    }

    /// Puts saved changes on top of the Scene's defaults.
    func restore(_ changes: SceneChanges) async {
        let tuning = changes.applied(to: player.defaultTuning)
        controls = tuning.controls
        userDials = tuning.userDials
        purpose = changes.purpose
        await player.restore(tuning, purpose: purpose)
    }

    // MARK: Remix

    /// New Volumes, and new Amounts for composed Elements, inside the Purpose's limits and a new allowed Section, with
    /// Undo for `undoSeconds`. A music Scene's beds keep their Volumes.
    func remix() {
        Task.immediate {
            let result = await player.remix()
            controls = result.controls
            offerUndo(.remix(result.undo))
        }
    }

    // MARK: Reset

    /// True when every Control and user Dial has the Scene's default value.
    var atDefaults: Bool { changes.values.isEmpty }

    /// Brings back the Scene's default Controls and user Dials, with Undo for `undoSeconds`. The Purpose, the overall
    /// volume and the Section stay as they are.
    func resetToDefaults() {
        let before = changes
        guard !before.values.isEmpty else { return }
        setTuning(player.defaultTuning)
        offerUndo(.reset(before))
    }

    // MARK: Undo

    /// Takes back the last Remix or Reset while it offers Undo.
    func undo() {
        guard let offer = undoOffer else { return }
        offerUndo(nil)
        switch offer {
        case .remix(let undo):
            Task.immediate { controls = await player.undo(undo) }
        case .reset(let before):
            setTuning(before.applied(to: player.defaultTuning))
        }
    }

    private func setTuning(_ tuning: SceneTuning) {
        controls = tuning.controls
        userDials = tuning.userDials
        Task.immediate { await player.setTuning(tuning) }
    }

    private func offerUndo(_ offer: UndoOffer?) {
        undoOffer = offer
        undoTask?.cancel()
        guard offer != nil else { return }
        undoTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.undoSeconds))
            guard !Task.isCancelled else { return }
            self?.undoOffer = nil
        }
    }
}

/// What Undo takes back: a Remix, or a Reset with the changes from before it.
enum UndoOffer {
    case remix(RemixUndo)
    case reset(SceneChanges)

    /// The toast's message.
    var message: String {
        switch self {
        case .remix: "Remixed"
        case .reset: "Back to defaults"
        }
    }

    /// The Undo button's VoiceOver label.
    var actionLabel: String {
        switch self {
        case .remix: "Undo remix"
        case .reset: "Undo reset"
        }
    }
}

extension PlayerModel: RemoteControlTarget {}
