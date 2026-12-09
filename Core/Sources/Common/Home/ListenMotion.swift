import CoreGraphics
import Observation
import SwiftUI

/// How Home's stream moves: the sideways swipe between Purposes and the page of each Purpose's stream. Each value is
/// a spring that a drag can grab, and every frame of the sky, the land and the words comes from these values. The app
/// steps the springs with `tick` once per screen frame while `requestFrames` has asked for frames. The thresholds come
/// from the native spike in `prototypes/horizon-swiftui/`.
@MainActor @Observable
public final class ListenMotion {
    /// A drag locks to one direction once the finger has moved this far.
    public static let directionLock = 8.0
    /// A vertical drag of this many points moves the stream by one page.
    static let pageTravel = 520.0
    /// A vertical release faster than this, in points per second, moves one page.
    static let pageFlick = 300.0
    /// A sideways release past this share of the screen width changes the Purpose.
    public static let purposeShare = 0.3
    /// A swipe this close to the next Purpose looks done, so the Purpose arrives there and does not wait for the
    /// spring's slow last percent.
    static let arrivedEnough = 0.01
    /// A sideways release faster than this, in points per second, changes the Purpose.
    static let purposeFlick = 400.0
    /// A pull down at the top of the stream let go past this many points runs Surprise me.
    public static let pullToSurprise = 96.0

    public private(set) var purpose: Purpose
    /// The Scene ids of each Purpose's shown stream, one for each page. The first streams make the Scene that Home
    /// first shows the anchor.
    public var streams: [Purpose: [String]] = [:] {
        didSet { if anchor == nil { setAnchor(page: page) } }
    }
    /// The Scene that a Purpose change keeps when the new stream has it: the last Scene that a vertical page move,
    /// Surprise me or a kind change moved to. A Purpose change does not change it.
    @ObservationIgnored public private(set) var anchor: String?
    /// The screen width, for the share of a sideways drag.
    public var width = 393.0
    /// With Reduce Motion each move is short and has no overshoot.
    public var reduceMotion = false
    /// False until the listener changes the Purpose for the first time, so the swipe hint shows.
    public private(set) var hasSwiped = false
    /// Asks the app for screen frames. The app calls `tick` on each one until it returns false.
    @ObservationIgnored public var requestFrames: @MainActor () -> Void = {}
    /// Called when a pull down past `pullToSurprise` was let go.
    @ObservationIgnored public var onPullSurprise: @MainActor () -> Void = {}
    /// True while Surprise me moves the stream to its pick. Drags wait until it has opened the pick.
    public private(set) var isSurprising = false

    private var pages: [Purpose: HomeSpring] = [.relax: HomeSpring(), .focus: HomeSpring(), .sleep: HomeSpring()]
    /// From -1 to 1: how far the swipe has gone toward the previous (below 0) or the next Purpose.
    private var sideways = HomeSpring()
    /// From -1 to 1: where the new Purpose's captions slide in from, after a change. 0 at rest.
    private var enter = HomeSpring()
    /// How far the finger has pulled the first page down, in points.
    private var pullSpring = HomeSpring()
    @ObservationIgnored private var sidewaysArrival: (() -> Void)?
    @ObservationIgnored private var pageArrival: (() -> Void)?
    @ObservationIgnored private var grab: Grab?

    private struct Grab {
        enum Axis { case sideways, vertical }
        var axis: Axis?
        var startPage: Double
        var startSwipe: Double
        /// The page that the stream was going to when the drag caught it.
        var heading: Double
        /// True when the drag caught a swipe on its way to a Purpose or still in sight. Such a touch stays sideways.
        var holdsSwipe: Bool
    }

    /// How long after the stream settles Surprise me opens its pick.
    private let arrivalDelay: Duration

    /// Starts on `purpose` at its first page.
    public init(purpose: Purpose = .relax, arrivalDelay: Duration = .milliseconds(160)) {
        self.purpose = purpose
        self.arrivalDelay = arrivalDelay
    }

    // MARK: Derived values

    /// The stream's position in pages for `purpose`: 1.5 is halfway between the second and the third page.
    public func position(of purpose: Purpose) -> Double {
        pages[purpose]!.value
    }

    /// True while a drag has locked to an axis. A press reported then does not start a new touch. Not observed.
    public var isDragLocked: Bool { grab?.axis != nil }

    /// True from the moment the current touch locked to an axis until the next touch begins, so a kind word whose
    /// action runs after the drag ends still sees that this touch was a drag. Not observed.
    @ObservationIgnored public private(set) var touchLocked = false

    /// The current Purpose's stream position.
    public var position: Double { position(of: purpose) }

