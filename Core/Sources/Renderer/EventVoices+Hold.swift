import AVFoundation

/// A note that loops its clip until its fade-out ends.
struct HeldNote {
    var envelope: HoldEnvelope
    /// The loop the player plays.
    let loop: AVAudioPCMBuffer
    let rate: Double
}

extension EventVoices {
    /// Fades out each held note that starts before `time`, from `time`, over its own fade-out. A note that starts at
    /// `time` or later plays on. A held note that starts before `time` but comes later, in the same batch of Commands
    /// or a later one, is released when it plays, so the order of the release and the note does not matter.
    func releaseHeld(at time: Double) {
        latestHeldRelease = max(latestHeldRelease, time)
        for voice in voices {
            releaseIfDue(voice, at: time)
        }
    }

    /// Releases the voice's held note at `time` if the note starts before it.
    func releaseIfDue(_ voice: Voice, at time: Double) {
        guard let start = voice.held?.envelope.start, start < time else { return }
        voice.held?.envelope.release(at: time)
    }

    /// After the engine restarted and every voice stopped and played again: starts each held note's loop again, at
    /// once if the note has started or at its start if not. Its level goes on along its fades, so it does not start
    /// again from silence.
    func restartHeld(clock: ClockReading) {
        for voice in voices {
            guard let held = voice.held else { continue }
            if let end = held.envelope.end, end <= clock.seconds {
                // It went silent before the ramps could end it; the player is stopped already.
                voice.held = nil
                continue
            }
            // Each player's timeline starts again at 0 with its first render, but until then the player still gives
            // its time from before the reset. So the start counts from 0, not from the player's time.
            let rate = held.loop.format.sampleRate
            let ahead = max(held.envelope.start - clock.seconds, 0) * rate * held.rate
            let start = ahead > 0 ? AVAudioTime(sampleTime: AVAudioFramePosition(ahead.rounded()), atRate: rate) : nil
            voice.player.scheduleBuffer(held.loop, at: start, options: .loops)
        }
    }
}
