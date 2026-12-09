import Common
import SwiftUI
import UIKit

/// The player over Home. It grows from the page's land or the tile it was opened from, while the Scene name flies
/// from its place on Home to its place in the player. A drag down on the sky follows the finger and closes it; the
/// close button and the escape gesture close it too. Every touch on it wakes its resting controls.
struct PlayerOverlay: View {
    let screen: PlayerScreen
    let title: String
    let ink: Color
    /// The colour of the Scene name on Home. The Purpose can change in the player, so the two inks can differ.
    let homeInk: Color
    let transition: PlayerTransition
    /// The bottom of the area that a close drag can start in, for a screen height: the sky above the panel.
    let dragZone: (Double) -> Double
    let wake: () -> Void
    /// Nil until a drag decides: true when it closes the player, false when it belongs to the player's controls.
    @State private var closing: Bool?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Read here, not by `onGeometryChange`, so the first frame already places the name and the clip.
        GeometryReader { proxy in
            player(frame: proxy.frame(in: .global), insets: proxy.safeAreaInsets)
        }
    }

    @ViewBuilder
    private func player(frame: CGRect, insets: EdgeInsets) -> some View {
        let progress = transition.progress
        let reduce = transition.reduceMotion
        let full = CGRect(x: 0, y: 0, width: frame.width, height: frame.maxY + insets.bottom)
        let grow = reduce ? 1 : progress
        let source = transition.source ?? full.insetBy(dx: full.width * 0.3, dy: full.height * 0.3)
        let clip = Self.lerp(source, full, grow).offsetBy(dx: -frame.minX, dy: -frame.minY)
        let controls = reduce ? progress : min(max((progress - 0.5) / 0.5, 0), 1)
        let flying = transition.titleFlies
        screen
            .environment(\.playerTitleHidden, flying)
            .gesture(TouchWatcher(onTouch: wake))
            .clipShape(Rectangle().path(in: clip))
            .opacity(transition.opacity)
            .overlay(alignment: .top) {
                Capsule().fill(ink.opacity(0.5)).frame(width: 36, height: 5)
                    .offset(y: -10)
                    .opacity(controls)
                    .accessibilityHidden(true)
            }
            .overlay(alignment: .topLeading) {
                GlassIconButton(symbol: "chevron.down", label: "Close player", ink: ink) { transition.close() }
                    .accessibilityIdentifier("closePlayer")
                    .padding(.leading, 12)
                    .opacity(controls)
            }
            .overlay(alignment: .topLeading) {
                if flying, let from = transition.titleSource {
                    flyingTitle(from: from, progress: progress, frame: frame)
                }
            }
            .simultaneousGesture(closeDrag(zone: dragZone(full.height)))
            .accessibilityAction(.escape) { transition.close() }
            // A player that opens again, while its Scene played on, shows its controls.
            .onAppear(perform: wake)
    }

    /// The Scene name between its place on Home and its place in the player, in this view's coordinates.
    private func flyingTitle(from: CGRect, progress: Double, frame: CGRect) -> some View {
        let start = CGPoint(x: from.minX - frame.minX, y: from.minY - frame.minY)
        let end = CGPoint(x: PlayerScreen.titleOrigin.x - frame.minX, y: PlayerScreen.titleOrigin.y - frame.minY)
        let size = Self.lerp(PageCaption.titleSize, landedSize, progress)
        return Text(title)
            .font(.system(size: size, weight: .semibold, design: .serif))
            // The same spacing as on Home, so the two copies match where they meet; the player's name has none.
            .tracking(Self.lerp(PageCaption.titleTracking, 0, progress))
            .foregroundStyle(homeInk.mix(with: ink, by: progress))
            // Home's caption has a shadow and the player's name has none.
            .shadow(color: .black.opacity(PageCaption.shadowOpacity * (1 - progress)), radius: 8, y: 1)
            .fixedSize()
            .offset(x: Self.lerp(start.x, end.x, progress), y: Self.lerp(start.y, end.y, progress))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// The size of the player's name, with the player's limit on the text size.
    private var landedSize: Double {
        let category = UIContentSizeCategory(min(typeSize, PlayerScreen.headTypeLimit))
        let traits = UITraitCollection(preferredContentSizeCategory: category)
        return UIFont.preferredFont(forTextStyle: .largeTitle, compatibleWith: traits).pointSize
    }

    private func closeDrag(zone: Double) -> some Gesture {
        DragGesture(minimumDistance: ListenMotion.directionLock, coordinateSpace: .global)
            .onChanged { value in
                if closing == nil {
                    let down = abs(value.translation.height) > abs(value.translation.width)
                    closing = down && value.startLocation.y < zone
                }
                if closing == true { transition.dragChanged(value.translation.height) }
            }
            .onEnded { value in
                if closing == true { transition.dragEnded(value.translation.height, velocity: value.velocity.height) }
                closing = nil
            }
    }

    private static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

    private static func lerp(_ a: CGRect, _ b: CGRect, _ t: Double) -> CGRect {
        CGRect(
            x: lerp(a.minX, b.minX, t), y: lerp(a.minY, b.minY, t), width: lerp(a.width, b.width, t),
            height: lerp(a.height, b.height, t))
    }
}