    /// The page nearest to the stream's position.
    public var page: Int { page(of: purpose) }

    public func page(of purpose: Purpose) -> Int {
        Int(min(max(position(of: purpose).rounded(), 0), Double(lastPage(purpose))))
    }

    /// Whether `page` of the current Purpose is on screen: it is less than one page from the stream's position. While
    /// the stream swings past the page it moves to, the pages beyond that page stay off screen.
    public func shows(page: Int) -> Bool {
        abs(Double(page) - pages[purpose]!.shownValue) < 0.999
    }

    /// How far the swipe has gone, from -1 (the previous Purpose) to 1 (the next one).
    public var swipe: Double { sideways.value }

    /// Whether the swipe goes toward the next Purpose.
    public var forward: Bool { swipe >= 0 }

    /// The Purpose the swipe goes toward.
    public var neighbor: Purpose { ListenStream.purpose(forward ? 1 : -1, after: purpose) }

    /// From 0 to 1: how far the sky has blended toward the neighbour's.
    public var blend: Double { min(1, abs(swipe)) }

    /// Where the captions of a new Purpose slide in from, from -1 to 1. 0 at rest.
    public var entering: Double { enter.value }

    /// How far the finger has pulled the first page down, in points. Let go past `pullToSurprise`, it runs Surprise me.
    public var pull: Double { pullSpring.value }

    /// How far the art moves for the pull: less and less as the pull grows.
    public var pullShown: Double { Self.rubber(pull) }

    /// Where the word of `purpose` stands, in word places from the middle: 0 is the current Purpose, 1 the next one
    /// to the right, -1 the previous one to the left. The places wrap and move with the swipe.
    public func wordPlace(of purpose: Purpose) -> Double {
        Self.wordPlace(of: purpose, around: self.purpose, swipe: swipe)
    }

    /// The word place of `purpose` while `center` is the current Purpose and the swipe has gone `swipe`.
    public static func wordPlace(of purpose: Purpose, around center: Purpose, swipe: Double = 0) -> Double {
        let steps = Double(ListenStream.purposes.firstIndex(of: purpose)!)
        let current = Double(ListenStream.purposes.firstIndex(of: center)!)
        return fmod(fmod(steps - current - swipe, 3) + 4.5, 3) - 1.5
    }

    private func lastPage(_ purpose: Purpose) -> Int {
        max(0, (streams[purpose]?.count ?? 1) - 1)
    }

    /// The page that the current stream goes to, or where it rests. A spring at rest can keep an old target, as after
    /// a pull that ran no Surprise me.
    private var heading: Double {
        pages[purpose]!.moving ? pages[purpose]!.target : pages[purpose]!.value
    }

    /// Makes `scene` the anchor, as a kind tap does with the Scene that its change lands on, before the fade ends.
    public func setAnchor(scene: String) {
        anchor = scene
    }

    /// Makes the Scene on `page` of the current Purpose the anchor. A page with no Scene keeps the anchor.
    private func setAnchor(page: Int) {
        let stream = streams[purpose] ?? []
        if stream.indices.contains(page) { anchor = stream[page] }
    }

    /// A swipe starts: a stream that a drag caught in flight goes on to its page, `caught`. Both neighbours move
    /// at once to the page that the swipe lands on, so the neighbour's art is right for the whole drag. Both move,
    /// because a drag can turn back. The page that the current stream goes to does not change during the swipe, so a
    /// second call gives the same pages. The one exception is a kind change whose fade ends during the swipe.
    private func beginSwipe(caught: Double? = nil) {
        if let caught {
            let landing = Double(min(max(Int(caught.rounded()), 0), lastPage(purpose)))
            if pages[purpose]!.value != landing {
                animate(purpose, to: landing, spring: Spring(response: 0.48, dampingRatio: 0.88))
            }
        }
        // A pull that the drag caught on its way back finishes, so its indicator and the raised land go.
        if pull != 0 {
            pullSpring.animate(to: 0, spring: motionSpring(Spring(response: 0.4, dampingRatio: 0.9)))
            requestFrames()
        }
        let current = min(max(Int(heading.rounded()), 0), lastPage(purpose))
        for step in [-1, 1] {
            let neighbor = ListenStream.purpose(step, after: purpose)
            let page = ListenStream.swipePage(anchor: anchor, from: current, in: streams[neighbor] ?? [])
            pages[neighbor]!.set(Double(page))
        }
    }

    // MARK: Actions

