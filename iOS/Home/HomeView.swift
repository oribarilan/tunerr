import Common
import SwiftUI

/// The screens that Home pushes.
enum HomeRoute: Hashable {
    case allScenes, settings
}

/// Where a player grows from, in screen points: a page's land or a tile, and the Scene name's place, if it shows.
struct PlayerSource {
    /// The height of a page's land at the bottom of the screen.
    static let landHeight = 382.0

    var art: CGRect?
    var title: CGRect?
}

/// Home: the Listen tab with the scene stream, the screens it pushes, and the player over them. The playing Scene
/// lives in `session`, so closing the player keeps it playing.
struct HomeView: View {
    let catalog: SceneCatalog?
    @State private var history: PlayHistory
    @State private var session: ListenSession
    @State private var library: MixLibrary
    @State private var motion: ListenMotion
    @State private var kinds = HomeKinds()
    @State private var transition = PlayerTransition()
    @State private var ticker = FrameTicker()
    @State private var path: [HomeRoute] = []
    @State private var tab = HomeTab.listen
    /// The Scene whose player is open, or is loading to open, and where it grows from.
    @State private var playerScene: String?
    @State private var source = PlayerSource()
    @Environment(\.scenePhase) private var phase
    @Environment(\.colorScheme) private var scheme
    @HomeReduceMotion private var reduceMotion

    init(catalog: SceneCatalog?) {
        self.catalog = catalog
        let history = PlayHistory()
        _history = State(initialValue: history)
        let library = MixLibrary()
        _library = State(initialValue: library)
        _session = State(initialValue: ListenSession(history: history, library: library))
        // Set here, not on appear, so that the first frame already shows this Purpose.
        _motion = State(initialValue: ListenMotion(purpose: ListenStream.firstPurpose(history: history)))
    }

    var body: some View {
        ZStack {
            NavigationStack(path: $path) {
                Group {
                    switch tab {
                    case .listen:
                        ListenView(
                            scenes: catalog?.scenes ?? [], motion: motion, kinds: kinds, library: library,
                            history: history,
                            session: session, open: open,
                            openMix: { open($0, from: $2, purpose: motion.purpose, mix: $1) }, reopen: reopen,
                            route: { path.append($0) }, showTab: { tab = $0 }, playerScene: playerScene,
                            shown: transition.isPresented ? 1 - transition.progress : 1,
                            titleLeftHome: transition.titleLeftHome
                        )
                        .overlay {
                            if catalog == nil { Text("The scenes could not load.").padding() }
                        }
                        .toolbar(.hidden, for: .navigationBar)
                    case .mixes:
                        MyMixesView(scenes: catalog?.scenes ?? [], library: library, history: history) {
                            open($0, from: PlayerSource(), purpose: $2, mix: $1)
                        }
                        .safeAreaInset(edge: .bottom) { MixesTabBar { tab = $0 } }
                    }
                }
                .navigationDestination(for: HomeRoute.self) { route in
                    switch route {
                    case .allScenes:
                        // All scenes has no Purpose: each Scene opens with its saved Purpose, or the first Purpose it fits.
                        AllScenesView(scenes: catalog?.scenes ?? []) { open($0, from: $1, purpose: nil) }
                    case .settings: SettingsView(catalog: catalog)
                    }
                }
            }
            if transition.isPresented, let playerScene, session.sceneID == playerScene, let screen = session.screen {
                PlayerOverlay(
                    screen: screen, title: catalog?.scenes.first { $0.id == playerScene }?.title ?? "",
                    ink: session.skyInk(dark: scheme == .dark),
                    homeInk: HomeInk.home(motion.purpose, dark: scheme == .dark).color, transition: transition,
                    dragZone: session.skyBottom(screenHeight:), wake: session.wake)
            }
        }
        .onAppear {
            transition.requestFrames = { [ticker, transition] in ticker.start { transition.tick($0) } }
        }
        .onChange(of: reduceMotion, initial: true) { transition.reduceMotion = reduceMotion }
        .onChange(of: session.sceneID) { presentIfLoaded() }
        .onChange(of: phase) {
            if phase == .active { session.resume() } else { session.flush() }
        }
        .alert(
            session.failure ?? "",
            isPresented: Binding(get: { session.failure != nil }, set: { if !$0 { session.dismissFailure() } }),
            actions: { Button("OK") { playerScene = nil } })
    }

    /// Opens the player of `scene` from `source` and plays the Scene with Home's Purpose.
    private func open(_ scene: SceneSummary, from source: PlayerSource) {
        open(scene, from: source, purpose: motion.purpose)
    }

    /// Opens the player of `scene` from `source` and plays the Scene, or `mix`, with `purpose`, or with the saved
    /// Purpose when `purpose` is nil.
    private func open(
        _ scene: SceneSummary, from source: PlayerSource, purpose: Purpose?, mix: MixLibrary.Mix? = nil
    ) {
        guard !transition.isPresented else { return }
        playerScene = scene.id
        self.source = source
        presentIfLoaded()
        Task { await session.start(scene, purpose: purpose, mix: mix) }
    }

    /// Opens the player of the session's Scene again from `source`. It does not start the Scene again: a Scene that
    /// plays plays on, and a paused one stays paused.
    private func reopen(from source: PlayerSource) {
        guard let id = session.sceneID, !transition.isPresented else { return }
        playerScene = id
        self.source = source
        presentIfLoaded()
    }

    /// The player grows once its Scene has loaded.
    private func presentIfLoaded() {
        guard let playerScene, session.sceneID == playerScene, !transition.isPresented else { return }
        transition.open(from: source.art, title: source.title)
    }
}
