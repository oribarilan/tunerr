import Common
import SwiftUI

/// The Listen tab: one full-screen page per Scene that fits the Purpose, in a vertical stream over the Purpose sky.
/// Every frame comes from `motion`. The layout follows M2 Paper glow in `showcases/tunerr-horizon-finalists.html`.
struct ListenView: View {
    let scenes: [SceneSummary]
    let motion: ListenMotion
    /// The kind that each Purpose shows.
    let kinds: HomeKinds
    let library: MixLibrary
    let history: PlayHistory
    /// The Scene that plays, or is paused, while the player is closed: the bottom row shows it.
    let session: ListenSession
    let open: (SceneSummary, PlayerSource) -> Void
    let openMix: (SceneSummary, MixLibrary.Mix, PlayerSource) -> Void
    /// Opens the session's player again from a source on the screen, with no new start.
    let reopen: (PlayerSource) -> Void
    let route: (HomeRoute) -> Void
    let showTab: (HomeTab) -> Void
    /// The Scene whose player is open or opening: its caption hides its name while the name flies.
    var playerScene: String?
    /// From 1 with no player to 0 with the player open: the captions and buttons fade as the player grows.
    var shown = 1.0
    /// Whether the player's flying copy of the Scene name has left the caption's place.
    var titleLeftHome = false
    @HomeReduceMotion private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var ticker = FrameTicker()
    @State private var titles = ScreenFrames()
    @State private var size = CGSize.zero
    /// From 1 to 0 and back: the pages and the captions fade out and in for a kind change.
    @State private var kindFade = 1.0
    /// The kind that the running kind change shows at its swap, for the Purpose it started in. The latest tap wins.
    @State private var pendingKind: (purpose: Purpose, kind: SceneKind?)?

    var body: some View {
        // The outer reader keeps the safe area, so it knows the insets; the inner one fills the screen.
        GeometryReader { safe in
            let insets = safe.safeAreaInsets
            GeometryReader { geometry in
                stage(size: geometry.size, insets: insets)
                    .onChange(of: geometry.size, initial: true) {
                        size = geometry.size
                        motion.width = max(1, geometry.size.width)
                    }
            }
            .ignoresSafeArea()
        }
        .onAppear {
            motion.requestFrames = { [ticker, motion] in ticker.start { motion.tick($0) } }
            motion.onPullSurprise = surprise
            countPages()
        }
        .onChange(of: scenes.count) { countPages() }
        .onChange(of: reduceMotion, initial: true) { motion.reduceMotion = reduceMotion }
    }

