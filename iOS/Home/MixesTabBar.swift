import SwiftUI

/// The tab bar that My mixes shows at the bottom, to go back to Listen.
struct MixesTabBar: View {
    let showTab: (HomeTab) -> Void

    var body: some View {
        HStack(spacing: 2) {
            tab(.listen, title: "Listen", symbol: "headphones")
            tab(.mixes, title: "My mixes", symbol: "books.vertical")
        }
        .padding(4)
        .glassEffect(.regular, in: Capsule())
    }

    private func tab(_ tab: HomeTab, title: String, symbol: String) -> some View {
        Button {
            showTab(tab)
        } label: {
            VStack(spacing: 1) {
                Image(systemName: symbol).font(.system(size: 19, weight: .medium)).frame(height: 26)
                Text(title).font(.system(size: 11, weight: .medium))
            }
            .frame(minWidth: 100)
            .padding(.vertical, 6)
            .padding(.horizontal, 14)
            .background(tab == .mixes ? Color.primary.opacity(0.12) : .clear, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(tab == .mixes ? .isSelected : [])
        .accessibilityIdentifier("tab.\(tab == .listen ? "listen" : "mixes")")
    }
}
