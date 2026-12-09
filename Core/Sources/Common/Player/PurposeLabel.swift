import Conductor
import SwiftUI

/// The Purpose in small capitals above the Scene name, in the name's ink. A tap opens the Purpose menu.
struct PurposeLabel: View {
    @Bindable var model: PlayerModel

    var body: some View {
        Button {
            model.purposeMenuOpen = true
        } label: {
            Text(model.purpose.name)
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .tracking(1.5)
                .lineLimit(1)
                .fixedSize()
                // The button's label and value name it. As an element of its own, the text sometimes covered the
                // button's centre, so an accessibility touch there found the text and not the button.
                .accessibilityHidden(true)
                // A larger place to tap than the text, kept clear of the name below it.
                .padding(.top, 12)
                .padding(.bottom, 4)
                .padding(.trailing, 16)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Purpose")
        .accessibilityValue(model.purpose.name)
        .accessibilityIdentifier("purpose")
        .popover(isPresented: $model.purposeMenuOpen) {
            PurposeMenu(model: model).presentationCompactAdaptation(.popover)
        }
    }
}

/// The Purpose choices, with what each one does to the sound. A Purpose that the Scene does not fit is disabled and
/// says why.
private struct PurposeMenu: View {
    @Bindable var model: PlayerModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach([Purpose.relax, .focus, .sleep], id: \.self) { purpose in
                let reason = model.fit[purpose].flatMap { fit in
                    if case .unfit(let reason) = fit { reason } else { nil }
                }
                Button {
                    model.setPurpose(purpose)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: purpose.icon).frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(purpose.name).font(.body)
                            Text(reason ?? purpose.summary).font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 12)
                        Image(systemName: "checkmark").opacity(model.purpose == purpose ? 1 : 0)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(reason != nil)
                .opacity(reason == nil ? 1 : 0.5)
                .accessibilityLabel(purpose.name)
                .accessibilityValue(reason ?? "")
                .accessibilityHint(reason == nil ? purpose.summary : "")
                .accessibilityAddTraits(model.purpose == purpose ? .isSelected : [])
            }
        }
        .padding(.vertical, 6)
        .frame(minWidth: 260)
    }
}

extension Purpose {
    public var name: String {
        switch self {
        case .relax: "Relax"
        case .focus: "Focus"
        case .sleep: "Sleep"
        }
    }

    var summary: String {
        switch self {
        case .relax: "The full range of the Scene"
        case .focus: "Steady, with small changes"
        case .sleep: "Winds down, with a dark screen"
        }
    }

    public var icon: String {
        switch self {
        case .relax: "leaf"
        case .focus: "scope"
        case .sleep: "moon"
        }
    }
}