    private func stage(size: CGSize, insets: EdgeInsets) -> some View {
        let current = shown(motion.purpose)
        let stream = current.scenes
        let ink = HomeInk.home(motion.purpose, toward: motion.neighbor, blend: motion.blend, dark: scheme == .dark)
        let kindRowY = ListenLayout.kindRowMiddle(topInset: insets.top)
        return ZStack(alignment: .topLeading) {
            ListenSky(
                purpose: motion.purpose, toward: motion.neighbor, blend: motion.blend, forward: motion.forward,
                reduceMotion: reduceMotion, kindRowY: kindRowY,
                sun: ListenSky.Sun(
                    scenes: stream.map(\.id), position: motion.position, purpose: motion.purpose, kindRowY: kindRowY,
                    screenHeight: size.height),
                towardSun: ListenSky.Sun(
                    scenes: shown(motion.neighbor).scenes.map(\.id), position: Double(motion.page(of: motion.neighbor)),
                    purpose: motion.neighbor, kindRowY: kindRowY, screenHeight: size.height))
            lands(stream, kindRowY: kindRowY)
                .opacity(kindFade)
            neighborLand(kindRowY: kindRowY)
            ListenGrain()
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { openPage(stream) }
                .accessibilityHidden(true)
            Group {
                captions(stream, size: size, ink: ink)
                    .opacity(kindFade)
                PurposeWords(motion: motion, ink: ink, width: size.width, reduceMotion: reduceMotion)
                    .padding(.top, insets.top + ListenLayout.purposeWordsTop)
                // Above the Purpose words, so the few points where their hit areas meet go to the row.
                KindRow(
                    purpose: motion.purpose, kinds: current.kinds, chosen: litKind(current), ink: ink,
                    touchBegan: motion.touchBegan, choose: chooseKind
                )
                .opacity(ListenLayout.kindRowOpacity(swipe: motion.swipe, entering: motion.entering))
                .position(x: size.width / 2, y: kindRowY)
                if motion.pull > 0.5 {
                    PullIndicator(pull: motion.pull, ink: ink)
                        .position(
                            x: size.width / 2,
                            y: insets.top + ListenLayout.pullIndicatorY + motion.pullShown * 0.35)
                }
                topButtons(ink: ink)
                    .padding(.top, insets.top + 2)
                    .padding(.trailing, 16)
                    .frame(width: size.width, alignment: .trailing)
                HomeDock(
                    ink: ink, lastPick: lastPick, nowPlaying: nowPlaying, isPlaying: session.isPlaying,
                    width: size.width, surprise: surprise, playLastPick: playLastPick,
                    reopen: { reopen(PlayerSource(art: $0, title: nil)) }, togglePlay: session.togglePlay,
                    showTab: showTab
                )
                .padding(.leading, 12)
                .offset(y: size.height - 22 - 66)
            }
            .opacity(shown)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
        .contentShape(Rectangle())
        .simultaneousGesture(drag)
    }

    /// The pages that show: the current one and, while the stream moves, the next one. A page that leaves upward fades;
    /// a page with a wall stacks and fades as `ListenLayout.pageLook` says. During a sideways swipe they fade out in the
    /// second half as the next Purpose's page fades in.
    private func lands(_ stream: [SceneSummary], kindRowY: Double) -> some View {
        ZStack {
            ForEach(Array(stream.enumerated()), id: \.element.id) { index, scene in
                let offset = Double(index) - motion.position
                if motion.shows(page: index) {
                    let look = ListenLayout.pageLook(
                        offset: offset, wall: ListenLand.wall(scene.id),
                        aboveWall: index > 0 ? ListenLand.wall(stream[index - 1].id) : .none, reduceMotion: reduceMotion
                    )
                    ListenLand(
                        scene: scene.id, purpose: motion.purpose,
                        rise: ListenLayout.landRise(offset: offset, pull: motion.pullShown, reduceMotion: reduceMotion),
                        kindRowY: kindRowY
                    )
                    .opacity(look.opacity)
                    .zIndex(look.onTop ? 1 : 0)
                }
            }
        }
        .opacity(1 - max(0, (motion.blend - 0.4) / 0.6))
    }

    /// The page of the Purpose that a sideways swipe goes toward, in that Purpose's colours.
    @ViewBuilder
    private func neighborLand(kindRowY: Double) -> some View {
        if motion.blend > 0.001 {
            let purpose = motion.neighbor
            let stream = shown(purpose).scenes
            if stream.indices.contains(motion.page(of: purpose)) {
                ListenLand(scene: stream[motion.page(of: purpose)].id, purpose: purpose, kindRowY: kindRowY)
                    .opacity(min(1, motion.blend / 0.6))
            }
        }
    }

    private func captions(_ stream: [SceneSummary], size: CGSize, ink: HomeInk) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(stream.enumerated()), id: \.element.id) { index, scene in
                let offset = Double(index) - motion.position
                let shift = ListenLayout.captionShift(
                    offset: offset, swipe: motion.swipe, entering: motion.entering, pull: motion.pullShown,
                    reduceMotion: reduceMotion)
                if motion.shows(page: index) {
                    PageCaption(
                        scene: scene, index: index, count: stream.count,
                        mixes: library.mixes(of: scene.id).map(\.name), ink: ink, hint: hint(for: scene),
                        titleHidden: playerScene == scene.id && titleLeftHome
                    ) { [titles] in titles.frames[scene.id] = $0 }
                    .frame(width: max(0, size.width - 54), alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture { openPage(stream) }
                    .accessibilityAction { play(scene) }
                    .accessibilityAction(named: "Next scene") { motion.show(page: index + 1) }
                    .accessibilityAction(named: "Previous scene") { motion.show(page: index - 1) }
                    .offset(x: 24 + shift.width, y: size.height - 424 + shift.height)
                    .opacity(
                        ListenLayout.captionOpacity(
                            offset: offset, swipe: motion.swipe, entering: motion.entering, reduceMotion: reduceMotion))
                }
            }
        }
    }

    private func topButtons(ink: HomeInk) -> some View {
        HStack(spacing: 8) {
            GlassIconButton(symbol: "square.grid.2x2", label: "All scenes", ink: ink.color) { route(.allScenes) }
                .accessibilityIdentifier("allScenes")
            GlassIconButton(symbol: "gearshape", label: "Settings", ink: ink.color) { route(.settings) }
                .accessibilityIdentifier("settings")
        }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: ListenMotion.directionLock, coordinateSpace: .global)
            .onChanged { motion.dragChanged($0.translation) }
            .onEnded { motion.dragEnded($0.translation, velocity: $0.velocity) }
    }

    private func openPage(_ stream: [SceneSummary]) {
        guard stream.indices.contains(motion.page) else { return }
        play(stream[motion.page])
    }

    /// Opens a page's player. The session's Scene opens again as it is, playing or paused; any other Scene starts.
    private func play(_ scene: SceneSummary) {
        if isSessionPage(scene) {
            reopen(source(of: scene))
        } else {
            open(scene, source(of: scene))
        }
    }

    /// The page of the Scene that plays or is paused, in the Purpose it plays with. In another Purpose its page is a
    /// plain page, and a tap moves the Scene to that Purpose.
    private func isSessionPage(_ scene: SceneSummary) -> Bool {
        scene.id == session.sceneID && session.purpose == motion.purpose
    }

    private func hint(for scene: SceneSummary) -> PageCaption.Hint {
        guard isSessionPage(scene) else { return .play }
        return session.isPlaying ? .playing : .paused
    }

    /// A page's player grows from the page's land and takes the name from its caption.
    private func source(of scene: SceneSummary) -> PlayerSource {
        let land = PlayerSource.landHeight
        return PlayerSource(
            art: CGRect(x: 0, y: size.height - land, width: size.width, height: land), title: titles.frames[scene.id])
    }

    /// Gives the motion the Scene ids of each shown stream, for the page counts and the Scene a swipe keeps.
    private func countPages() {
        motion.streams = Dictionary(
            uniqueKeysWithValues: ListenStream.purposes.map { ($0, shown($0).scenes.map(\.id)) })
    }

    /// The stream of `purpose` as Home shows it: its kinds, its shown kind (the saved kind while the stream has a
    /// Scene of it, else All) and the Scenes of that kind.
    private func shown(_ purpose: Purpose) -> ListenStream.Shown {
        ListenStream.shown(for: purpose, saved: kinds.kind(for: purpose), in: scenes)
    }

    /// The lit word of the current Purpose's row: the latest tap during a kind change, else the shown kind.
    private func litKind(_ current: ListenStream.Shown) -> SceneKind? {
        guard let pendingKind, pendingKind.purpose == motion.purpose else { return current.kind }
        return pendingKind.kind
    }

    /// A tap on a kind word: the pages and the captions fade out, the stream changes, and they fade in. A tap during
    /// a swipe or Surprise me does nothing, and so does a touch that locked to an axis, so a short drag that starts on
    /// a word is no tap. VoiceOver's activation has no touch on the stage, so `byTouch` is false for it.
    private func chooseKind(_ kind: SceneKind?, byTouch: Bool) {
        guard !(byTouch && motion.touchLocked), motion.swipe == 0, !motion.isSurprising else { return }
        let fading = pendingKind != nil
        // The anchor moves now, so a swipe that starts during the fade maps from the Scene that the change lands on.
        if let scene = landing(of: kind, in: motion.purpose) { motion.setAnchor(scene: scene) }
        pendingKind = (motion.purpose, kind)
        guard !fading else { return }
        withAnimation(.easeIn(duration: 0.11)) {
            kindFade = 0
        } completion: {
            swapKind()
        }
    }

    /// The middle of a kind change: saves the kind, counts the pages again and shows the same Scene if the new stream
    /// has it, else its first page. Then VoiceOver says the kind, the count and the Scene.
    private func swapKind() {
        guard let (purpose, kind) = pendingKind else { return }
        pendingKind = nil
        let scene = landing(of: kind, in: purpose)
        kinds.set(kind, for: purpose)
        countPages()
        let after = shown(purpose)
        // `place` keeps a drag or a Surprise me that began during the fade going.
        motion.place(page: ListenStream.page(of: scene, in: after.scenes), of: purpose)
        withAnimation(.easeOut(duration: 0.22)) { kindFade = 1 }
        guard after.scenes.indices.contains(motion.page(of: purpose)) else { return }
        AccessibilityNotification.Announcement(
            HomeKinds.announcement(
                kind: after.kind, count: after.scenes.count, scene: after.scenes[motion.page(of: purpose)].title)
        ).post()
    }

    /// The Scene that a change to `kind` in `purpose` lands on: the Scene that shows if the new stream has it, else the
    /// new stream's first Scene. Nil for an empty stream.
    private func landing(of kind: SceneKind?, in purpose: Purpose) -> String? {
        let before = shown(purpose).scenes
        let scene = before.indices.contains(motion.page(of: purpose)) ? before[motion.page(of: purpose)].id : nil
        let after = ListenStream.shown(for: purpose, saved: kind, in: scenes).scenes
        return after.isEmpty ? nil : after[ListenStream.page(of: scene, in: after)].id
    }

    /// The latest session with the current Purpose, while its Scene still fits the Purpose, whatever its kind.
    private var lastPick: DockPick? {
        guard let entry = history.lastPick(for: motion.purpose),
            let scene = ListenStream.scenes(for: motion.purpose, in: scenes).first(where: { $0.id == entry.sceneID })
        else { return nil }
        return DockPick(
            scene: scene.id, purpose: motion.purpose,
            name: library.mixes.first { $0.id == entry.mixID }?.name ?? scene.title)
    }

    /// The Scene that the session holds, in its own Purpose. Nil before the first Scene starts.
    private var nowPlaying: DockPick? {
        guard let scene = session.sceneID, let purpose = session.purpose, let name = session.name else { return nil }
        return DockPick(scene: scene, purpose: purpose, name: name)
    }

    /// Surprise me: the stream springs to a Scene of the Purpose's shown kind that played least, then opens it.
    /// It waits for a kind change to finish, so it picks from the new stream.
    private func surprise() {
        guard pendingKind == nil else { return }
        let stream = shown(motion.purpose).scenes
        guard let pick = history.surprise(from: stream), let page = stream.firstIndex(where: { $0.id == pick.id })
        else { return }
        motion.surprise(to: page) { open(pick, source(of: pick)) }
    }

    /// Plays the last pick at once, with its player growing from the pick's small art.
    private func playLastPick(from art: CGRect) {
        guard let pick = lastPick, let scene = scenes.first(where: { $0.id == pick.scene }) else { return }
        let source = PlayerSource(art: art, title: nil)
        if let mix = library.mix(history.lastPick(for: motion.purpose)?.mixID) {
            openMix(scene, mix, source)
        } else {
            open(scene, source)
        }
    }
}

/// Where views stand on the screen, by Scene id. The views write it as they lay out; it is read only when a
/// player opens, so it is not observed.
@MainActor
final class ScreenFrames {
    var frames: [String: CGRect] = [:]
}

/// A round glass button with one symbol, for the buttons on the sky.
struct GlassIconButton: View {
    let symbol: String
    let label: String
    let ink: Color
    var size = 40.0
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.45, weight: .medium))
                .foregroundStyle(ink)
                .frame(width: size, height: size)
                .glassEffect(.regular, in: Circle())
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
