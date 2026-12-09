import Conductor
import Foundation

/// What sets how fast a Scene's land scrolls: the playing Section's own speed, the user's Speed dial and Sleep. The art
/// views take it as their one input from the sound.
struct LandPace: Equatable, Sendable {
    /// The playing Section's own value of the Speed dial, from 0 to 1. Nil with no playing Section.
    var section: Double?
    /// The user's Speed dial, from 0 to 1.
    var user: Double
    /// In Sleep the land moves at Sleep's slower pace.
    var sleep: Bool

    /// The Section speed at which the land scrolls at the art's own speeds: the Train ride's Cruising.
    static let cruise = 0.55
    /// The id of the dial that the land follows. The art's `scroll` holds only the ridge speeds, so it is named here.
    static let dial = "speed"

    init(section: Double? = nil, user: Double = 0.6, sleep: Bool = false) {
        self.section = section
        self.user = user
        self.sleep = sleep
    }

    /// The pace of `scene` while the Section with the id `section` plays. A Section that does not set the Speed dial
    /// gives the art's own pace.
    init(scene: Scene, section: String, userDials: [String: Double], sleep: Bool = false) {
        let playing = scene.sections.first { $0.id == section }
        self.init(section: playing?.dialTargets[Self.dial], user: userDials[Self.dial] ?? 0.6, sleep: sleep)
    }

    /// How many times its own speeds the land scrolls: 1 while it cruises at the default Speed dial, 0 at a station.
    /// Sleep's pace is part of it, so a change to or from Sleep eases like any other change.
    var factor: Double {
        let awake = section.map { $0 / Self.cruise * (0.4 + user) } ?? 1
        return sleep ? awake * DetailAnimation.sleepPace : awake
    }
}

/// How far the land has scrolled, in seconds at the art's own speeds. The factor eases toward its target as the
/// conductor eases its dials, and the travel integrates the factor, so neither jumps when the target changes.
struct LandTravel: Equatable, Sendable {
    /// The time constant of the ease, the conductor's for dials.
    static let easeSeconds = 12.0

    /// When the latest target was set, in seconds since the reference date, and the travel and the factor then.
    private var time: Double
    private var travel = 0.0
    private var startFactor: Double
    private var target: Double

    init(time: Double = 0, factor: Double = 1) {
        self.time = time
        startFactor = factor
        target = factor
    }

    /// The share of the gap to the target that is left `t` seconds after the latest target was set.
    private func left(at t: Double) -> Double {
        exp(-(t - time) / Self.easeSeconds)
    }

    func factor(at t: Double) -> Double {
        target + (startFactor - target) * left(at: t)
    }

    func distance(at t: Double) -> Double {
        travel + target * (t - time) + (startFactor - target) * Self.easeSeconds * (1 - left(at: t))
    }

    /// Starts the travel again from 0 at `t`, at the factor of that moment, as when the art starts to move again.
    mutating func restart(at t: Double) {
        startFactor = factor(at: t)
        travel = 0
        time = t
    }

    /// Sets a new target at `t`, from the travel and the factor of that moment.
    mutating func aim(at newTarget: Double, time t: Double) {
        travel = distance(at: t)
        startFactor = factor(at: t)
        time = t
        target = newTarget
    }
}

extension DetailClock {
    /// How far a ridge that scrolls at `speed` phone points per second has moved to the left on a screen `width` wide,
    /// within one width. It moves as much faster as the screen is wider, so it takes the same time to loop.
    func ridgeScroll(speed: Double, width: Double, at time: Double) -> Double {
        scroll(speed: speed * width / SceneArtSettings.phone.width, period: width, at: time)
    }

    /// How far a scrolling detail has moved to the left, within one width of its box. It moves `detailScale` times its
    /// speed, as it stands that much larger, so the same number of copies pass each second.
    func detailScroll(of detail: ArtDetail, detailScale: Double, at time: Double) -> Double {
        guard let speed = detail.speed else { return 0 }
        return scroll(speed: speed * detailScale, period: detail.bounds.width * detail.size, at: time)
    }

    /// Which copies of a scrolling detail to draw, one box width apart from its anchor, so that they cover the screen
    /// at any scroll.
    func scrollCopies(of detail: ArtDetail) -> ClosedRange<Int> {
        let period = detail.bounds.width * detail.size
        guard period > 0 else { return 0...0 }
        let anchor = detail.x * width
        return -Int((anchor / period).rounded(.up))...Int(((width - anchor) / period).rounded(.up))
    }

    private func scroll(speed: Double, period: Double, at time: Double) -> Double {
        guard moving, period > 0 else { return 0 }
        let offset = (speed * travel.distance(at: time)).truncatingRemainder(dividingBy: period)
        return offset < 0 ? offset + period : offset
    }
}
