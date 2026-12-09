import Common
import SwiftUI

/// The sign that shows while the listener pulls the first page down: past `ListenMotion.pullToSurprise` it says that
/// letting go runs Surprise me.
struct PullIndicator: View {
    let pull: Double
    let ink: HomeInk

    var body: some View {
        let armed = pull > ListenMotion.pullToSurprise
        VStack(spacing: 6) {
            Image(systemName: "shuffle")
                .font(.system(size: 19, weight: .semibold))
                .rotationEffect(.degrees(pull * 2.4))
                .foregroundStyle(armed ? ink.inverseColor : ink.color)
                .frame(width: 44, height: 44)
                .background(Circle().fill(armed ? ink.color : ink.color.opacity(0.2)))
                .overlay(Circle().stroke(ink.color.opacity(0.35), lineWidth: 0.5))
            Text(armed ? "Release to surprise" : "Pull to surprise")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(ink.color)
                .halo(ink)
        }
        .opacity(min(max(pull / 50, 0), 1))
        .accessibilityHidden(true)
    }
}
