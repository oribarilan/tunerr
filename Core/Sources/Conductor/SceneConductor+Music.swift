/// Composed Elements: the music clock, the tempo Dial, the composer's notes ahead of each tick and the music bus.
extension SceneConductor {
    /// The composer writes the notes up to this far after the tick, or up to one bar when a bar is shorter.
    static var composeAheadSeconds: Double { 1 }

    /// Sets up the clock at the Tempo Dial's tempo, and the composer. A Scene without music gets nothing.
    mutating func startMusic(composer: (any Composer)?) {
        guard let music = scene.music else { return }
        let bpm = requestedBPM(music)
        let composed = scene.elements.filter { if case .composed = $0.timing { true } else { false } }
        musicState = MusicState(
            clock: MusicClock(
                bpm: bpm, stepsPerBeat: music.stepsPerBeat, beatsPerBar: music.beatsPerBar, swing: music.swing,
                startTime: startTime),
            composer: composer,
            noteMaps: Dictionary(uniqueKeysWithValues: composed.map { ($0.id, NoteMap(element: $0)) }),
            composedUntil: startTime, tempo: bpm)
        musicSectionStarted()
    }

    /// The tempo that the user's Tempo Dial asks for, or the fixed tempo of a Scene without one.
    func requestedBPM(_ music: MusicSetup) -> Double {
        music.bpm(dialValue: min(max(music.tempoDial.flatMap { userDials[$0] } ?? 0.5, 0), 1))
    }

    mutating func advanceMusicClock(to time: Double) {
        musicState?.clock.advance(to: time)
    }

    /// Records the bar on whose line a new Section ends and picks the Section after it. A Section in bars ends on
    /// that line, not at a time: its bar count is `max(bars, focusMinBars)` with Focus.
    mutating func musicSectionStarted() {
        guard let music = scene.music, let bar = musicState?.clock.bar else { return }
        let focusBars = purpose == .focus ? music.focusMinBars ?? 0 : 0
        musicState?.sectionEndBar = section.bars.map { bar + max($0, focusBars) }
        if musicState?.sectionEndBar != nil { sectionEnd = .infinity }
        pickNextMusicSection()
    }

    /// Whether the clock has reached the bar line on which the current Section ends.
    var musicSectionEnded: Bool {
        guard let state = musicState, let end = state.sectionEndBar else { return false }
        return state.clock.bar >= end
    }

    /// Picks the Section after the current one: the composer's pick when the Purpose allows it, even when the current
    /// Section does not list it, or else a random candidate.
    mutating func pickNextMusicSection() {
        guard musicState != nil else { return }
        let candidates = nextSectionCandidates()
        let pick = musicState?.composer?.nextSection(
            after: section.id, candidates: candidates, purpose: purpose, settle: settle)
        let id = pick.flatMap { isAllowed($0) ? $0 : nil }
        let next = id.flatMap { id in scene.sections.first { $0.id == id } } ?? nextSection()
        musicState?.nextSection = next
    }

    /// In a Section in bars, a requested change waits for the first bar line at or after the composed notes, so that
    /// no composed note belongs to the wrong Section. The Section `id` starts there, or the picked next one when `id`
    /// is nil. A Section never gets longer than its bars. Returns false when the current Section has no bars.
    mutating func requestMusicSection(_ id: String?) -> Bool {
        guard var state = musicState, let end = state.sectionEndBar else { return false }
        let step = state.clock.step(atOrAfter: state.composedUntil)
        let stepsPerBar = state.clock.stepsPerBar
        state.sectionEndBar = min(end, (step + stepsPerBar - 1) / stepsPerBar)
        if let next = scene.sections.first(where: { $0.id == id }) { state.nextSection = next }
        musicState = state
        return true
    }

    /// Asks the composer for the notes from where the last window ended up to `composeAheadSeconds` or one bar after
    /// the tick, and plays them. `now` is the time that `advance(to:)` runs up to: after a jump, the window starts
    /// there, so that no note starts in the past. The first tick starts the clock one tick after `now`, so that the
    /// first step of bar 0 is in the first window and ahead of the renderer.
    mutating func composeMusic(at time: Double, now: Double, into commands: inout [Command]) {
        guard let music = scene.music, var state = musicState else { return }
        if !state.started {
            state.started = true
            // A Tempo set before the first tick, as a saved Mix restores it, starts the first bar.
            let bpm = requestedBPM(music)
            let firstBar = now + Self.tickSeconds
            state.clock = MusicClock(
                bpm: bpm, stepsPerBeat: music.stepsPerBeat, beatsPerBar: music.beatsPerBar, swing: music.swing,
                startTime: firstBar)
            state.composedUntil = firstBar
            state.tempo = bpm
            for element in scene.elements {
                guard let tremolo = element.tremolo else { continue }
                commands.append(.setWobble(element: element.id, rate: tremolo.rate, depth: tremolo.depth))
            }
        }
        applyTempo(music, state: &state)
        sendHeldDistances(state: &state, into: &commands)
        if let delay = music.delay {
            let seconds = Double(delay.steps) * state.clock.stepSeconds
            if state.sentDelay != seconds {
                commands.append(.setDelay(seconds: seconds))
                state.sentDelay = seconds
            }
        }
        // The clock places steps only up to the end of the bar after the current one.
        let clock = state.clock
        let lastLine = clock.time(ofStep: (clock.bar + 2) * clock.stepsPerBar)
        let start = max(state.composedUntil, now)
        let end = min(time + min(clock.barSeconds, Self.composeAheadSeconds), lastLine)
        guard start < end else {
            musicState = state
            return
        }
        let window = start..<end
        state.composedUntil = window.upperBound
        if var composer = state.composer {
            let output = composer.compose(
                composerContext(clock: clock, window: window, state: state), using: &generator)
            state.composer = composer
            for release in output.releases.sorted(by: { $0.time < $1.time }) {
                commands.append(.releaseHeld(element: release.layer, time: release.time))
            }
            // A layer at Volume 0 sends no short notes, as an event Element does, but its patterns go on. A held note
            // is sent at any Volume, so that it is there when the Volume rises.
            for note in output.notes.filter({ window.contains($0.time) }).sorted(by: { $0.time < $1.time })
            where note.hold != nil || controls[note.layer]?[.volume] ?? 0 > 0 {
                let distance = controls[note.layer]?[.distance] ?? 0
                guard let play = state.noteMaps[note.layer]?.play(note, distance: distance) else { continue }
                commands.append(.play(play))
            }
            sendLayerChanges(output, state: &state, into: &commands)
            if let tone = output.busTone, tone != state.sentBusTone {
                // The tone belongs to the last bar that the window reaches.
                let lastBar = (clock.step(atOrAfter: window.upperBound) - 1) / clock.stepsPerBar
                commands.append(.setBusTone(cutoff: tone, time: clock.time(ofStep: lastBar * clock.stepsPerBar)))
                state.sentBusTone = tone
            }
        }
        musicState = state
    }

