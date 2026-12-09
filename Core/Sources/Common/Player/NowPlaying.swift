import MediaPlayer
import SwiftUI

/// What the lock screen, Control Center and headphones can do to the open Scene.
@MainActor
protocol RemoteControlTarget: AnyObject {
    func play()
    func pause()
    func togglePlay()
}

enum RemoteCommand: Sendable {
    case play, pause, togglePlayPause
}

/// Shows the open Scene on the lock screen and in Control Center, and passes their play and pause, and the
/// headphones', to the player. Only one Scene is open at a time, so the app has one.
@MainActor
final class NowPlaying {
    static let shared = NowPlaying()
    static let artist = "Tunerr"
    nonisolated static let artSize = CGSize(width: 600, height: 600)

    /// The open Scene's player. Nil when no Scene is open: then the commands do nothing.
    weak var target: (any RemoteControlTarget)?
    private var scene: (title: String, artwork: MPMediaItemArtwork?)?
    private var commandTargets: [(command: MPRemoteCommand, target: Any)] = []
    private var watch: Task<Void, Never>?
    /// From the open Scene's first play: the commands are registered and the lock screen shows the Scene.
    private(set) var published = false

    /// Takes the Scene's art in `look` and follows the player's play and pause. The lock screen shows the Scene from
    /// its first play, so that opening a Scene leaves the play and pause keys with another app.
    func attach(_ model: PlayerModel, look: PlayerLook) {
        reset()
        target = model
        scene = (model.scene.title, Self.artwork(of: SceneArt.of(model.scene.id, purpose: model.purpose, look: look)))
        watch = Task { [weak self, weak model] in
            for await playing in Observations({ model?.playing ?? false }) {
                self?.update(playing: playing)
            }
        }
    }

    /// The listener left the Scene: the commands go and the lock screen shows nothing.
    func release(_ model: any RemoteControlTarget) {
        guard target === model else { return }
        reset()
    }

    private func reset() {
        target = nil
        scene = nil
        watch?.cancel()
        watch = nil
        for (command, target) in commandTargets {
            command.removeTarget(target)
            command.isEnabled = false
        }
        commandTargets = []
        guard published else { return }
        published = false
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
    }

    /// Play and pause go through the same calls as the play button, so they fade.
    func handle(_ command: RemoteCommand) -> MPRemoteCommandHandlerStatus {
        guard let target else { return .noActionableNowPlayingItem }
        switch command {
        case .play: target.play()
        case .pause: target.pause()
        case .togglePlayPause: target.togglePlay()
        }
        return .success
    }

    /// The fields the lock screen shows. A Scene has no end, so it shows as a live stream with no scrubber.
    static func info(title: String, artwork: MPMediaItemArtwork?, playing: Bool) -> [String: Any] {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: artist,
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0,
        ]
        info[MPMediaItemPropertyArtwork] = artwork
        return info
    }

    private func update(playing: Bool) {
        guard let scene, playing || published else { return }
        if !published {
            published = true
            register()
        }
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = Self.info(title: scene.title, artwork: scene.artwork, playing: playing)
        center.playbackState = playing ? .playing : .paused
    }

    /// Only play, pause and toggle. Skip, seek, next and previous make no sense for a Scene.
    private func register() {
        let center = MPRemoteCommandCenter.shared()
        let unused = [
            center.nextTrackCommand, center.previousTrackCommand, center.skipForwardCommand,
            center.skipBackwardCommand, center.seekForwardCommand, center.seekBackwardCommand,
            center.changePlaybackPositionCommand,
        ]
        for command in unused { command.isEnabled = false }
        let used: [(MPRemoteCommand, RemoteCommand)] = [
            (center.playCommand, .play), (center.pauseCommand, .pause),
            (center.togglePlayPauseCommand, .togglePlayPause),
        ]
        for (command, action) in used {
            command.isEnabled = true
            commandTargets.append((command, command.addTarget(handler: handler(for: action))))
        }
    }

    /// Built outside the main actor, so that Swift does not check for the main thread when the handler starts.
    private nonisolated func handler(
        for action: RemoteCommand
    ) -> (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus {
        { [weak self] _ in self?.handleOnAnyThread(action) ?? .noActionableNowPlayingItem }
    }

    /// The command center may call a handler on any thread. The command runs on the main thread and its status goes
    /// back to the command center.
    nonisolated func handleOnAnyThread(_ command: RemoteCommand) -> MPRemoteCommandHandlerStatus {
        guard Thread.isMainThread else { return DispatchQueue.main.sync { handleOnAnyThread(command) } }
        return MainActor.assumeIsolated { handle(command) }
    }

    /// Renders one still frame of the Scene's art, for the lock screen: a square of the phone's art, from the low
    /// sky to the near land.
    static func artwork(of art: SceneArt) -> MPMediaItemArtwork? {
        let phone = SceneArtSettings.phone
        let renderer = ImageRenderer(
            content: PaperArtView(art: art)
                .frame(width: phone.width, height: phone.height)
                .offset(y: phone.width + 40 - phone.height)
                .frame(width: phone.width, height: phone.width, alignment: .top)
                .clipped())
        renderer.scale = artSize.width / phone.width
        guard let image = renderer.cgImage else { return nil }
        return artwork(image)
    }

    /// Nonisolated, because the system asks for the image off the main thread.
    private nonisolated static func artwork(_ image: CGImage) -> MPMediaItemArtwork {
        #if os(iOS)
            let picture = UIImage(cgImage: image)
        #else
            let picture = NSImage(cgImage: image, size: artSize)
        #endif
        return MPMediaItemArtwork(boundsSize: artSize) { _ in picture }
    }
}
