import Common
import SwiftUI

/// A page's caption on Home: the kind and the place in the stream, the Scene name, its line, the listener's Mixes of
/// the Scene, and the play hint. VoiceOver reads it as one button.
struct PageCaption: View {
    /// The line under the caption: the session's Scene shows whether it plays, every other Scene offers to play.
    enum Hint: String {
        case play = "Tap to play"
        case playing = "Playing"
        case paused = "Paused"
    }

    let scene: SceneSummary
    let index: Int
    let count: Int
    let mixes: [String]
    let ink: HomeInk
    var hint = Hint.play
    /// While the player opens or closes, its own copy of the name flies in this one's place.
    var titleHidden = false
    /// Reports where the name stands on the screen, for the player's transition.
    var onTitleFrame: (CGRect) -> Void = { _ in }
    @HomeReduceMotion private var reduceMotion

    static let titleSize = 42.0
    static let titleTracking = -0.63
    /// The opacity of the black shadow under the caption.
    static let shadowOpacity = 0.24

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(scene.kind.title) · \(index + 1) of \(count)".uppercased())
                // The name reaches this line on its first frames, so the line goes at once.
                .hiddenWhileTitleFlies(titleHidden, fadeOut: 0)
                .font(.system(size: 12, weight: .semibold, design: .serif))
                .tracking(1.92)
            Text(scene.title)
                .font(.system(size: Self.titleSize, weight: .semibold, design: .serif))
                .tracking(Self.titleTracking)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }, action: onTitleFrame)
                .opacity(titleHidden ? 0 : 1)
            Text(scene.line)
                .font(.system(size: 16))
            if !mixes.isEmpty {
                HStack(spacing: 6) {
                    ForEach(mixes, id: \.self) { mix in
                        Text(mix)
                            .font(.system(size: 12))
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(ink.color.opacity(0.25), in: Capsule())
                    }
                }
            }
            HStack(spacing: 8) {
                Image(systemName: hint == .play ? "play.fill" : "waveform")
                    .symbolEffect(.variableColor.iterative, isActive: hint == .playing && !reduceMotion)
                    .font(.system(size: 16))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(ink.color.opacity(0.28)))
                    .overlay(Circle().stroke(ink.color.opacity(0.5), lineWidth: 0.5))
                Text(hint.rawValue).font(.system(size: 14, weight: .semibold))
            }
            .padding(.top, 4)
        }
        .foregroundStyle(ink.color)
        .shadow(color: .black.opacity(Self.shadowOpacity), radius: 8, y: 1)
        .halo(ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(scene.title)
        .accessibilityValue(
            (["\(scene.kind.title), scene \(index + 1) of \(count)", scene.line]
                + (mixes.isEmpty ? [] : ["Mixes: " + mixes.joined(separator: ", ")])
                + (hint == .play ? [] : [hint.rawValue])).joined(separator: ". ")
        )
        .accessibilityHint(hint == .play ? "Plays the scene" : "Opens the player")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("page.\(scene.id)")
    }
}

extension View {
    /// The soft halo in the inverse colour that keeps text readable where the sky's contrast drops mid swipe.
    @ViewBuilder
    func halo(_ ink: HomeInk) -> some View {
        if ink.halo > 0.001 {
            shadow(color: ink.inverseColor.opacity(ink.halo), radius: 7)
                .shadow(color: ink.inverseColor.opacity(ink.halo * 0.8), radius: 2)
        } else {
            self
        }
    }
}
