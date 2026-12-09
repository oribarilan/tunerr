import Common
import SwiftUI

/// Every bundled Scene, with no Purpose filter, so the Scenes that fit no Purpose are here too. A filter shows one
/// kind. A tap plays the Scene, and its player grows from the tile.
struct AllScenesView: View {
    let scenes: [SceneSummary]
    let open: (SceneSummary, PlayerSource) -> Void
    @State private var kind: SceneKind?
    @State private var tiles = ScreenFrames()

    /// The kinds the filter offers besides All: the ones that have Scenes.
    private var kinds: [SceneKind] {
        SceneKind.allCases.filter { kind in scenes.contains { $0.kind == kind } }
    }

    var body: some View {
        let shown = scenes.filter { kind == nil || $0.kind == kind }
        ScrollView {
            Picker("Kind", selection: $kind) {
                Text(SceneKind.allTitle).tag(SceneKind?.none)
                ForEach(kinds, id: \.self) { kind in
                    Text(kind.title).tag(SceneKind?.some(kind))
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            // Ten Scenes at most, so the grid is not lazy: every tile is there for VoiceOver and the UI tests.
            Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                ForEach(Array(stride(from: 0, to: shown.count, by: 2)), id: \.self) { first in
                    GridRow {
                        tile(shown[first])
                        if first + 1 < shown.count { tile(shown[first + 1]) } else { Color.clear }
                    }
                }
            }
            .padding(16)
        }
        .navigationTitle("All scenes")
    }

    private func tile(_ scene: SceneSummary) -> some View {
        Button {
            open(scene, PlayerSource(art: tiles.frames[scene.id], title: nil))
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                // The art draws at 393 x 440 and scales to the tile's width; the tile shows its top 393 x 229. The art
                // sits in an overlay so its fixed size does not set the Grid column's width.
                Color.clear
                    .aspectRatio(393 / 229, contentMode: .fit)
                    .overlay(alignment: .topLeading) {
                        GeometryReader { proxy in
                            ZStack {
                                ListenSky(purpose: .relax, sun: ListenSky.Sun(scene: scene.id, purpose: .relax))
                                ListenLand(scene: scene.id, purpose: .relax, still: true)
                            }
                            .frame(width: 393, height: 440)
                            // The art shrinks to the tile, so it is not flattened into images of its full size first.
                            .environment(\.artFlattens, false)
                            .scaleEffect(proxy.size.width / 393, anchor: .topLeading)
                        }
                    }
                    .clipped()
                VStack(alignment: .leading, spacing: 2) {
                    Text(scene.title).font(.headline).lineLimit(1)
                    Text(scene.kind.title).font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
            }
            .background(.quaternary)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { [tiles] in
            tiles.frames[scene.id] = $0
        }
        .accessibilityLabel(scene.title)
        .accessibilityValue(scene.kind.title)
        .accessibilityIdentifier("scene.\(scene.id)")
    }
}
