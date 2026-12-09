import Common
import SwiftUI

/// A Scene or a named Mix as the bottom row shows it: the listener's last pick for a Purpose, or the Scene that the
/// session holds.
struct DockPick: Equatable {
    var scene: SceneSummary.ID
    var purpose: Purpose
    /// The Mix's name, or the Scene's.
    var name: String
}

/// Home's two tabs.
enum HomeTab: Hashable {
    case listen, mixes
}

/// The bottom row of Home in one glass shape, always open on every page (B6 in `showcases/tunerr-horizon-bottom.html`,
/// without its shrinking): Surprise me, the last pick, smaller and quieter, and the two tabs. While the session holds a
/// Scene, the Scene takes the last pick's place, with a level icon and a play/pause button.
struct HomeDock: View {
    let ink: HomeInk
    let lastPick: DockPick?
    /// The Scene that the session holds, playing or paused. Nil before the first Scene starts.
    let nowPlaying: DockPick?
    let isPlaying: Bool
    let width: Double
    let surprise: () -> Void
    /// Plays the last pick. The frame is where its small art stands on the screen, for the player to grow from.
    let playLastPick: (CGRect) -> Void
    /// Opens the player of the Scene that the session holds, growing from the frame of its small art.
    let reopen: (CGRect) -> Void
    let togglePlay: () -> Void
    let showTab: (HomeTab) -> Void
    @HomeReduceMotion private var reduceMotion
    @State private var artFrame = CGRect.zero

    private static let height = 62.0

    var body: some View {
        row
            .frame(width: width - 24 - 12, height: 50)
            .padding(.leading, 6)
            .frame(width: width - 24, height: Self.height, alignment: .leading)
            .clipShape(Capsule())
            .background {
                Capsule().fill(.clear).glassEffect(.regular.tint(ink.inverseColor.opacity(0.42)), in: Capsule())
            }
            .frame(width: width - 24, height: Self.height + 4, alignment: .bottomLeading)
    }

    private var row: some View {
        HStack(spacing: 6) {
            Button(action: surprise) {
                Image(systemName: "shuffle")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(ink.inverseColor)
                    .frame(width: 50, height: 50)
                    .background(ink.color, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Surprise me")
            .accessibilityIdentifier("surprise")
            if let nowPlaying {
                nowPlayingSlot(nowPlaying)
            } else if let lastPick {
                lastPickButton(lastPick)
            } else {
                Spacer(minLength: 0)
            }
            Rectangle().fill(ink.color.opacity(0.25)).frame(width: 0.5, height: 34)
            tabButton(.listen, title: "Listen", symbol: "headphones")
            tabButton(.mixes, title: "My mixes", symbol: "books.vertical")
        }
    }

    private func tabButton(_ tab: HomeTab, title: String, symbol: String) -> some View {
        Button {
            showTab(tab)
        } label: {
            VStack(spacing: 1) {
                Image(systemName: symbol).font(.system(size: 20))
                Text(title).font(.system(size: 10, weight: .medium)).lineLimit(1)
            }
            .foregroundStyle(ink.color)
            .frame(width: 56, height: 50)
            .background(tab == .listen ? ink.color.opacity(0.22) : .clear, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(tab == .listen ? .isSelected : [])
        .accessibilityIdentifier("tab.\(tab == .listen ? "listen" : "mixes")")
    }

    private func lastPickButton(_ pick: DockPick) -> some View {
        Button {
            playLastPick(artFrame)
        } label: {
            HStack(spacing: 8) {
                smallArt(pick)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Last time").font(.system(size: 11)).opacity(0.78)
                    Text(pick.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(ink.color)
            .padding(.leading, 8)
            .padding(.trailing, 12)
            .frame(maxWidth: .infinity, minHeight: 50, maxHeight: 50)
            .background(ink.color.opacity(0.1), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Play last time's pick, \(pick.name)")
        .accessibilityIdentifier("lastPick")
    }

    /// The Scene that the session holds: a tap opens its player again, and the button at the end plays or pauses it.
    private func nowPlayingSlot(_ pick: DockPick) -> some View {
        HStack(spacing: 4) {
            Button {
                reopen(artFrame)
            } label: {
                HStack(spacing: 8) {
                    smallArt(pick)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 3) {
                            Image(systemName: "waveform")
                                .symbolEffect(.variableColor.iterative, isActive: isPlaying && !reduceMotion)
                            Text(isPlaying ? "Playing" : "Paused").lineLimit(1)
                        }
                        .font(.system(size: 11))
                        .opacity(0.78)
                        Text(pick.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 8)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Now playing")
            .accessibilityValue(pick.name)
            .accessibilityIdentifier("nowPlaying")
            Button(action: togglePlay) {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 34, height: 34)
                    .background(ink.color.opacity(0.16), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPlaying ? "Pause" : "Play")
            .accessibilityIdentifier("nowPlayingToggle")
            .padding(.trailing, 8)
        }
        .foregroundStyle(ink.color)
        .frame(maxWidth: .infinity, minHeight: 50, maxHeight: 50)
        .background(ink.color.opacity(0.1), in: Capsule())
    }

    /// The pick's Scene art in a small circle. Its frame on the screen is where a player grows from.
    private func smallArt(_ pick: DockPick) -> some View {
        ZStack {
            ListenSky(purpose: pick.purpose, sun: ListenSky.Sun(scene: pick.scene, purpose: pick.purpose))
            ListenLand(scene: pick.scene, purpose: pick.purpose, still: true)
        }
        .frame(width: 393, height: 393)
        // The art shrinks to 34 pt, so it is not flattened into images of its full size first.
        .environment(\.artFlattens, false)
        .scaleEffect(34 / 393)
        .frame(width: 34, height: 34)
        .clipShape(Circle())
        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }, action: { artFrame = $0 })
    }
}
