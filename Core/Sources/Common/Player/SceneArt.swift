import Conductor
import SwiftUI

/// The player's look: Sleep is always night. Otherwise the art follows the Purpose, dimmed in dark mode.
enum PlayerLook {
    case light, dark, sleep

    init(sleep: Bool, scheme: ColorScheme) {
        self = sleep ? .sleep : scheme == .dark ? .dark : .light
    }

    var scheme: ColorScheme { self == .light ? .light : .dark }
}

/// The Paper glow sky of one Purpose, from the M2 look of `showcases/tunerr-horizon-bottom.html`.
struct PurposeSky: Sendable {
    /// Top, middle and low colours of the sky gradient.
    var colors: [ArtColor]
    /// The sun or the moon.
    var body: ArtColor
    /// Where the sun or the moon stands on its arc, in degrees: 0 is the right end, 180 the left end.
    var angle: Double
    /// 1 for the night of Sleep: stars, a moon and dimmed paper.
    var night: Double
    /// How far the land colours move toward the paper tint.
    var mute: Double
    /// The text colour on this sky in light mode.
    var ink: ArtColor
    /// How strong the glow around the sun or the moon is, from 0 to 1. The Focus and Relax suns glow less, so white
    /// text near them keeps 4.5:1 (owner's answers, 2026-12-05).
    var glow = 1.0

    static func of(_ purpose: Purpose) -> PurposeSky {
        switch purpose {
        case .relax: relax
        case .focus: focus
        case .sleep: sleep
        }
    }

    /// Each Purpose's sky, made once.
    private static let relax = make(.relax)
    private static let focus = make(.focus)
    private static let sleep = make(.sleep)

    private static func make(_ purpose: Purpose) -> PurposeSky {
        func mix(_ colors: [String], toward tints: [String], by amount: Double) -> [ArtColor] {
            zip(colors, tints).map { ArtColor(hex: $0)!.mixed(with: ArtColor(hex: $1)!, by: amount) }
        }
        switch purpose {
        case .relax:
            return PurposeSky(
                colors: ["#654c64", "#985e54", "#de9f71"].map { ArtColor(hex: $0)! }, body: ArtColor(hex: "#ffd58a")!,
                angle: 155, night: 0, mute: 0.34, ink: ArtColor(hex: "#ffffff")!, glow: 0.25)
        case .focus:
            return PurposeSky(
                colors: ["#1f5aa6", "#2c69ad", "#3a76b6"].map { ArtColor(hex: $0)! }, body: ArtColor(hex: "#fff4cf")!,
                angle: 90, night: 0, mute: 0.14, ink: ArtColor(hex: "#ffffff")!, glow: 0.25)
        case .sleep:
            return PurposeSky(
                colors: mix(["#04060f", "#10163a", "#27305e"], toward: ["#1a1f3d", "#262c52", "#363c66"], by: 0.35),
                body: ArtColor(hex: "#e9edff")!, angle: 28, night: 1, mute: 0.36, ink: ArtColor(hex: "#f4efe4")!)
        }
    }
}

/// A Scene's art in one Purpose and look: every colour that the views draw with. A Scene without art settings
/// gets a plain grey land.
struct SceneArt {
    var settings: SceneArtSettings?
    var purpose: Purpose
    var look: PlayerLook
    var sky: PurposeSky
    /// How much larger the details stand than in the compose tool: 1, or more in the Mac menu's card.
    var detailScale = 1.0
    /// The lowest point of the words over the art, in screen points, such as Home's kind row or the player's Section.
    /// A far wall's window stays below it. Nil keeps the window of the Scene file.
    var wordsBottom: Double?

    private static let paperTint = ArtColor(hex: "#c9bca3")!
    private static let lightPaper = ArtColor(hex: "#fffaf0")!
    private static let plainPalette = ["#2f3438", "#5c656b", "#b9c0c4"].map { ArtColor(hex: $0)! }

