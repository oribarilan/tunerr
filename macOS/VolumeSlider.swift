import Common
import SwiftUI

/// The open Scene's overall volume, always under the card, as the Sound slider in Control Center: a quiet speaker at
/// the left end and a loud one at the right. It is the only volume control in the menu, so Tune leaves it out.
struct VolumeSlider: View {
    let playback: ScenePlayback

    var body: some View {
        let volume = playback.overallVolume
        HStack(spacing: 6) {
            Image(systemName: "speaker.fill").frame(width: 18).accessibilityHidden(true)
            Slider(value: Binding(get: { volume }, set: { playback.setOverallVolume($0) }), in: 0...1)
                .controlSize(.small)
                .accessibilityLabel("Volume")
                .accessibilityValue("\(Int((volume * 100).rounded())) percent")
            Image(systemName: "speaker.wave.3.fill").frame(width: 18).accessibilityHidden(true)
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 6)
        .frame(height: 24)
        .help("Volume")
    }
}
