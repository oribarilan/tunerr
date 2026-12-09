import Foundation

/// How a detail stands at one moment: a turn and a stretch about its anchor, a shift, its opacity and the strength of
/// its glow. A rain or spark field also has a scroll phase through its box.
struct DetailPose: Equatable {
    var offset = CGSize.zero
    /// In degrees, about the anchor.
    var rotation = 0.0
    var scale = CGSize(width: 1, height: 1)
    var opacity = 1.0
    var glow = 1.0
    /// From 0 to 1: how far a falling or rising field has moved through its box.
    var scroll = 0.0
}

/// When each Element's latest event started, from the event counts of the player's snapshots.
struct DetailEventLog: Equatable {
    private(set) var starts: [String: Double] = [:]
    private var counts: [String: Int] = [:]

    /// Notes the counts of a new snapshot, seen at `time` seconds. An Element whose count grew started an event.
    mutating func note(_ newCounts: [String: Int], at time: Double) {
        for (element, count) in newCounts where count > counts[element, default: 0] {
            starts[element] = time
        }
        counts = newCounts
    }

    /// How long ago the Element's latest event started, or nil when it had none.
    func age(of element: String?, at time: Double) -> Double? {
        element.flatMap { starts[$0] }.map { time - $0 }
    }
}

/// What the details need in order to move: when the art started to move, the Scene's latest events, the Purpose and
/// whether anything moves at all. `still` is the art of a paused Scene or of Reduce Motion.
struct DetailClock: Equatable {
    /// In seconds since the reference date, like `log`.
    var start = 0.0
    var log = DetailEventLog()
    var sleep = false
    var moving = false
    /// The screen width, for the copies of a scrolling detail.
    var width = SceneArtSettings.phone.width
    /// How far the land has scrolled.
    var travel = LandTravel()

    static let still = DetailClock()

    /// The pose of `detail` at `time` seconds since the reference date.
    func pose(of detail: ArtDetail, at time: Double) -> DetailPose {
        DetailAnimation.pose(
            of: detail, time: time - start, eventAge: log.age(of: detail.element, at: time), sleep: sleep,
            moving: moving)
    }

    /// Whether the detail moves at `time`: it has a steady motion, or the answer to its latest event still plays.
    func animates(_ detail: ArtDetail, at time: Double) -> Bool {
        guard moving else { return false }
        if detail.motion != nil { return true }
        guard let event = detail.event, let age = log.age(of: detail.element, at: time) else { return false }
        return age < DetailAnimation.length(of: event, sleep: sleep)
    }
}

/// The rules that move the details: the motion of a steady detail, the answer to an event, and how Sleep and Reduce
/// Motion change them.
enum DetailAnimation {
    /// In Sleep, motion is this much slower.
    static let sleepPace = 0.6
    /// In Sleep, motion is this much smaller.
    static let sleepReach = 0.5
    /// In Sleep, details are this much dimmer.
    static let sleepDim = 0.8

    /// How long the answer to one event lasts, in seconds. Sleep plays it half as slowly again.
    static func length(of event: DetailEvent, sleep: Bool) -> Double {
        let length =
            switch event {
            case .hop: 1.2
            case .nod: 1.4
            case .jolt, .dip: 0.5
            case .pulse: 1.0
            case .flash: 3.2
            }
        return sleep ? length * 1.5 : length
    }

    /// The pose of a detail at `time` seconds since the art started to move. `eventAge` is how long ago its Element's
    /// latest event started. A still detail, with Reduce Motion on or the Scene paused, keeps its rest pose apart from
    /// the Sleep dim.
    static func pose(of detail: ArtDetail, time: Double, eventAge: Double?, sleep: Bool, moving: Bool) -> DetailPose {
        var pose = DetailPose()
        if sleep { pose.opacity = sleepDim }
        guard moving else { return pose }
        let pace = sleep ? sleepPace : 1
        let reach = sleep ? sleepReach : 1
        let t = time * pace
        switch detail.motion {
        case .sway:
            pose.rotation = sin(t * 0.9 + detail.x * 7) * 1.6 * reach
        case .flicker:
            pose.scale = CGSize(
                width: 1 - sin(t * 9) * 0.03 * reach, height: 1 + (sin(t * 9) * 0.07 + sin(t * 23) * 0.03) * reach)
            pose.glow = 1 + (sin(t * 5.3) * 0.14 - 0.07) * reach
        case .drift:
            pose.offset.width = sin(t * 0.5) * 3 * reach
        case .fall:
            pose.scroll = (t * 0.32).truncatingRemainder(dividingBy: 1)
        case .rise:
            pose.scroll = (t * 0.36).truncatingRemainder(dividingBy: 1)
        case .breathe:
            pose.glow = 1 + sin(t * 1.1) * 0.06 * reach
        case .scroll, nil:
            // A scrolling detail moves by the land's travel, which its view draws.
            break
        }
        if let event = detail.event, event != .flash, let age = eventAge {
            let u = age / length(of: event, sleep: sleep)
            if (0...1).contains(u) { answer(event, progress: u, reach: reach, pose: &pose) }
        }
        return pose
    }

    private static func answer(_ event: DetailEvent, progress u: Double, reach: Double, pose: inout DetailPose) {
        let swell = sin(Double.pi * u)
        switch event {
        case .hop:
            pose.offset.height -= swell * 6 * reach
        case .nod:
            pose.rotation += swell * 4 * reach
        case .jolt:
            pose.offset.height += sin(u * .pi * 4) * (1 - u) * 1.5 * reach
            pose.rotation += sin(u * .pi * 3) * (1 - u) * 2 * reach
        case .pulse:
            let grow = 1 + swell * 0.18 * reach
            pose.scale = CGSize(width: pose.scale.width * grow, height: pose.scale.height * grow)
            pose.glow *= 1 + swell * 0.5
        case .dip:
            pose.offset.height += swell * 0.6 * reach
        case .flash:
            break
        }
    }

    /// How brightly thunder lights the sky, from 0 to 1: the whole sky's flash, and the glow over the far land. By day
    /// the light comes fast and fades; in Sleep it never flashes, and the far sky brightens and dims slowly. A still
    /// scene shows a faint far glow and no flash.
    static func thunder(eventAge: Double?, sleep: Bool, moving: Bool) -> (sky: Double, far: Double) {
        let rest = 0.3
        guard moving else { return (0, rest) }
        guard let age = eventAge else { return (0, rest) }
        let u = age / length(of: .flash, sleep: sleep)
        guard (0...1).contains(u) else { return (0, rest) }
        let soft = pow(sin(Double.pi * u), 2) * 0.32
        if sleep { return (0, rest + soft) }
        let sharp: Double =
            if u < 0.05 { u / 0.05 } else if u < 0.1 { 1 - (u - 0.05) / 0.05 * 0.7 } else if u < 0.16 {
                0.3 + (u - 0.1) / 0.06 * 0.5
            } else { 0.8 * (1 - smoothstep((u - 0.16) / 0.84)) }
        return (sharp, rest + sharp * (1 - rest))
    }

    private static func smoothstep(_ x: Double) -> Double {
        let t = min(max(x, 0), 1)
        return t * t * (3 - 2 * t)
    }
}
