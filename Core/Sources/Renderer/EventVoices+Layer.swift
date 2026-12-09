import Conductor
import Foundation

/// What the composer sets on a composed Element's layer: its tone and a gain per voice name.
struct LayerControls {
    /// The layer's low-pass cutoff in hertz. Nil until the composer sets one, which leaves each voice at its Distance
    /// cutoff.
    var tone: Ramp?
    /// The voice name of each variant, by variant.
    private let variantVoices: [String?]
    /// The gain of each variant's voice, by variant, so that the ramps read it with no lookup by name.
    private var voiceGains: [Ramp]

    init(variantVoices: [String?]) {
        self.variantVoices = variantVoices
        voiceGains = variantVoices.map { _ in Ramp(1) }
    }

    /// The gain of the voice that the variant belongs to.
    func voiceGain(ofVariant variant: Int, at time: Double) -> Double {
        voiceGains[variant].value(at: time)
    }

    mutating func setVoiceGain(_ gain: Double, voice: String, at time: Double, over seconds: Double) {
        for variant in variantVoices.indices where variantVoices[variant] == voice {
            voiceGains[variant].move(to: gain, at: time, over: seconds)
        }
    }
}

extension EventVoices {
    /// The gain of the voice's note at `time`: the product of these named factors. A new factor is one more term here.
    /// A factor of exactly 1 changes no bit of the product, so a Scene without music plays as before.
    func noteGain(of voice: Voice, at time: Double) -> Double {
        let elementLevel = level.value(at: time)
        let wobble = wobble.gain(at: time)
        let voiceGain = layer.voiceGain(ofVariant: voice.variant, at: time)
        let noteLevel = voice.gain
        let fadeIn = voice.fadeIn(at: time)
        let hold = voice.held?.envelope.gain(at: time) ?? 1
        let dip = dip.gain(at: time)
        return elementLevel * wobble * voiceGain * noteLevel * fadeIn * hold * dip
    }

    /// Ramps the layer tone of a composed Element to `cutoff`. The first ramp starts at the top of the Distance cutoff
    /// range, so no voice's low-pass moves until the ramp passes its Distance cutoff. Other Elements have no layer
    /// tone.
    func setTone(cutoff: Double, at time: Double, over seconds: Double) {
        guard let musicDistance else { return }
        var tone = layer.tone ?? Ramp(max(musicDistance.cutoffNear, musicDistance.cutoffFar))
        tone.move(to: cutoff, at: time, over: seconds)
        layer.tone = tone
    }

    func setNoteGain(_ gain: Double, voice: String, at time: Double, over seconds: Double) {
        layer.setVoiceGain(gain, voice: voice, at: time, over: seconds)
    }

    /// Moves each held note, sounding or not yet sounding, to `distance`: its low-pass, its Space send, its delay send
    /// and its dry level.
    func setHeldDistance(_ distance: Double, at time: Double) {
        guard let musicDistance else { return }
        let tone = layer.tone?.value(at: time)
        for voice in voices where voice.held != nil {
            voice.place(at: distance, musicDistance)
            voice.updateLowPass(tone: tone)
        }
    }
}

extension MusicDistance {
    /// The linear gain of the dry level at `distance`: a straight line in dB from 0 dB to `dryFarDb`.
    func dryGain(at distance: Double) -> Double {
        pow(10, dryFarDb * distance / 20)
    }
}
