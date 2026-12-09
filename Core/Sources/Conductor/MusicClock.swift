/// Musical time for composed scenes: steps, bars, swing and tempo.
///
/// A tempo change applies from the next bar line. The clock keeps the start and tempo of the
/// current bar and the pending tempo of the next bar. Steps before the current bar are placed
/// with the current tempo; steps after bar `bar + 1` are placed with the tempo of that bar.
public struct MusicClock: Equatable, Sendable {
    public let stepsPerBeat: Int
    public let beatsPerBar: Int
    public let swing: Double
    public private(set) var bpm: Double
    public private(set) var bar = 0
    private var barStart: Double
    private var pendingBPM: Double

    public init(bpm: Double, stepsPerBeat: Int, beatsPerBar: Int, swing: Double, startTime: Double) {
        precondition(bpm > 0 && stepsPerBeat > 0 && beatsPerBar > 0)
        self.bpm = bpm
        self.pendingBPM = bpm
        self.stepsPerBeat = stepsPerBeat
        self.beatsPerBar = beatsPerBar
        self.swing = swing
        self.barStart = startTime
    }

    public var stepsPerBar: Int { stepsPerBeat * beatsPerBar }
    public var stepSeconds: Double { 60 / bpm / Double(stepsPerBeat) }
    public var beatSeconds: Double { 60 / bpm }
    public var barSeconds: Double { Double(stepsPerBar) * stepSeconds }

    /// The time of a step, counted from step 0 at the start. Valid up to the end of bar `bar + 1`.
    public func time(ofStep step: Int) -> Double {
        let offset = Int((Double(step) / Double(stepsPerBar)).rounded(.down)) - bar
        let inBar = step - (bar + offset) * stepsPerBar
        let (start, stepLength) = barTiming(offset: offset)
        let delay = inBar % 2 == 1 ? swing * stepLength * 0.66 : 0
        return start + Double(inBar) * stepLength + delay
    }

    /// The first step that starts at or after the time.
    public func step(atOrAfter time: Double) -> Int {
        let guess = Int(((time - barStart) / stepSeconds).rounded(.down)) + bar * stepsPerBar
        var step = guess
        while self.time(ofStep: step) >= time { step -= 1 }
        while self.time(ofStep: step) < time { step += 1 }
        return step
    }

    public mutating func setTempo(_ bpm: Double) {
        precondition(bpm > 0)
        pendingBPM = bpm
    }

    public mutating func advance(to time: Double) {
        while time >= barStart + barSeconds {
            barStart += barSeconds
            bar += 1
            bpm = pendingBPM
        }
    }

    /// Start time and step length of the bar `offset` bars from the current one.
    private func barTiming(offset: Int) -> (start: Double, stepLength: Double) {
        let currentBar = barSeconds
        let nextStep = 60 / pendingBPM / Double(stepsPerBeat)
        switch offset {
        case ..<0:
            return (barStart + Double(offset) * currentBar, stepSeconds)
        case 0:
            return (barStart, stepSeconds)
        default:
            let nextBar = Double(stepsPerBar) * nextStep
            return (barStart + currentBar + Double(offset - 1) * nextBar, nextStep)
        }
    }
}
