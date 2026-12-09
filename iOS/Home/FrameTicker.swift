import QuartzCore

/// Calls `onFrame` once per screen frame with the seconds since the last frame, until it returns false. The display
/// link runs only while something moves.
@MainActor
final class FrameTicker: NSObject {
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var onFrame: (Double) -> Bool = { _ in false }

    func start(_ onFrame: @escaping (Double) -> Bool) {
        self.onFrame = onFrame
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(frame(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
        last = CACurrentMediaTime()
    }

    @objc private func frame(_ link: CADisplayLink) {
        let now = link.targetTimestamp
        // A long gap, such as after a stall, counts as one short frame, so a spring never jumps.
        let seconds = min(0.05, now - last)
        last = now
        if !onFrame(seconds) {
            link.invalidate()
            self.link = nil
        }
    }
}
