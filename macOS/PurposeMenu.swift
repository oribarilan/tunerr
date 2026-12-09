import Common
import SwiftUI

/// Relax, Focus and Sleep as a menu, with a check mark on the current Purpose. A Purpose that the open Scene does not
/// fit is disabled, with its reason as help. On the card it is a small label over the Scene name, as on the iPhone; in
/// the control row, while no Scene is open, it is a row button.
struct PurposeMenu: View {
    enum Style {
        case card, row
    }

    let playback: ScenePlayback
    let catalog: SceneCatalog?
    let style: Style
    /// The menu's section animation, so the Scenes list and the window change together with the Purpose.
    let animation: Animation?

    /// How far the card's label reaches above and below its text, so it is at least 22 pt tall.
    private static let cardSlop = 5.0

    var body: some View {
        let current = catalog?.scene(playback.sceneID)
        let purpose = playback.purpose
        Menu {
            ForEach(Array(Purpose.allCases.enumerated()), id: \.element) { index, choice in
                let reason = current?.unfitReason(choice)
                Toggle(
                    isOn: Binding(
                        get: { purpose == choice },
                        set: { _ in withAnimation(animation) { playback.setPurpose(choice) } })
                ) {
                    Label(choice.name, systemImage: choice.icon)
                }
                .disabled(reason != nil)
                // The help sits outside the disabled item, so the reason still shows on a disabled Purpose.
                .help(reason ?? "\(choice.name) (\(index + 1))")
                .accessibilityHint(reason ?? "")
            }
        } label: {
            switch style {
            case .card:
                HStack(spacing: 3) {
                    Text(purpose.name.uppercased())
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.5)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 7, weight: .bold))
                }
                // A taller place to click than the small text; the menu's outer padding takes it back, so the
                // text keeps its place.
                .padding(.vertical, Self.cardSlop + 2)
                .contentShape(Rectangle())
            case .row:
                Label(purpose.name, systemImage: purpose.icon)
            }
        }
        .menuIndicator(.hidden)
        .fixedSize()
        .modifier(CardMenuStyle(on: style == .card))
        .padding(.vertical, style == .card ? -Self.cardSlop : 0)
        .help("Purpose (1, 2, 3)")
        .accessibilityLabel("Purpose")
        .accessibilityValue(purpose.name)
    }
}

/// On the card the menu is only its label, in the card's ink.
private struct CardMenuStyle: ViewModifier {
    let on: Bool

    func body(content: Content) -> some View {
        if on {
            content.menuStyle(.button).buttonStyle(.plain)
        } else {
            content
        }
    }
}