    /// Turns the composer's tones and gains into commands. A tone is sent when it moves by 1% of the last value sent or
    /// more, a gain for one voice when it moves by more than that. A gain for a whole layer goes into the layer's
    /// level, which the next tick sends.
    private func sendLayerChanges(_ output: ComposerOutput, state: inout MusicState, into commands: inout [Command]) {
        for (layer, tone) in output.tones.sorted(by: { $0.key < $1.key })
        where abs(tone - (state.sentTones[layer] ?? 0)) >= 0.01 * (state.sentTones[layer] ?? 0) {
            commands.append(.setTone(element: layer, cutoff: tone))
            state.sentTones[layer] = tone
        }
        // The latest gain for a layer and voice wins.
        var latest: [GainKey: LayerGain] = [:]
        for gain in output.gains { latest[GainKey(layer: gain.layer, voice: gain.voice)] = gain }
        for gain in latest.values.sorted(by: { ($0.layer, $0.voice ?? "") < ($1.layer, $1.voice ?? "") }) {
            guard let voice = gain.voice else {
                state.layerGains[gain.layer] = gain.gain
                continue
            }
            let sent = state.sentVoiceGains[gain.layer]?[voice] ?? 1
            if abs(gain.gain - sent) > 0.01 * sent {
                commands.append(.setNoteGain(element: gain.layer, voice: voice, gain: gain.gain))
                state.sentVoiceGains[gain.layer, default: [:]][voice] = gain.gain
            }
        }
    }

    /// Sends the Distance of each composed Element to its held notes when it changes. Notes carry the Distance they
    /// start at, so the first value is only recorded.
    private func sendHeldDistances(state: inout MusicState, into commands: inout [Command]) {
        for id in state.noteMaps.keys.sorted() {
            guard let distance = controls[id]?[.distance], state.sentDistances[id] != distance else { continue }
            if state.sentDistances[id] != nil { commands.append(.setHeldDistance(element: id, distance: distance)) }
            state.sentDistances[id] = distance
        }
    }

    /// Gives the clock the Tempo Dial's tempo for the next bar. Once the composed window has reached the next bar
    /// line, the tempo waits until that line has passed, so that no composed step moves.
    private func applyTempo(_ music: MusicSetup, state: inout MusicState) {
        let bpm = requestedBPM(music)
        let nextLine = state.clock.time(ofStep: (state.clock.bar + 1) * state.clock.stepsPerBar)
        guard bpm != state.tempo, state.composedUntil <= nextLine else { return }
        state.clock.setTempo(bpm)
        state.tempo = bpm
    }

    private func composerContext(clock: MusicClock, window: Range<Double>, state: MusicState) -> ComposerContext {
        ComposerContext(
            clock: clock, window: window, section: section,
            sectionEndBar: state.sectionEndBar ?? .max, nextSection: state.nextSection ?? section, purpose: purpose,
            settle: settle,
            amounts: Dictionary(uniqueKeysWithValues: state.noteMaps.keys.map { ($0, controls[$0]?[.amount] ?? 0) }),
            sectionScale: scene.music?.sectionScale[purpose] ?? 1)
    }
}

/// What the conductor keeps for a music Scene.
struct MusicState {
    var clock: MusicClock
    /// Nil when the Scene names a composer that does not exist: the Scene then plays no notes.
    var composer: (any Composer)?
    /// By the id of each composed Element.
    let noteMaps: [String: NoteMap]
    /// The composer has written the notes that start before this time.
    var composedUntil: Double
    /// The tempo last given to the clock.
    var tempo: Double
    var sentDelay: Double?
    var sentBusTone: Double?
    /// What the conductor last sent, by Element id: the layer tone and the Distance of the held notes.
    var sentTones: [String: Double] = [:]
    var sentDistances: [String: Double] = [:]
    /// The gain of each voice of an Element that the conductor last sent, by Element id and voice.
    var sentVoiceGains: [String: [String: Double]] = [:]
    /// The composer's gain for a whole layer, by Element id. It goes into the Element's level.
    var layerGains: [String: Double] = [:]
    var started = false
    /// The bar on whose line the current Section ends. Nil for a Section without a length in bars.
    var sectionEndBar: Int?
    /// The Section that starts when the current one ends, unless Remix or its Undo asks for another.
    var nextSection: Section?
}

/// A layer and, for a gain on one voice, its voice. A layer-wide gain has no voice, so it never collides with a voice
/// that has an empty name.
private struct GainKey: Hashable {
    var layer: String
    var voice: String?
}