    /// Changes the Purpose one step: 1 to the next, -1 to the previous. `velocity` is the swipe's speed in screen
    /// widths per second. The new Purpose shows the anchor's page, or the same index, and the anchor stays.
    public func stepPurpose(_ direction: Int, velocity: Double? = nil) {
        guard direction != 0 else { return }
        hasSwiped = true
        beginSwipe()
        animateSideways(to: Double(direction), spring: Spring(response: 0.55, dampingRatio: 0.9), velocity: velocity) {
            [weak self] in
            self?.arrive(direction)
        }
    }

    /// The swipe reached the next Purpose: it becomes the current one, and its captions slide in. A Surprise me that
    /// still moves the old Purpose's stream ends without opening its pick.
    private func arrive(_ direction: Int) {
        isSurprising = false
        pageArrival = nil
        purpose = ListenStream.purpose(direction, after: purpose)
        sideways.set(0)
        enter.set(Double(direction))
        enter.animate(to: 0, spring: motionSpring(Spring(response: 0.5, dampingRatio: 0.9)))
        requestFrames()
    }

    /// Surprise me: the stream springs to `page`, the pick, and `arrive` opens it a moment after it settles. The pick
    /// becomes the anchor. During a swipe it does nothing, as the pick would come from the stream that leaves.
    public func surprise(to page: Int, then arrive: @escaping @MainActor () -> Void) {
        guard !isSurprising, swipe == 0 else { return }
        isSurprising = true
        let target = Double(min(max(page, 0), lastPage(purpose)))
        setAnchor(page: Int(target))
        let here = Double(self.page)
        // The stream always moves, even to the page it shows: a short bounce when the pick is the page in view.
        let speed = target == here ? (here > 0 ? -9.0 : 9.0) : (target - here) * 3
        pageArrival = { [weak self, arrivalDelay] in
            let open = { @MainActor in
                self?.isSurprising = false
                arrive()
            }
            // A zero delay opens at once, so tests need not wait on the main actor.
            guard arrivalDelay > .zero else { return open() }
            Task { @MainActor in
                try? await Task.sleep(for: arrivalDelay)
                open()
            }
        }
        animate(purpose, to: target, spring: Spring(response: 0.9, dampingRatio: 0.62), velocity: speed)
    }

    /// Puts the stream of `purpose` (the current Purpose by default) at `page` at once, with no spring, as after a
    /// kind change. A live vertical drag goes on from the new page. While Surprise me moves the stream, the stream
    /// stays, so its pick arrives and opens. A page of the current Purpose becomes the anchor.
    public func place(page: Int, of purpose: Purpose? = nil) {
        let purpose = purpose ?? self.purpose
        let target = Double(min(max(page, 0), lastPage(purpose)))
        if purpose == self.purpose {
            guard !isSurprising else { return }
            if grab != nil { grab!.startPage += target - pages[purpose]!.value }
            setAnchor(page: Int(target))
        }
        pages[purpose]!.set(target)
    }

    /// A finger went down on Home: the next touch has not locked to an axis yet.
    public func touchBegan() {
        // A press that arrives during a locked drag belongs to that drag: a finger slid off a word and back, or a
        // fast flick's press came after the lock.
        guard !isDragLocked else { return }
        touchLocked = false
    }

    /// Moves the stream to `page` with a spring, as for VoiceOver's scroll. The page becomes the anchor.
    public func show(page: Int) {
        let target = Double(min(max(page, 0), lastPage(purpose)))
        setAnchor(page: Int(target))
        animate(purpose, to: target, spring: Spring(response: 0.48, dampingRatio: 0.88))
    }

    // MARK: Drag

    /// The finger moved: `translation` is in points from where it went down.
    public func dragChanged(_ translation: CGSize) {
        guard !isSurprising else { return }
        if grab == nil {
            let heading = heading
            let holdsSwipe = sideways.target != 0 || abs(swipe) >= Self.arrivedEnough
            pages[purpose]!.grab()
            pullSpring.grab()
            sideways.grab()
            sidewaysArrival = nil
            grab = Grab(startPage: position, startSwipe: swipe, heading: heading, holdsSwipe: holdsSwipe)
        }
        guard var grab else { return }
        if grab.axis == nil, hypot(translation.width, translation.height) >= Self.directionLock {
            // A swipe caught in flight goes on, as a vertical move would scroll a stream that is out of sight. The last
            // of a spring back ends, so the scroll moves the stream in view.
            let goesSideways = grab.holdsSwipe || abs(translation.width) > abs(translation.height)
            grab.axis = goesSideways ? .sideways : .vertical
            self.grab = grab
            touchLocked = true
            if goesSideways { beginSwipe(caught: grab.heading) } else { sideways.set(0) }
        }
        switch grab.axis {
        case .sideways:
            sideways.value = min(max(grab.startSwipe - translation.width / width, -1), 1)
        case .vertical:
            let last = Double(lastPage(purpose))
            var page = grab.startPage - translation.height / Self.pageTravel
            // Down past the first page the stream stays and the pull grows.
            pullSpring.value = page < 0 ? -page * Self.pageTravel : 0
            if page < 0 {
                page = 0
            } else if page > last {
                page = last + Self.rubber((page - last) * Self.pageTravel) / Self.pageTravel
            }
            pages[purpose]!.value = page
        case nil:
            break
        }
    }

