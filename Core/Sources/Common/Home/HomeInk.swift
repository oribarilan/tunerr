import SwiftUI

/// The colours of the text and buttons on Home's sky, at any point of a sideways swipe: the ink, its inverse for
/// filled buttons, and a soft halo in the inverse colour. The ink switches quickly where the next Purpose's ink reads
/// better on the blended sky, and the halo grows wherever the contrast drops below what both resting skies give. The
/// rule is `legibleText` of the M2 mockup.
public struct HomeInk: Equatable, Sendable {
    var ink: ArtColor
    var inverse: ArtColor
    /// From 0 to 1.
    public var halo: Double

    public var color: Color { ink.color }
    public var inverseColor: Color { inverse.color }
    /// Whether the ink is dark, so the system controls on the sky take the light appearance.
    public var isDark: Bool { ink.luminance < 0.4 }

    /// The resting contrast that the halo makes up for, at most.
    static let wantedContrast = 4.5

    /// The ink at `blend` of the way from `purpose` toward `toward`.
    public static func home(_ purpose: Purpose, toward: Purpose? = nil, blend: Double = 0, dark: Bool) -> HomeInk {
        let look: PlayerLook = dark ? .dark : .light
        let a = purpose
        let b = toward ?? purpose
        let skyA = PurposeSky.home(a, look: look)
        let skyB = PurposeSky.home(b, look: look)
        let sky = zip(skyA.colors, skyB.colors).map { $0.mixed(with: $1, by: blend) }
        let (inkA, inkB) = (ink(a, look: look), ink(b, look: look))
        var share = 0.0
        if inkA.ink != inkB.ink {
            // Where the second ink never reads better, it still takes over halfway, so each sky ends with its own ink.
            let cross = crossPoint(from: (inkA.ink, skyA.colors), to: (inkB.ink, skyB.colors)) ?? 0.5
            let point = min(max(cross, 0.1), 0.9)
            share = smoothStep(point - 0.02, point + 0.02, blend)
        }
        let ink = inkA.ink.mixed(with: inkB.ink, by: share)
        let rest = min(
            wantedContrast,
            contrast(inkA.ink, on: skyA.colors)
                + (contrast(inkB.ink, on: skyB.colors)
                    - contrast(inkA.ink, on: skyA.colors)) * blend)
        // Where both Purposes share the ink, the inverse still differs, so it follows the sky instead of jumping at the end.
        let inverse = inkA.inverse.mixed(with: inkB.inverse, by: inkA.ink == inkB.ink ? blend : share)
        return HomeInk(
            ink: ink, inverse: inverse,
            halo: min(max((rest - contrast(ink, on: sky)) / 1.2, 0), 0.95))
    }

    /// The contrast of the ink with the top and the low colours of `sky`, whichever is lower.
    static func contrast(_ ink: ArtColor, on sky: [ArtColor]) -> Double {
        min(ratio(ink, sky[0]), ratio(ink, sky[2]))
    }

    static func ratio(_ a: ArtColor, _ b: ArtColor) -> Double {
        let (x, y) = (a.luminance, b.luminance)
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    private static func ink(_ purpose: Purpose, look: PlayerLook) -> (ink: ArtColor, inverse: ArtColor) {
        // Dark mode dims every sky, so the light night ink reads on all of them.
        let shown = look == .light ? purpose : .sleep
        let inverse =
            switch shown {
            case .relax: "#2a2140"
            case .focus: "#14263a"
            case .sleep: "#1a1f3d"
            }
        return (PurposeSky.of(shown).ink, ArtColor(hex: inverse)!)
    }

    /// The share of the swipe at which the second ink reads better than the first on the blended sky.
    private static func crossPoint(
        from a: (ink: ArtColor, sky: [ArtColor]), to b: (ink: ArtColor, sky: [ArtColor])
    ) -> Double? {
        guard a.ink != b.ink else { return nil }
        for step in 0...40 {
            let t = Double(step) / 40
            let sky = zip(a.sky, b.sky).map { $0.mixed(with: $1, by: t) }
            if contrast(b.ink, on: sky) >= contrast(a.ink, on: sky) { return t }
        }
        return nil
    }

    private static func smoothStep(_ low: Double, _ high: Double, _ x: Double) -> Double {
        let t = min(max((x - low) / (high - low), 0), 1)
        return t * t * (3 - 2 * t)
    }
}
