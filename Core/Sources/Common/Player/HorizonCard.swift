import Conductor
import PlayerLayout
import SwiftUI

/// The Mac menu's card: the open Scene's art with a label, the Scene name and the Section on the sky, and the play
/// button on the near crest. It shows nothing while no Scene is open.
public struct HorizonCard<Heading: View>: View {
    private let playback: ScenePlayback
    private let heading: Heading
    private let moving: Bool
    @Environment(\.colorScheme) private var scheme

    /// `heading` sits over the name, in the name's ink, such as the Mac's Purpose menu. The art moves only while
    /// `moving` is true and the Scene plays, so a hidden card costs nothing.
    public init(playback: ScenePlayback, moving: Bool = true, @ViewBuilder heading: () -> Heading) {
        self.playback = playback
        self.moving = moving
        self.heading = heading()
    }

    public var body: some View {
        if let model = playback.model {
            let art = SceneArt.of(
                model.scene.id, purpose: model.purpose, look: PlayerLook(sleep: false, scheme: scheme))
            ZStack(alignment: .topLeading) {
                CardArt(
                    art: art, scene: model.scene.id, events: model.snapshot.events, playing: model.playing && moving,
                    pace: model.landPace)
                words(model, ink: art.skyInk)
                playButton(model, art: art)
                    .position(x: MenuLayout.playX, y: MenuLayout.crest - MenuLayout.playAboveCrest)
            }
            .frame(width: MenuLayout.cardWidth, height: MenuLayout.cardHeight)
            .clipShape(RoundedRectangle(cornerRadius: MenuLayout.cardCorner))
        }
    }

    private func words(_ model: PlayerModel, ink: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            heading
            Text(model.scene.title)
                .font(.system(size: 22, weight: .semibold, design: .serif))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Label(model.snapshot.section, systemImage: "waveform")
                .font(.system(size: 11, weight: .medium))
                .accessibilityLabel("Section, \(model.snapshot.section)")
        }
        .foregroundStyle(ink)
        .shadow(color: .black.opacity(0.24), radius: 8, y: 1)
        .padding(.leading, 12)
        .padding(.top, 9)
        .frame(maxWidth: MenuLayout.playX - MenuLayout.playDiameter / 2 - 4, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private func playButton(_ model: PlayerModel, art: SceneArt) -> some View {
        Button {
            model.togglePlay()
        } label: {
            Image(systemName: model.playing ? "pause.fill" : "play.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(art.land)
                .frame(width: MenuLayout.playDiameter, height: MenuLayout.playDiameter)
                .background(art.landInk, in: Circle())
                .shadow(color: .black.opacity(0.38), radius: 5, y: 4)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(model.playing ? "Pause (Space)" : "Play (Space)")
        .accessibilityLabel(model.playing ? "Pause \(model.scene.title)" : "Play \(model.scene.title)")
    }
}

/// The card's art: the player's art scaled down so that the land fills the lower half of the card, with the near
/// crest under the play button. The first frame shows a still image from `CardArtCache`, so the card is complete at
/// once; while the Scene plays, the moving art takes over a moment later, unless Reduce Motion is on.
struct CardArt: View {
    var art: SceneArt
    var scene: String
    var events: [String: Int]
    var playing: Bool
    var pace = LandPace()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @State private var shown = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let image = CardArtCache.image(scene: scene, art: art, scale: displayScale) {
                Image(decorative: image, scale: displayScale)
            }
            if shown, playing, !reduceMotion {
                Self.scaled(art: art, events: events, playing: true, pace: pace)
            }
        }
        .frame(width: MenuLayout.cardWidth, height: MenuLayout.cardHeight, alignment: .topLeading)
        // Each time the art starts moving, as when the menu opens on a playing Scene, the still image shows first.
        .task(id: playing) {
            shown = false
            guard playing else { return }
            try? await Task.sleep(for: .milliseconds(100))
            if !Task.isCancelled { shown = true }
        }
        .accessibilityHidden(true)
    }

    /// How much the phone's art shrinks in the card: the land box fills `MenuLayout.landShare` of its height.
    static let scale = MenuLayout.cardHeight * MenuLayout.landShare / SceneArtSettings.landHeight

    /// The player's art laid out on a screen as large as the card divided by `scale`, then scaled into the card. The
    /// width stretches, so the land reads as a wide horizon, and the details stand `MenuLayout.cardDetailScale` times
    /// larger. Nothing is flattened before the scale-down, so the moving art should be as sharp as the still image;
    /// that holds off screen, and on screen it follows from how a compositing group draws.
    static func scaled(art: SceneArt, events: [String: Int], playing: Bool, pace: LandPace = LandPace()) -> some View {
        let size = CGSize(width: MenuLayout.cardWidth / scale, height: MenuLayout.cardHeight / scale)
        var art = art.withDetails(scaledBy: MenuLayout.cardDetailScale)
        art.wordsBottom = MenuLayout.cardWordsBottom / scale
        return PlayerArt(
            art: art, size: size, lift: 0,
            crest: MenuLayout.crest / scale, events: events, playing: playing, pace: pace,
            panelAnimation: nil, crestX: MenuLayout.playX / MenuLayout.cardWidth
        )
        .frame(width: size.width, height: size.height)
        .environment(\.artFlattens, false)
        .scaleEffect(scale, anchor: .topLeading)
        .frame(width: MenuLayout.cardWidth, height: MenuLayout.cardHeight, alignment: .topLeading)
        .clipped()
    }
}

/// The still card art of the open Scene, drawn once for each Scene, Purpose and look, so that opening the menu does
/// not draw the art again. It keeps only the latest few images.
@MainActor
enum CardArtCache {
    private struct Key: Hashable {
        var scene: String
        var purpose: Purpose
        var look: PlayerLook
        var scale: Double
    }

    private static let limit = 4
    private static var images: [Key: CGImage] = [:]
    private static var order: [Key] = []
    /// The look and the display scale of the last card shown, for drawing ahead while the menu is closed.
    private static var lastLook = PlayerLook.light
    private static var lastScale = 2.0

    /// The still art, drawn now if it is not cached yet.
    static func image(scene: String, art: SceneArt, scale: Double) -> CGImage? {
        lastLook = art.look == .sleep ? lastLook : art.look
        lastScale = scale
        let key = Key(scene: scene, purpose: art.purpose, look: art.look, scale: scale)
        if let image = images[key] { return image }
        let renderer = ImageRenderer(content: CardArt.scaled(art: art, events: [:], playing: false))
        renderer.scale = scale
        guard let image = renderer.cgImage else { return nil }
        images[key] = image
        order.append(key)
        if order.count > limit { images[order.removeFirst()] = nil }
        return image
    }

    /// Draws the card of `scene` in `purpose` ahead, in the look of the last card shown.
    static func prepare(scene: String, purpose: Purpose) {
        let art = SceneArt.of(scene, purpose: purpose, look: lastLook)
        _ = image(scene: scene, art: art, scale: lastScale)
    }
}

extension SceneArt {
    /// The same art with every detail `factor` times larger about its anchor.
    func withDetails(scaledBy factor: Double) -> SceneArt {
        var art = self
        art.detailScale *= factor
        guard var settings = art.settings else { return art }
        for index in settings.details.indices { settings.details[index].size *= factor }
        art.settings = settings
        return art
    }
}
