import Conductor
import Dispatch
import Renderer

/// What the screen shows of the running Scene.
struct PlayerSnapshot: Equatable, Sendable {
    /// The label of the Section that plays.
    var section: String
    /// The id of the Section that plays.
    var sectionID: String
    /// The latest Section change or Reaction, in plain words.
    var latestLine: String?
    /// The ids of the Elements that play an event or a gust now.
    var active: Set<String> = []
    /// How many events each Element has started, by Element id. A new count starts the Element's detail animation.
    var events: [String: Int] = [:]
    /// From 0 to 1: how far the Scene has settled with Sleep.
    var settle = 0.0
    /// The whole minutes left on the timer. Nil while no timer runs.
    var timerMinutesLeft: Int?
    /// True when the timer ended and paused the Scene, until the Scene plays again or gets a new timer.
    var timerEnded = false
}

/// Runs the conductor on its own serial queue. Every tick it advances the conductor on the renderer's clock, hands
/// the Commands to the renderer and publishes a snapshot for the screen, about 10 times a second.
actor ScenePlayer {
    private static let tick = Duration.milliseconds(100)
    /// When one Scene takes over from another, the old one fades out while the new one fades in over this time.
    static let crossfadeSeconds = 4.0
    /// An activity dot stays lit at least this long after an event starts.
    private static let shortestLight = 0.3

    nonisolated let scene: Scene
    /// The Element Controls the Scene starts with, by Element id.
    nonisolated let initialControls: [String: ControlState]
    nonisolated let snapshots: AsyncStream<PlayerSnapshot>
    private let continuation: AsyncStream<PlayerSnapshot>.Continuation
    private let queue = DispatchSerialQueue(label: "app.tunerr.conductor")
    let renderer: SceneRenderer
    private var conductor: SceneConductor<SystemRandomNumberGenerator>
    private(set) var loop: Task<Void, Never>?
    /// Set by `stop()`. A stopped player does not play again.
    private var stopped = false
    /// Report lines and event lights that wait for their time.
    private var lines: [(line: String, time: Double)] = []
    private var lights: [(element: String, start: Double, end: Double)] = []
    private var events: [String: Int] = [:]
    private var latestLine: String?
    private var lastSnapshot: PlayerSnapshot?
    private(set) var timer: SleepTimer?
    /// Holds the fade at its end while the Scene pauses, until it plays again or gets a new timer.
    private var timerEnded = false
    /// The renderer's time at the last tick, so that each event is counted once.
    private var lastTime = -Double.infinity

    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    init(scene: Scene, renderer: SceneRenderer) {
        let conductor = SceneConductor(scene: scene, startTime: 0, generator: SystemRandomNumberGenerator())
        self.scene = scene
        self.renderer = renderer
        self.conductor = conductor
        initialControls = conductor.controls
        (snapshots, continuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
    }

    /// How the playback changed without the listener asking, such as an interruption.
    nonisolated var playbackChanges: AsyncStream<PlaybackChange> { renderer.changes }

    /// The label of the Section the Scene starts in.
    nonisolated var startSection: String {
        scene.sections.first { $0.id == scene.start }?.label ?? ""
    }

    /// Starts or resumes the Scene with a fade-in. The first call starts the tick loop. While the Scene is paused the
    /// renderer's clock stands still, so the loop runs no ticks.
    func play(fadeSeconds: Double = SceneRenderer.playFadeSeconds) async throws {
        timerEnded = false
        try await renderer.play(fadeSeconds: fadeSeconds)
        // `stop()` can run while this waits for the renderer. Then the renderer may have started again after it
        // stopped, so it stops once more and no tick loop starts.
        guard !stopped else {
            await renderer.stop()
            return
        }
        guard loop == nil else { return }
        loop = Task {
            while !Task.isCancelled {
                await step()
                try? await Task.sleep(for: Self.tick)
            }
        }
    }

    /// Fades the Scene out and then stops all audio.
    func pause() async {
        await renderer.pause()
    }

    /// Ends the tick loop and stops the renderer after a fade-out, so that the player and its renderer can go.
    func stop(fadeSeconds: Double = SceneRenderer.playFadeSeconds) async {
        stopped = true
        loop?.cancel()
        loop = nil
        await renderer.stop(fadeSeconds: fadeSeconds)
    }

    /// Starts this Scene in place of `previous`, which plays, with no silence between them. This Scene starts silent
    /// and runs its first tick, so its bed loops load before any fade. Then it fades in while `previous` fades out,
    /// both over `crossfadeSeconds`, and `previous` stops. Each Scene has its own engine, so both play during the
    /// crossfade. If this Scene cannot start, it throws and `previous` plays on.
    func takeOver(from previous: ScenePlayer) async throws {
        try await renderer.startSilent()
        // Until the engine renders, the clock can read just under 0, before the conductor's first tick is due.
        while await renderer.time < 0 { try await Task.sleep(for: .milliseconds(5)) }
        await step()
        await renderer.waitForBeds()
        try await play(fadeSeconds: Self.crossfadeSeconds)
        await previous.stop(fadeSeconds: Self.crossfadeSeconds)
    }

    func restartIfStopped() async {
        await renderer.restartIfStopped()
    }

    func setPurpose(_ purpose: Purpose) async {
        conductor.purpose = purpose
        await renderer.setPurpose(purpose)
    }

    /// Starts a timer of `minutes` on the renderer's clock, in place of any timer that runs. Nil turns the timer off.
    func setTimer(minutes: Int?) async {
        let start = await renderer.time
        setTimer(minutes.map { SleepTimer(minutes: $0, start: start) })
    }

    func setTimer(_ timer: SleepTimer?) {
        self.timer = timer
        timerEnded = false
    }

    func setControls(_ controls: ControlState, of element: String) {
        conductor.controls[element] = controls
    }

    func setUserDial(_ dial: String, to value: Double) {
        conductor.userDials[dial] = value
    }

    func setFastForward(_ on: Bool) {
        conductor.fastForward = on
    }

    func setOtherAudioMode(_ mode: OtherAudioMode) async {
        await renderer.setOtherAudioMode(mode)
    }

    func setOverallVolume(_ volume: Double) async {
        await renderer.setOverallVolume(volume)
    }

    /// Returns what Undo needs and the new Controls of every Element.
    func remix() -> (undo: RemixUndo, controls: [String: ControlState]) {
        let undo = conductor.remix()
        return (undo, conductor.controls)
    }

    /// Returns the Controls of every Element after the Undo.
    func undo(_ remix: RemixUndo) -> [String: ControlState] {
        conductor.undo(remix)
        return conductor.controls
    }

    private func step() async {
        let time = await renderer.time
        if let timer, timer.isOver(at: time) {
            self.timer = nil
            timerEnded = true
            await renderer.pause()
        }
        conductor.timerFade = timer?.fade(at: time) ?? (timerEnded ? 1 : 0)
        let commands = conductor.advance(to: time)
        if !commands.isEmpty { await renderer.apply(commands) }
        for command in commands {
            switch command {
            case .play(let event):
                lights.append((event.element, event.time, event.time + max(seconds(of: event), Self.shortestLight)))
            case .report(let line, let at):
                lines.append((line, at))
            default:
                break
            }
        }
        lines.sort { $0.time < $1.time }
        if let shown = lines.lastIndex(where: { $0.time <= time }) {
            latestLine = lines[shown].line
            lines.removeFirst(shown + 1)
        }
        for light in lights where light.start <= time && light.start > lastTime {
            events[light.element, default: 0] += 1
        }
        lastTime = time
        lights.removeAll { $0.end <= time }
        let active = conductor.gustingElements(at: time).union(lights.filter { $0.start <= time }.map(\.element))
        let snapshot = PlayerSnapshot(
            section: conductor.section.label, sectionID: conductor.section.id, latestLine: latestLine, active: active,
            events: events,
            settle: conductor.settle, timerMinutesLeft: timer?.minutesLeft(at: time), timerEnded: timerEnded)
        // While the Scene is paused nothing changes, so nothing goes to the screen.
        guard snapshot != lastSnapshot else { return }
        lastSnapshot = snapshot
        continuation.yield(snapshot)
    }

    /// How long the event's clip plays.
    private func seconds(of event: EventPlay) -> Double {
        guard let element = scene.elements.first(where: { $0.id == event.element }) else { return 0 }
        return element.sound.variants[event.variant].clips[event.clip].duration / event.rate
    }
}
