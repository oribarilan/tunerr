import Conductor
import PlayerLayout
import SwiftUI

/// The full-screen player, laid out as P5 Land panel: the sky with the Purpose, the Scene name and the Section, and
/// the panel, the Scene's nearest layer, with the play button on its crest, the user Dials or Tune below it, and the
/// control bar.
/// Every place comes from `PanelLayout`, the same in every Scene.
public struct PlayerScreen: View {
    @Bindable var model: PlayerModel
    private let settings = PlaybackSettings.shared
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.playerTitleHidden) private var titleHidden
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.headEstimate) private var headEstimate
    /// The drag on the panel's top edge, positive downward. Nil while no drag goes on.
    @State private var dragDistance: Double?
    /// With Reduce Motion the panel moves at once and its controls fade in.
    @State private var controlsOpacity = 1.0
    /// The bottom of the Section, from the top of the screen, as the text size sets it. A window stays below it.
    @State private var headBottom: Double?

    private static let spring = Animation.spring(response: 0.5, dampingFraction: 0.85)
    /// The Scene name's font.
    public static let titleFont = Font.system(.largeTitle, design: .serif, weight: .semibold)
    /// The largest text size of the Scene name, the Purpose and the Section.
    public static let headTypeLimit = DynamicTypeSize.accessibility2
    /// The top left of the Scene name, from the top left of the screen.
    public static let titleOrigin = CGPoint(x: PanelLayout.sideMargin, y: PanelLayout.headTop)

    private var look: PlayerLook {
        PlayerLook(sleep: model.purpose == .sleep, scheme: systemScheme)
    }

    public var body: some View {
        let art = SceneArt.of(model.scene.id, purpose: model.purpose, look: look)
        return GeometryReader { safe in
            let width = safe.size.width
            let wordsBottom = headBottom ?? headEstimate?(model.scene.title, width, typeSize)
            let height = safe.size.height + safe.safeAreaInsets.top + safe.safeAreaInsets.bottom
            let lift =
                dragDistance.map {
                    PanelLayout.dragLift(from: model.panel.height, distance: $0, screenHeight: height)
                } ?? PanelLayout.lift(model.panel.height, screenHeight: height)
            let crest = PanelLayout.crestY(screenHeight: height, lift: lift)
            let barTop = height - safe.safeAreaInsets.bottom - PanelLayout.barHeight
            ZStack(alignment: .topLeading) {
                PlayerArt(
                    art: art.with(wordsBottom: wordsBottom), size: CGSize(width: width, height: height), lift: lift,
                    crest: crest,
                    events: model.snapshot.events, playing: model.playing, pace: model.landPace,
                    panelAnimation: panelAnimation)
                head(art)
                    .onGeometryChange(for: Double.self, of: { $0.size.height }, action: { headBottom = $0 })
                panel(art, width: width, crest: crest, barTop: barTop, screenHeight: height)
                    .offset(y: crest)
                    .animation(panelAnimation, value: lift)
                ControlBar(model: model, ink: art.landInk)
                    .frame(width: width - 24, height: PanelLayout.barHeight)
                    .offset(x: 12, y: barTop)
                    .controlsFade(model.panel.isResting, reduceMotion: reduceMotion)
                if settings.showTestPanel {
                    testPanelButton(ink: art.skyInk)
                        .offset(x: width - PanelLayout.sideMargin - PanelLayout.testButtonSize, y: PanelLayout.headTop)
                        .controlsFade(model.panel.isResting, reduceMotion: reduceMotion)
                }
                VStack(spacing: 8) {
                    if let failure = model.failure {
                        toast(failure, action: "Try again", identifier: "retry") { model.retry() }
                    }
                    if let offer = model.undoOffer {
                        toast(offer.message, action: "Undo", actionLabel: offer.actionLabel, identifier: "undo") {
                            model.undo()
                        }
                    }
                }
                .frame(width: width)
                .offset(y: safe.safeAreaInsets.top + 4)
            }
            .frame(width: width, height: height)
            .ignoresSafeArea()
        }
        .environment(\.colorScheme, art.scheme)
        .sheet(isPresented: $model.testPanelOpen) { TestPanel(model: model) }
        .onChange(of: model.panel.height) {
            guard reduceMotion else { return }
            controlsOpacity = 0
            withAnimation(.easeIn(duration: 0.16)) { controlsOpacity = 1 }
        }
        .onChange(of: voiceOver, initial: true) { model.voiceOverRunning = voiceOver }
        .onChange(of: scenePhase) {
            if scenePhase == .active { model.resume() }
        }
    }

    /// The space between the Scene name and the Section.
    public static let headSpacing = 6.0

    /// The panel springs to each height. At rest the controls fade first and then the panel sinks. With Reduce Motion
    /// and while a drag goes on, it moves at once.
    private var panelAnimation: Animation? {
        if reduceMotion || dragDistance != nil { return nil }
        return model.panel.isResting ? Self.spring.delay(0.3) : Self.spring
    }

    private func head(_ art: SceneArt) -> some View {
        VStack(alignment: .leading, spacing: Self.headSpacing) {
            Text(model.scene.title)
                .font(Self.titleFont)
                .opacity(titleHidden ? 0 : 1)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("sceneName")
                .accessibilityAction(named: "Open the test panel") { model.testPanelOpen = true }
                .onLongPressGesture { model.testPanelOpen = true }
                // The test panel button's place stays free, so the name wraps the same with the button or without it.
                .padding(.trailing, PanelLayout.testButtonSize)
                // Above the name and on its leading edge, so the name keeps its place and the label keeps its place
                // for every Purpose.
                .overlay(alignment: .topLeading) {
                    PurposeLabel(model: model)
                        .alignmentGuide(.top) { $0[.bottom] }
                        .hiddenWhileTitleFlies(titleHidden)
                }
            HStack(spacing: 8) {
                Image(systemName: "waveform").accessibilityHidden(true)
                Text(model.snapshot.section)
            }
            .hiddenWhileTitleFlies(titleHidden)
            .font(.callout.weight(.medium))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Section")
            .accessibilityValue(model.snapshot.section)
            .accessibilityIdentifier("section")
        }
        .foregroundStyle(art.skyInk)
        .dynamicTypeSize(...Self.headTypeLimit)
        .padding(.top, PanelLayout.headTop)
        .padding(.horizontal, PanelLayout.sideMargin)
    }

    /// The small button that opens the test panel, shown while Show test panel is on.
    private func testPanelButton(ink: Color) -> some View {
        Button {
            model.testPanelOpen = true
        } label: {
            Image(systemName: "wrench.and.screwdriver")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(ink)
                .frame(width: PanelLayout.testButtonSize, height: PanelLayout.testButtonSize)
                .background(ink.opacity(0.14), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Test panel")
        .accessibilityIdentifier("testPanelButton")
    }

    /// The panel in its own coordinates: the crest is at the top, at y = 0.
    private func panel(
        _ art: SceneArt, width: Double, crest: Double, barTop: Double, screenHeight: Double
    ) -> some View {
        let playCentre = -PanelLayout.playAboveCrest
        let edgeTop = playCentre - PanelLayout.playDiameter / 2 - 6
        let resting = model.panel.isResting
        return ZStack(alignment: .top) {
            Color.clear
                .contentShape(Rectangle())
                .frame(width: width, height: PanelLayout.bodyBelowCrest - edgeTop)
                .offset(y: edgeTop)
                .gesture(edgeDrag)
                .allowsHitTesting(!resting)
                .accessibilityHidden(true)
            panelBody(ink: art.landInk, land: art.land, crest: crest, barTop: barTop)
                .frame(width: width)
                .offset(y: PanelLayout.bodyBelowCrest)
                .opacity(controlsOpacity)
                .controlsFade(resting, reduceMotion: reduceMotion)
            playButton(art)
                .offset(y: playCentre - PanelLayout.playDiameter / 2)
                .opacity(controlsOpacity)
                .controlsFade(resting, reduceMotion: reduceMotion)
        }
        .frame(width: width, height: screenHeight, alignment: .top)
    }

    @ViewBuilder
    private func panelBody(ink: Color, land: Color, crest: Double, barTop: Double) -> some View {
        if model.panel.isTuning {
            TuneView(model: model, ink: ink, land: land)
                .frame(height: max(PanelLayout.dialsHeight, barTop - 6 - crest - PanelLayout.bodyBelowCrest))
                .clipped()
        } else {
            UserDials(model: model, ink: ink)
                .frame(height: PanelLayout.dialsHeight)
        }
    }

    private func playButton(_ art: SceneArt) -> some View {
        Button {
            model.togglePlay()
        } label: {
            Image(systemName: model.playing ? "pause.fill" : "play.fill")
                // The button's label names it. As an element of its own, the symbol sometimes covered the button's
                // centre, so an accessibility touch there found the symbol and not the button.
                .accessibilityHidden(true)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(art.land)
                .frame(width: PanelLayout.playDiameter, height: PanelLayout.playDiameter)
                .background(art.landInk, in: Circle())
                .shadow(color: .black.opacity(0.38), radius: 7, y: 6)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(model.playing ? "Pause" : "Play")
        .accessibilityIdentifier("play")
    }

    /// A drag on the panel's top edge: up opens Tune, down closes it.
    private var edgeDrag: some Gesture {
        // The panel follows the finger, so the drag is measured on the screen, not on the panel.
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .onChanged { dragDistance = $0.translation.height }
            .onEnded { value in
                withAnimation(reduceMotion ? nil : Self.spring) {
                    model.endDrag(distance: value.translation.height, velocity: value.velocity.height)
                    dragDistance = nil
                }
            }
    }

    /// A short message at the top with one action, such as Undo. VoiceOver announces the message when it shows.
    private func toast(
        _ message: String, action: String, actionLabel: String? = nil, identifier: String,
        perform: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 4) {
            Text(message).padding(.leading, 12)
            Button(action, action: perform)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(.white.opacity(0.18), in: Capsule())
                .accessibilityLabel(actionLabel ?? action)
                .accessibilityIdentifier(identifier)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.white)
        .padding(4)
        .background(Color(white: 0.12).opacity(0.75), in: Capsule())
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .task(id: message) { AccessibilityNotification.Announcement(message).post() }
    }
}

extension EnvironmentValues {
    /// Hides the player's Scene name while Home flies its own copy of it into place.
    @Entry public var playerTitleHidden = false
    /// The bottom of the player's Section before SwiftUI measures the head, from the Scene name, the screen's width
    /// and the text size. The app makes it from the platform's fonts, so the window does not move when the measure
    /// comes. Without it the window starts at the Scene file's top.
    @Entry public var headEstimate: (@MainActor @Sendable (String, Double, DynamicTypeSize) -> Double)? = nil
}

extension View {
    /// Hides a line that the flying Scene name passes through: it fades out over `fadeOut` seconds, at once for 0, when
    /// the name starts to fly and fades in after the name lands.
    public func hiddenWhileTitleFlies(_ flying: Bool, fadeOut: Double = 0.1) -> some View {
        opacity(flying ? 0 : 1)
            .animation(
                flying ? (fadeOut > 0 ? .easeOut(duration: fadeOut) : nil) : .easeIn(duration: 0.25), value: flying)
    }

    /// At rest the controls fade and stop taking touches. They fade back in a little after the panel starts to rise.
    func controlsFade(_ resting: Bool, reduceMotion: Bool) -> some View {
        opacity(resting ? 0 : 1)
            .allowsHitTesting(!resting)
            .animation(
                reduceMotion ? .easeInOut(duration: 0.16) : .easeInOut(duration: 0.3).delay(resting ? 0 : 0.2),
                value: resting)
    }
}

extension SceneArt {
    /// The same art with the lowest point of the words over it at `wordsBottom`.
    fileprivate func with(wordsBottom: Double?) -> SceneArt {
        var art = self
        art.wordsBottom = wordsBottom
        return art
    }
}
