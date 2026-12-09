import Foundation

extension TechnoComposer {
    /// Every note but the kick starts up to this far before or after its step (345).
    static let jitter = 0.002
    /// The brightness steps of the rendered voices (`tools/music-render/adapters/techno.mjs`): the energy of the open
    /// hat and the chords, and the base cutoff in Hz of the bass and the acid.
    static let energySteps = [0.2, 0.45, 0.7, 0.95]
    static let bassCutoffs = [160.0, 270, 450, 750]
    static let acidCutoffs = [400.0, 800, 1500, 2800]

    /// The notes of one step at its swung time (332-356). The bar's role puts in the clap fill or the clap roll.
    mutating func notes(
        atStep step: Int, bar: Int, role: BarRole, time: Double, stepSeconds: Double,
        using generator: inout some RandomNumberGenerator
    ) -> [Note] {
        var notes: [Note] = []
        for layer in TechnoLayer.allCases {
            guard let hit = hit(layer, atStep: step, role: role), active.contains(layer) else { continue }
            // 345: each hit's velocity varies a little, and every note but the kick moves up to 2 ms.
            let velocity = hit.velocity * (0.9 + generator.uniform() * 0.2)
            let at = layer == .kick ? time : time + (generator.uniform() - 0.5) * 2 * Self.jitter
            let note = { (voice: String, midi: Int?, release: Double?) in
                Note(layer: layer.rawValue, voice: voice, midi: midi, velocity: velocity, time: at, release: release)
            }
            let phase = Double(bar) + Double(step) / 16
            switch layer {
            case .kick:
                notes.append(note("kick", nil, nil))
            case .hats:  // 263-266: four takes of the closed hat; the open hat by energy.
                let voice = hit.open ? "hat-open-b\(energyStep)" : "hat-\(1 + Int(generator.uniform() * 4))"
                notes.append(note(voice, nil, nil))
            case .clap:  // 268: two takes.
                notes.append(note("clap-\(1 + Int(generator.uniform() * 2))", nil, nil))
            case .perc:  // 297-301
                notes.append(note(hit.tom ? "tom-\(hit.pitch)" : "rim", nil, nil))
            case .bass:  // 276-283: the filter follows the energy and a sine over 32 bars; the note lasts 0.85 steps.
                let cutoff = (140 + 420 * energy) * (0.6 + 0.8 * (0.5 + 0.5 * sin(phase / 32 * 2 * .pi)))
                let duration = 0.85 * stepSeconds
                let voice = "bass-b\(Self.nearestStep(logOf: cutoff, in: Self.bassCutoffs))"
                notes.append(note(voice, chord.root + hit.note, at + 0.6 * duration + 0.03))
            case .stab:  // 287-290
                notes.append(note("stab-\(chord.name)-b\(energyStep)", nil, nil))
            case .acid:  // 304-312: two octaves up; a slide lasts 1.9 steps, a plain note 0.7.
                let cutoff = 300 + 2600 * energy * (0.5 + 0.5 * sin(phase / 12 * 2 * .pi))
                let duration = stepSeconds * (hit.slide ? 1.9 : 0.7)
                let voice = "acid-b\(Self.nearestStep(logOf: cutoff, in: Self.acidCutoffs))"
                notes.append(note(voice, chord.root + 24 + hit.note, at + 0.7 * duration + 0.02))
            }
        }
        return notes
    }

    /// The pattern's hit, or the clap roll of the build (341), or the clap fill with the kick silent after step 12
    /// (342, 343).
    private func hit(_ layer: TechnoLayer, atStep step: Int, role: BarRole) -> TechnoHit? {
        switch (layer, role) {
        case (.clap, .build(let index)):
            guard index == 1 || step % 2 == 0 else { return nil }
            return TechnoHit(velocity: 0.25 + 0.65 * Double(index * 16 + step) / 32)
        case (.clap, .fill) where step >= 12:
            return TechnoHit(velocity: 0.35 + 0.15 * Double(step - 12))
        case (.kick, .fill) where step > 12:
            return nil
        default:
            return patterns[layer]?[step] ?? nil
        }
    }

    /// The brightness step of the open hat and the chords: the nearest energy.
    private var energyStep: Int {
        Self.energySteps.indices.min { abs(Self.energySteps[$0] - energy) < abs(Self.energySteps[$1] - energy) }!
    }

    /// The brightness step whose cutoff is nearest in log frequency.
    static func nearestStep(logOf cutoff: Double, in steps: [Double]) -> Int {
        steps.indices.min { abs(log(steps[$0] / cutoff)) < abs(log(steps[$1] / cutoff)) }!
    }
}
