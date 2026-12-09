import AVFoundation

/// How the playback changed without the listener asking. The player screen shows it, so that it never shows Pause
/// over silence.
public enum PlaybackChange: Equatable, Sendable {
    /// The system paused the Scene: an interruption such as a call began, or the headphones were unplugged.
    case paused
    /// The Scene plays again after an interruption, or after the engine stopped and started again.
    case resumed
    /// The engine stopped and could not start again. The Scene is paused.
    case restartFailed
}

/// A change of the audio session or of the engine.
enum SessionEvent: Equatable, Sendable {
    /// The system deactivated the session, as for a call.
    case interruptionBegan
    /// The system says whether to resume after it deactivated the session.
    case interruptionEnded(shouldResume: Bool)
    /// `oldDeviceUnavailable` is true when the output in use went away, such as unplugged headphones.
    case routeChanged(oldDeviceUnavailable: Bool)
    /// The engine stopped itself because the audio hardware changed.
    case configurationChanged
    /// Another app started (true) or stopped (false) audio, such as a podcast, and secondary audio should go quiet.
    case otherAudioHint(silenceSecondary: Bool)
}

/// The renderer follows the audio session as iOS apps do.
extension SceneRenderer {
    /// An interruption pauses the Scene, and the Scene resumes after it when the system says so. Unplugged
    /// headphones pause the Scene; on a Mac, so does a change of audio hardware that takes away the output in use. The other-audio hint ducks the Scene in Duck mode. After any other change, an engine
    /// that stopped while the Scene plays starts again.
    func handle(_ event: SessionEvent) {
        switch event {
        case .interruptionBegan:
            guard playing else { return }
            stopPlaying()
            interrupted = true
            changeContinuation.yield(.paused)
        case .interruptionEnded(let shouldResume):
            guard interrupted else { return }
            interrupted = false
            if shouldResume { resumePlaying() }
        case .routeChanged(oldDeviceUnavailable: true):
            guard playing else { return }
            stopPlaying()
            changeContinuation.yield(.paused)
        case .configurationChanged:
            #if os(macOS)
                handle(outputChange())
                outputDevice = currentOutputDevice
            #else
                restartIfStopped()
            #endif
        case .routeChanged:
            restartIfStopped()
        case .otherAudioHint(let silenceSecondary):
            otherAudioPlays = silenceSecondary
            updateDuck()
        }
    }

    /// Starts the engine again when it stopped while the Scene plays, as after a change of audio hardware or when
    /// the app comes back to the foreground. The clock goes on from where it was.
    public func restartIfStopped() {
        guard playing, !engine.isRunning else { return }
        resumePlaying()
    }

    /// Resumes the stopped engine and fades the Scene in from silence, so that the restart does not click.
    private func resumePlaying() {
        do {
            silence()
            try resumeEngine()
            playing = true
            pauseTime = nil
            playLevel.move(to: 1, at: time, over: Self.playFadeSeconds)
            readOtherAudioHint()
            changeContinuation.yield(.resumed)
        } catch {
            Self.log.error("Could not restart the audio engine: \(error, privacy: .public)")
            stopPlaying()
            changeContinuation.yield(.restartFailed)
        }
    }

    /// Stops at once: the system has already stopped the output.
    private func stopPlaying() {
        playing = false
        pauseTime = nil
        silence()
        engine.pause()
    }

    /// The master mixer smooths a change of its volume over a few milliseconds, so it goes to 0 while the engine
    /// stands still. Otherwise the first render after a restart starts at the old level.
    private func silence() {
        playLevel = Ramp(0)
        master.outputVolume = 0
    }

    /// Passes each session and engine notification to `handle(_:)`.
    func watchSession() -> Task<Void, Never> {
        Task { [weak self] in
            await withDiscardingTaskGroup { group in
                for name in Self.sessionNotifications {
                    group.addTask {
                        for await notification in NotificationCenter.default.notifications(named: name) {
                            guard let event = Self.event(from: notification) else { continue }
                            await self?.handle(event)
                        }
                    }
                }
            }
        }
    }

    private static var sessionNotifications: [Notification.Name] {
        #if os(iOS)
            [
                .AVAudioEngineConfigurationChange, AVAudioSession.didBecomeInactiveNotification,
                AVAudioSession.resumptionRecommendationNotification, AVAudioSession.routeChangeNotification,
                AVAudioSession.silenceSecondaryAudioHintNotification,
            ]
        #else
            [.AVAudioEngineConfigurationChange]
        #endif
    }

    private static func event(from notification: Notification) -> SessionEvent? {
        #if os(iOS)
            let info = notification.userInfo
            switch notification.name {
            case AVAudioSession.didBecomeInactiveNotification:
                let context = info?[AVAudioSession.deactivationContextKey] as? AVAudioSession.DeactivationContext
                return context?.source == .app ? nil : .interruptionBegan
            case AVAudioSession.resumptionRecommendationNotification:
                let context = info?[AVAudioSession.resumptionContextKey] as? AVAudioSession.ResumptionContext
                return .interruptionEnded(shouldResume: context?.recommendation == .shouldResume)
            case AVAudioSession.routeChangeNotification:
                let reason = (info?[AVAudioSessionRouteChangeReasonKey] as? UInt).flatMap(
                    AVAudioSession.RouteChangeReason.init(rawValue:))
                return .routeChanged(oldDeviceUnavailable: reason == .oldDeviceUnavailable)
            case AVAudioSession.silenceSecondaryAudioHintNotification:
                let type = (info?[AVAudioSessionSilenceSecondaryAudioHintTypeKey] as? UInt).flatMap(
                    AVAudioSession.SilenceSecondaryAudioHintType.init(rawValue:))
                return type.map { .otherAudioHint(silenceSecondary: $0 == .begin) }
            default:
                break
            }
        #endif
        return notification.name == .AVAudioEngineConfigurationChange ? .configurationChanged : nil
    }
}
