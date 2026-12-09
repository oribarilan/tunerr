import AVFoundation

/// How a Scene plays while another app plays audio. The raw value is what the settings store.
public enum OtherAudioMode: String, CaseIterable, Sendable {
    /// The Scene plays with the other audio and gets 12 dB quieter while it plays.
    case duck
    /// Playing a Scene stops the other app's audio.
    case pause
    /// The Scene plays with the other audio at its own level.
    case alongside

    /// Whether the audio session lets other apps' audio play with the Scene. Every mode uses the playback category.
    public var mixesWithOthers: Bool { self != .pause }

    /// Whether the Scene gets quieter while another app plays audio.
    public var ducks: Bool { self == .duck }

    #if os(iOS)
        var categoryOptions: AVAudioSession.CategoryOptions { mixesWithOthers ? .mixWithOthers : [] }
    #endif
}

/// The renderer follows the other-audio mode. On iOS the audio session hints when another app plays audio. A Mac has
/// no audio session, so there the renderer watches Core Audio's process list itself, and Pause other audio plays
/// alongside.
extension SceneRenderer {
    /// In Duck mode the Scene plays this much quieter while another app plays audio.
    static let duckDb = -12.0
    static let duckFadeSeconds = 1.0

    /// Applies the mode at once, also while the Scene plays.
    public func setOtherAudioMode(_ mode: OtherAudioMode) {
        guard mode != otherAudioMode else { return }
        otherAudioMode = mode
        if started {
            do {
                // Activating the session again lets a change to Pause other audio stop the other app's audio now.
                try playing ? activateSession() : setSessionCategory()
            } catch {
                Self.log.error("Could not apply the other-audio mode: \(error, privacy: .public)")
            }
        }
        // The hint can be stale: no hint notification comes while the mode does not duck.
        readOtherAudioHint()
    }

    /// Reads whether another app plays audio now, so that a podcast that already plays ducks the Scene when it
    /// starts.
    func readOtherAudioHint() {
        #if os(iOS)
            otherAudioPlays = AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint
        #else
            if let otherAudioWatcher { otherAudioPlays = otherAudioWatcher.othersPlay() }
        #endif
        updateDuck()
    }

    /// Ramps the duck level when the mode or the other audio changes it.
    func updateDuck() {
        let duck = otherAudioMode.ducks && otherAudioPlays
        guard duck != ducked else { return }
        ducked = duck
        duckLevel.move(to: duck ? pow(10, Self.duckDb / 20) : 1, at: time, over: Self.duckFadeSeconds)
    }
}

#if os(macOS)
    extension SceneRenderer {
        /// Starts reading the process list each second when the Scene starts to play, and stops when it pauses or
        /// stops. Offline rendering does not watch.
        func watchOtherAudio(_ on: Bool) {
            guard on, otherAudioWatcher != nil, !engine.isInManualRenderingMode else {
                otherAudioTask?.cancel()
                otherAudioTask = nil
                return
            }
            guard otherAudioTask == nil else { return }
            otherAudioTask = Task { [weak self] in
                while (try? await Task.sleep(for: OtherAudioWatcher.interval)) != nil {
                    await self?.checkOtherAudio()
                }
            }
        }

        /// Passes what the watcher reads to `handle(_:)` as the hint that an audio session would give.
        func checkOtherAudio() {
            guard let otherAudioWatcher else { return }
            handle(.otherAudioHint(silenceSecondary: otherAudioWatcher.othersPlay()))
        }
    }
#endif