    init(settings: SceneArtSettings?, purpose: Purpose, look: PlayerLook) {
        self.settings = settings
        self.purpose = purpose
        self.look = purpose == .sleep ? .sleep : look
        var sky = PurposeSky.of(purpose)
        if self.look == .dark { sky.colors = sky.colors.map(\.dimmed) }
        if let angle = settings?.sunAngle { sky.angle = angle[purpose] }
        self.sky = sky
    }

    /// The bundled art of a Scene.
    @MainActor
    static func of(_ scene: String, purpose: Purpose, look: PlayerLook) -> SceneArt {
        SceneArt(settings: SceneArtSettings.bundled(scene), purpose: purpose, look: look)
    }

    /// Paper is dimmed at night, and in dark mode.
    private var dims: Bool { look != .light }

    /// A colour from the Scene file, in this Purpose and look. The file's Sleep colours are already dimmed.
    func paint(_ paint: PerPurpose<ArtColor>) -> ArtColor {
        look == .dark ? paint[purpose].dimmed : paint[purpose]
    }

    /// The paper of a land layer, 0 far to 2 near, as the compose tool mixes it.
    func paper(_ layer: Int) -> ArtColor {
        let tone = layer == 0 ? settings?.farTone?[purpose, look] ?? 0 : 0
        return untonedFill(layer).toned(tone)
    }

    /// A layer's paper colour before the far wall's tone.
    private func untonedFill(_ layer: Int) -> ArtColor {
        let palette = settings?.palette ?? Self.plainPalette
        let base = palette[2 - layer].mixed(with: Self.paperTint, by: sky.mute)
        return dims ? base.dimmed : base
    }

    /// The paper of the city behind the far layer's wall: the far paper before the wall's tone, moved toward the sky's
    /// middle colour, then toward black.
    func cityPaper(_ city: ArtCity) -> ArtColor {
        let fill = untonedFill(0).mixed(with: sky.colors[1], by: city.skyMix)
        return fill.mixed(with: ArtColor(red: 0, green: 0, blue: 0), by: city.darken)
    }

    /// The back wall's top, middle and low colours: the sky's colours moved toward their mean, then toward black or
    /// white.
    func backWallColors(_ wall: ArtBackWall) -> [ArtColor] {
        let count = Double(sky.colors.count)
        let mean = ArtColor(
            red: sky.colors.map(\.red).reduce(0, +) / count, green: sky.colors.map(\.green).reduce(0, +) / count,
            blue: sky.colors.map(\.blue).reduce(0, +) / count)
        return sky.colors.map { $0.mixed(with: mean, by: wall.flatten).toned(wall.darken[purpose, look]) }
    }

    /// The player's panel: the near land.
    var panel: ArtColor { paper(2) }

    /// The name and the Section on the sky.
    var skyInk: Color { (look == .light ? sky.ink : PurposeSky.of(.sleep).ink).color }
    var land: Color { panel.color }
    /// The controls on the panel: dark on a light panel, light on a dark one.
    var landInk: Color { Self.ink(on: panel).color }

    /// The appearance of the system controls on the panel.
    var scheme: ColorScheme { Self.ink(on: panel).luminance < panel.luminance ? .light : .dark }

    /// The ink for text on `background`: the background darkened or lightened, whichever reads better.
    static func ink(on background: ArtColor) -> ArtColor {
        let dark = background.mixed(with: ArtColor(red: 0, green: 0, blue: 0), by: 0.9)
        let light = background.mixed(with: lightPaper, by: 0.92)
        // Against a lighter colour, the darker one's luminance plus 0.05 is the smaller share: the WCAG ratio.
        let darkRatio = (background.luminance + 0.05) / (dark.luminance + 0.05)
        let lightRatio = (light.luminance + 0.05) / (background.luminance + 0.05)
        return darkRatio > lightRatio ? dark : light
    }
}
