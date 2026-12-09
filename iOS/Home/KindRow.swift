import Common
import SwiftUI

/// The row of kinds under the Purpose words: All, then each kind that has a Scene in the Purpose's stream. The chosen
/// word stays lit, and a tap on another word filters the stream. The layout follows variant A2 of
/// `showcases/tunerr-category-nav.html`.
struct KindRow: View {
    let purpose: Purpose
    /// The kinds after All, from `ListenStream.kinds(for:in:)`.
    let kinds: [SceneKind]
    /// The lit kind. Nil is All.
    let chosen: SceneKind?
    let ink: HomeInk
    /// A finger went down on a word: the touch has not locked to an axis yet.
    let touchBegan: () -> Void
    /// Chooses a kind. `byTouch` is false for VoiceOver's activation, which has no touch on Home.
    let choose: (_ kind: SceneKind?, _ byTouch: Bool) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach([nil] + kinds.map(Optional.some), id: \.self) { kind in
                word(kind)
            }
        }
        // A tap in a gap between two words lands on the row, not on the page behind it.
        .contentShape(Rectangle())
        .foregroundStyle(ink.color)
        .shadow(color: .black.opacity(0.24), radius: 8, y: 1)
        .halo(ink)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Show in \(purpose.name)")
    }

    private func word(_ kind: SceneKind?) -> some View {
        let lit = kind == chosen
        let name = kind?.title ?? SceneKind.allTitle
        return Button {
            if !lit { choose(kind, true) }
        } label: {
            // The hidden semibold copy keeps the word's width when it lights, so the other words stay still.
            ZStack {
                Text(name).font(.system(size: 14, weight: .semibold)).hidden()
                Text(name).font(.system(size: 14, weight: lit ? .semibold : .medium))
            }
            .fixedSize()
            .padding(.horizontal, 11)
            .frame(height: ListenLayout.kindPillHeight)
            .background(Capsule().fill(ink.color.opacity(lit ? 0.2 : 0)))
            .overlay(Capsule().stroke(ink.color.opacity(lit ? 0.35 : 0), lineWidth: 0.5))
            // The lit mark crossfades to the new word; it never slides.
            .animation(.easeOut(duration: 0.2), value: lit)
            .frame(minWidth: ListenLayout.kindHitSize)
            .frame(height: ListenLayout.kindHitSize)
            .contentShape(Rectangle())
        }
        .buttonStyle(KindWordStyle(pressed: touchBegan))
        .accessibilityLabel(name)
        .accessibilityHint(lit ? "" : kind.map { "Shows only \($0.title) scenes" } ?? "Shows every scene")
        .accessibilityAddTraits(lit ? .isSelected : [])
        .accessibilityAction {
            if !lit { choose(kind, false) }
        }
        .accessibilityIdentifier("kind.\(kind?.rawValue ?? "all")")
    }
}

/// A plain button that dims while pressed and reports when a finger goes down on it, before its action can run.
private struct KindWordStyle: ButtonStyle {
    let pressed: () -> Void

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.5 : 1)
            .onChange(of: configuration.isPressed) { _, down in
                if down { pressed() }
            }
    }
}
