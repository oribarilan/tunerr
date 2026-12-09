import Common
import SwiftUI

/// The Purpose words at the top of Home: the current Purpose large in the middle and its two neighbours small at the
/// sides. They slide and grow with the swipe, and a tap on a neighbour changes the Purpose. Above them, until the
/// listener first changes the Purpose, a hint says that a swipe changes it. The kind row has the place below them.
struct PurposeWords: View {
    let motion: ListenMotion
    let ink: HomeInk
    let width: Double
    let reduceMotion: Bool

    var body: some View {
        ZStack(alignment: .top) {
            ForEach(ListenStream.purposes, id: \.self) { purpose in
                word(purpose, place: motion.wordPlace(of: purpose))
            }
            if !motion.hasSwiped {
                SwipeHint(ink: ink)
                    .position(x: width / 2, y: ListenLayout.swipeHintY)
            }
        }
        .frame(width: width, height: 90, alignment: .top)
    }

    private func word(_ purpose: Purpose, place: Double) -> some View {
        let shown = ListenLayout.word(
            place: place, restPlace: ListenMotion.wordPlace(of: purpose, around: motion.purpose),
            nextRestPlace: ListenMotion.wordPlace(of: purpose, around: motion.neighbor), blend: motion.blend,
            reduceMotion: reduceMotion)
        let current = abs(place) < 0.5
        return Button {
            if !current { motion.stepPurpose(place > 0 ? 1 : -1) }
        } label: {
            Text(purpose.name)
                .font(.system(size: 44, weight: .semibold, design: .serif))
                .tracking(-0.44)
                .fixedSize()
                .padding(.horizontal, 8)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(ink.color)
        .shadow(color: .black.opacity(0.17), radius: 9, y: 1)
        .halo(ink)
        .scaleEffect(shown.scale, anchor: UnitPoint(x: 0.5, y: 0.7))
        .opacity(shown.opacity)
        .allowsHitTesting(abs(place) <= 1.25)
        .position(x: width / 2 + shown.x, y: 30)
        .accessibilityLabel(purpose.name)
        // Selected is the Purpose that Home shows, which changes when a swipe arrives, not when it passes halfway.
        .accessibilityHint(purpose == motion.purpose ? "" : "Changes the Purpose")
        .accessibilityAddTraits(purpose == motion.purpose ? .isSelected : [])
        .accessibilityHidden(abs(place) > 1.25)
        .accessibilityIdentifier("purposeWord.\(purpose.name.lowercased())")
    }
}

/// "Swipe to change", between two chevrons.
private struct SwipeHint: View {
    let ink: HomeInk

    var body: some View {
        // It stays still and solid: a pulse would keep Home animating, and the app never idle, until the first swipe.
        HStack(spacing: 6) {
            Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold))
            Text("Swipe to change").font(.system(size: 13, weight: .medium))
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
        }
        .foregroundStyle(ink.color)
        .shadow(color: .black.opacity(0.18), radius: 4, y: 1)
        .halo(ink)
        .accessibilityHidden(true)
    }
}