    /// The finger lifted, with `velocity` in points per second.
    public func dragEnded(_ translation: CGSize, velocity: CGSize) {
        guard let grab else { return }
        self.grab = nil
        switch grab.axis {
        case .sideways:
            endSwipe(velocity: velocity.width)
        case .vertical:
            let pulled = pull > Self.pullToSurprise
            pullSpring.animate(to: 0, spring: motionSpring(Spring(response: 0.4, dampingRatio: 0.9)))
            requestFrames()
            if pulled {
                // The stream rests on its first page. Surprise me, if it runs, makes its pick the anchor.
                setAnchor(page: 0)
                onPullSurprise()
                return
            }
            let speed = -velocity.height / Self.pageTravel
            let base = grab.startPage.rounded()
            var target = abs(velocity.height) > Self.pageFlick ? base + (speed > 0 ? 1 : -1) : position.rounded()
            target = min(max(target, base - 1), base + 1)
            target = min(max(target, 0), Double(lastPage(purpose)))
            setAnchor(page: Int(target))
            animate(purpose, to: target, spring: Spring(response: 0.48, dampingRatio: 0.88), velocity: speed)
        case nil:
            // A drag under the lock distance leaves a swipe that was caught in flight halfway, so finish it.
            if swipe != 0 { endSwipe(velocity: 0) }
        }
    }

    /// Past 30% of the width, or with a flick in the swipe's direction, the Purpose changes; otherwise it springs back.
    private func endSwipe(velocity: Double) {
        let sign = { (x: Double) -> Int in x > 0 ? 1 : x < 0 ? -1 : 0 }
        let flick = abs(velocity) > Self.purposeFlick && sign(-velocity) == sign(swipe != 0 ? swipe : -velocity)
        if abs(swipe) > Self.purposeShare || flick {
            stepPurpose(flick ? sign(-velocity) : sign(swipe), velocity: -velocity / width)
        } else {
            animateSideways(to: 0, spring: Spring(response: 0.4, dampingRatio: 0.86), velocity: -velocity / width)
        }
    }

    /// A pull past either end of the stream moves less and less, up to 0.55 of a screen.
    static func rubber(_ distance: Double, dimension: Double = 852) -> Double {
        distance * dimension * 0.55 / (dimension + 0.55 * abs(distance))
    }

    // MARK: Frames

    /// Moves every spring on by `seconds`. Returns false when all of them are at rest.
    @discardableResult
    public func tick(_ seconds: Double) -> Bool {
        var moving = false
        for purpose in ListenStream.purposes where pages[purpose]!.moving {
            if pages[purpose]!.step(seconds), purpose == self.purpose {
                let arrival = pageArrival
                pageArrival = nil
                arrival?()
            }
            moving = moving || pages[purpose]!.moving
        }
        _ = enter.step(seconds)
        _ = pullSpring.step(seconds)
        moving = moving || pullSpring.moving
        let rested = sideways.step(seconds)
        if rested || (sidewaysArrival != nil && abs(sideways.value - sideways.target) < Self.arrivedEnough) {
            let arrival = sidewaysArrival
            sidewaysArrival = nil
            arrival?()
        }
        return moving || enter.moving || sideways.moving
    }

    /// With Reduce Motion each move is a short spring with no overshoot.
    private func motionSpring(_ spring: Spring) -> Spring {
        reduceMotion ? Spring(response: 0.3, dampingRatio: 1) : spring
    }

    private func animate(_ purpose: Purpose, to target: Double, spring: Spring, velocity: Double? = nil) {
        pages[purpose]!.animate(to: target, spring: motionSpring(spring), velocity: reduceMotion ? 0 : velocity)
        requestFrames()
    }

    private func animateSideways(
        to target: Double, spring: Spring, velocity: Double? = nil, then arrival: (() -> Void)? = nil
    ) {
        sideways.animate(to: target, spring: motionSpring(spring), velocity: reduceMotion ? 0 : velocity)
        sidewaysArrival = arrival
        requestFrames()
    }
}
