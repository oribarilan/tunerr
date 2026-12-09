# Music engine and Lofi Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a beat clock, composed Elements, a composer per scene and the renderer features Lofi needs, then ship the Lofi scene end to end for the owner's listening check.

**Architecture:** The conductor gets a `MusicClock` and asks the scene's `Composer` for the notes of a window ahead of each tick. It turns them into `EventPlay` commands, which the existing voices play at an exact sample. A tool renders the Lofi prototype's own voices to audio files once, outside the app.

**Tech Stack:** Swift 6, Swift Testing, AVAudioEngine, SwiftUI; Node with `playwright-core` driving the installed Google Chrome for the render tool; `afconvert` for audio formats.

**Spec:** `openspec/changes/add-music-scenes/design.md` and `proposal.md`. This plan covers step 1 of the design's order of work. Steps 2 and 3 get their own plans after the owner's Lofi check.

## Global Constraints

- Obey `AGENTS.md`: lint with `swift format lint --strict -r -p iOS macOS Core/Sources Core/Tests Core/Package.swift TunerrUITests` (no findings), every Swift file at 700 lines or less, `xcodegen generate`, do not commit `Tunerr.xcodeproj`.
- Work on branch `music` (from `v1`). Do not merge into `v1` or `main`. Do not push or tag.
- `Conductor` does not import AVFoundation. App code does not copy prototype code; the render tool runs it.
- Swing delays odd steps by `swing × stepSeconds × 0.66`. A tempo change takes effect on the next bar line.
- Composed notes are scheduled up to one bar or 1 s ahead, whichever is shorter.
- Short notes: Apple Lossless in CAF, 44.1 kHz. Long loops: AAC at about 160 kbps. No MP3 for music files.
- All six scenes together at 50 MB or less. Lofi's share is reported by the render tool.
- Sleep uses the engine's settle (1200 s).
- Tempo is a user Dial in Tune inside the scene's range; Remix leaves it unchanged; a saved Mix keeps it.
- Lofi fits Relax, Focus and Sleep.
- No attribution lines in commits.

## Review Focus

1. A late or missing tick (app in the background, a 0.6 s stall): no note is emitted with a time already past, and no step is skipped. Test in Task 4.
2. Tempo moved several times inside one bar: steps of the current bar keep their times; the next bar uses the last value; no step plays twice or not at all across the bar line. Test in Task 3.
3. Purpose change in the middle of a Section (Relax to Sleep): the next Section is picked again for the new Purpose, and notes already composed are not composed again. Test in Task 5.
4. The clock jumps forward (renderer restarted, long pause): the composer window starts at the new time, not at the old window end, so there is no burst of old notes. Test in Task 4.
5. A saved Mix of Lofi reopens at its saved Tempo, and Remix leaves the Tempo as it was. Test in Task 10.

---

### Task 1: Spec deltas and task list

**Files:**
- Create: `openspec/changes/add-music-scenes/specs/music-engine/spec.md`
- Create: `openspec/changes/add-music-scenes/specs/music-scenes/spec.md`
- Create: `openspec/changes/add-music-scenes/specs/scene-finder/spec.md` (delta: the All filter lists Music)
- Create: `openspec/changes/add-music-scenes/tasks.md`
- Modify: `openspec/changes/add-music-scenes/design.md` (decision 2)

- [ ] **Step 1:** Write the music-engine requirements with scenarios: the clock (tempo, swing formula, tempo change on the next bar line), composed Elements, the lookahead rule, Sections in bars with the next Section picked when a Section starts, the release time, the level wobble, the delay send, the bus tone, the bus compressor, and voice pools per Element.
- [ ] **Step 2:** Write the music-scenes requirements for Lofi only: the Purpose rules from `prototypes/music/lofi.html` (Focus: groove and variation, at least 24 bars, energy 0.44 to 0.56; Sleep: groove, breakdown, drift by thirds of settle, then stays in drift, melody stops when settle passes 0.6), the fit, the Tempo Dial (70 to 90, default 80), and the owner's listening check. Note that the other five scenes come in later changes of this folder.
- [ ] **Step 3:** In `design.md`, record two rulings. Decision 2: one Timing case, `composed`, replaces `grid` and `beats`, because the composer decides every note's time; the clock gives both steps and beats. Decision 6: for Lofi the moving low-pass is one bus low-pass (`busTone`), because the prototype's tape low-pass acts on the whole mix; a low-pass per layer, the bed crossfade at a set time and the kick dip come with the scenes that need them (steps 2 and 3).
- [ ] **Step 4:** Write `tasks.md` as an OpenSpec checklist mirroring Tasks 2 to 10 of this plan.
- [ ] **Step 5:** Run `openspec validate --strict add-music-scenes`. Expected: valid. (If the CLI is missing, say so in the report.)
- [ ] **Step 6:** Commit: `git commit -m "Spec the music engine and the Lofi scene"`.

### Task 2: MusicClock

**Files:**
- Create: `Core/Sources/Conductor/MusicClock.swift`
- Test: `Core/Tests/ConductorTests/MusicClockTests.swift` (use the existing conductor test target; create the folder only if none exists)

**Interfaces:**
- Produces:
  - `public struct MusicClock: Equatable, Sendable`
  - `public init(bpm: Double, stepsPerBeat: Int, beatsPerBar: Int, swing: Double, startTime: Double)`
  - `public private(set) var bpm: Double` (the current bar's tempo)
  - `public var stepsPerBar: Int { stepsPerBeat * beatsPerBar }`
  - `public var stepSeconds: Double` (`60 / bpm / stepsPerBeat`, for the current bar)
  - `public var beatSeconds: Double`
  - `public var barSeconds: Double`
  - `public private(set) var bar: Int` (the bar that contains the last `advance(to:)` time)
  - `public func time(ofStep step: Int) -> Double` (absolute step index from 0; valid for steps up to the end of bar `bar + 1`; includes swing)
  - `public func step(atOrAfter time: Double) -> Int`
  - `public mutating func setTempo(_ bpm: Double)` (applies from the next bar line)
  - `public mutating func advance(to time: Double)`

- [ ] **Step 1: Write the failing tests**

```swift
@Test func stepsAt80BPMAreSixteenthsWithSwingOnOddSteps() {
    let clock = MusicClock(bpm: 80, stepsPerBeat: 4, beatsPerBar: 4, swing: 0.5, startTime: 10)
    #expect(clock.stepSeconds == 0.1875)
    #expect(clock.time(ofStep: 0) == 10)
    #expect(abs(clock.time(ofStep: 1) - (10 + 0.1875 + 0.5 * 0.1875 * 0.66)) < 1e-9)
    #expect(abs(clock.time(ofStep: 2) - 10.375) < 1e-9)
    #expect(abs(clock.time(ofStep: 16) - 13) < 1e-9)
}

@Test func aTempoChangeWaitsForTheNextBarLine() {
    var clock = MusicClock(bpm: 80, stepsPerBeat: 4, beatsPerBar: 4, swing: 0, startTime: 0)
    clock.advance(to: 1)
    let inBar = clock.time(ofStep: 8)
    clock.setTempo(90)
    clock.setTempo(70)
    #expect(clock.time(ofStep: 8) == inBar)
    #expect(abs(clock.time(ofStep: 16) - 3) < 1e-9)
    #expect(abs(clock.time(ofStep: 17) - (3 + 60.0 / 70 / 4)) < 1e-9)
    clock.advance(to: 3.01)
    #expect(clock.bar == 1)
    #expect(clock.bpm == 70)
}

@Test func stepTimesNeverGoBackwardsAcrossTempoChanges() { /* advance through 8 bars with setTempo on each, expect time(ofStep:) strictly increasing for steps 0..<128 */ }
```

- [ ] **Step 2:** Run `swift test --filter MusicClockTests` in `Core/`. Expected: FAIL, `MusicClock` not found.
- [ ] **Step 3:** Implement `MusicClock`. Keep the start time and tempo of the current bar and the pending tempo of the next bar; compute step times from those.
- [ ] **Step 4:** Run the tests. Expected: PASS.
- [ ] **Step 5:** Commit: `git commit -m "Add the music clock: tempo, steps, swing and tempo changes on bar lines"`.

### Task 3: Scene model and file format for music

**Files:**
- Modify: `Core/Sources/Conductor/Scene.swift` (add `music: MusicSetup?`; `Section.bars: Int?`, `Section.energy: Double?`)
- Modify: `Core/Sources/Conductor/SceneElement.swift` (`Timing.composed`; `Variant.midi: Int?`, `Variant.voice: String?`; `SceneElement.voices: Int?`, `tremolo: Tremolo?`, `delaySend: Double`)
- Create: `Core/Sources/Conductor/MusicSetup.swift`
- Modify: `Core/Sources/Conductor/SceneFile.swift` (decode; element kind `notes`; manifest `midi` and `voice`)
- Modify: `Core/Sources/Conductor/SceneFileError.swift` (validation)
- Test: `Core/Tests/ConductorTests/MusicSceneFileTests.swift` with a small fixture scene in the test resources

**Interfaces:**
- Produces:
  - `public struct MusicSetup: Sendable { public var composer: String; public var tempo: ClosedRange<Double>; public var tempoDial: String; public var stepsPerBeat: Int; public var beatsPerBar: Int; public var swing: Double; public var focusMinBars: Int?; public var delay: DelaySetup?; public var compressor: CompressorSetup?; public var busTone: ClosedRange<Double>? }`
  - `public struct DelaySetup: Sendable { public var steps: Int; public var feedback: Double; public var cutoff: Double }`
  - `public struct CompressorSetup: Sendable { public var threshold: Double; public var headroom: Double; public var attack: Double; public var release: Double }`
  - `public struct Tremolo: Sendable { public var rate: Double; public var depth: Double }`
  - `Timing.composed` (no payload)
  - `MusicSetup.bpm(dialValue:) -> Double` (linear across `tempo`)

JSON (top level `music`, element kind `notes`):

```json
"music": {"composer": "lofi", "tempo": [70, 90], "tempoDial": "tempo", "stepsPerBeat": 4, "beatsPerBar": 4,
          "swing": 0.5, "focusMinBars": 24, "delay": {"steps": 3, "feedback": 0.35, "cutoff": 2200},
          "compressor": {"threshold": -16, "headroom": 8, "attack": 0.01, "release": 0.2}, "busTone": [3800, 9000]},
"sections": [{"id": "groove", "label": "Groove", "bars": 16, "energy": 0.6, "next": ["variation"], "dials": {}}],
"elements": [{"id": "keys", "kind": "notes", "vol": 0.7, "voices": 16, "tremolo": {"rate": 3.4, "depth": 0.12},
              "delaySend": 0, "sources": ["keys"]}]
```

- [ ] **Step 1: Write the failing tests:** `aMusicSceneDecodesItsClockSectionsAndComposedElements` (fixture values above round-trip, `Timing.composed`, a manifest entry with `midi` 60 and `voice` "keys" lands on the Variant); `theTempoDialMapsLinearlyAcrossTheRange` (`bpm(dialValue: 0.5) == 80`, `0 → 70`, `1 → 90`); `aNotesElementWithoutMusicIsRejected`; `aMusicSceneWithoutItsTempoDialIsRejected`; `aSceneWithoutMusicDecodesAsBefore` (forest.json unchanged).
- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Implement the types and decoding. A `notes` Element gets `Timing.composed`. `voices` defaults to nil (the renderer's 6).
- [ ] **Step 4:** Run `swift test --skip tenMinutes` in `Core/`. Expected: all pass, except the known flake `inRealTimeAnEventStartsAtItsTimeWhenRendersRunAfterTheClockReading`, which must pass alone.
- [ ] **Step 5:** Commit: `git commit -m "Read music scenes: the clock setup, Sections in bars and composed Elements"`.

### Task 4: Composer protocol and composed notes in the conductor

**Files:**
- Create: `Core/Sources/Conductor/Composer.swift` (protocol, `Note`, `ComposerContext`, `ComposerOutput`, `Composers.make(id:)`)
- Create: `Core/Sources/Conductor/NoteMap.swift`
- Create: `Core/Sources/Conductor/SceneConductor+Music.swift`
- Modify: `Core/Sources/Conductor/SceneConductor.swift` (own the clock and the composer; call the music step from `tick`; `.composed` in the `advanceElement` switch only sets the level)
- Modify: `Core/Sources/Conductor/Command.swift` (`EventPlay.release: Double?`; `Command.setBusTone(cutoff: Double)`, `Command.setDelay(seconds: Double)`, `Command.setWobble(element: String, rate: Double, depth: Double)`)
- Test: `Core/Tests/ConductorTests/ComposedNotesTests.swift` with a `StubComposer` in the test target

**Interfaces:**
- Consumes: `MusicClock` (Task 2), `MusicSetup`, `Timing.composed`, `Variant.midi/voice` (Task 3).
- Produces:

```swift
public struct Note: Equatable, Sendable {
    public var layer: String        // Element id
    public var voice: String        // matches Variant.voice, e.g. "kick", "keys"
    public var midi: Int?           // nil for unpitched voices
    public var velocity: Double     // 0...1, linear gain on top of the layer level
    public var time: Double         // seconds on the conductor clock
    public var release: Double?     // when the note fades out; nil rings out
    public var pan: Double = 0
}
public struct ComposerContext: Sendable {
    public var clock: MusicClock
    public var window: Range<Double>
    public var section: Section
    public var sectionEndBar: Int
    public var nextSection: Section
    public var purpose: Purpose
    public var settle: Double                 // 0...1
    public var amounts: [String: Double]      // layer id → Amount 0...1
}
public struct ComposerOutput: Sendable { public var notes: [Note]; public var busTone: Double? }
public protocol Composer: Sendable {
    mutating func compose(_ context: ComposerContext, using generator: inout some RandomNumberGenerator) -> ComposerOutput
    /// Picks the next Section from `candidates`, or nil for the conductor's random pick.
    func nextSection(after section: String, candidates: [String], settle: Double) -> String?
    mutating func remix(using generator: inout some RandomNumberGenerator)
}
public enum Composers { public static func make(id: String) -> (any Composer)? }
struct NoteMap { init(element: SceneElement); func play(_ note: Note, distance: Double) -> EventPlay? }
```

`NoteMap.play` picks the Variant with the same `voice` and the nearest `midi`, sets `rate = pow(2, (midi - variantMidi) / 12)`, `level = velocity`, `clip = 0`, and copies `time`, `release`, `pan`.

- [ ] **Step 1: Write the failing tests:**
  - `notesOfTheWindowBecomeEventPlaysWithTheNearestPitchAndRate`: a stub composer returns a "keys" note at midi 62; variants at midi 60 and 64; expect variant 0 or 1 by nearest, `rate == pow(2, 2.0/12)` from 60 (tie goes to the lower), time and release copied.
  - `theWindowReachesOneBarOrOneSecondAhead`: at 80 BPM (bar 3 s), after `advance(to: 5)` the last window ends at `6.0`; with `beatsPerBar: 1` at 80 BPM (bar 0.75 s), it ends at `5.75`.
  - `noNoteIsInThePastWhenTicksComeLate` (Review Focus 1): advance in jumps of 0.6 s for 60 s with a stub that returns a note on every step; every `EventPlay.time >= ` the tick time it was emitted at, and the set of steps covered has no gaps or repeats.
  - `aClockJumpStartsTheWindowAtTheNewTime` (Review Focus 4): advance to 5, then to 60; no emitted note has a time below 60.
  - `theTempoDialSetsTheClockAtTheNextBar`: set the user Dial to 1 mid-bar; steps in the current bar keep 80 BPM spacing, the next bar uses 90.
  - `composedLayersGetTheirTremoloAndTheSceneItsDelayOnStart`: first `advance` emits `.setWobble` for an Element with `tremolo` and `.setDelay(seconds: 3 × stepSeconds)`; a tempo change emits a new `.setDelay` at the bar line.
  - `aBusToneFromTheComposerBecomesACommandOnceItChanges`.
- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Implement. The conductor keeps `composedUntil: Double`; each tick, the window is `max(composedUntil, time) ..< time + min(barSeconds, 1)`; the composer's notes are sorted by time and each becomes `.play` through the layer's `NoteMap`, with distance from the layer's Distance control. The tempo Dial value goes through `MusicSetup.bpm(dialValue:)` into `clock.setTempo`.
- [ ] **Step 4:** Run `swift test --skip tenMinutes` in `Core/`. Expected: all pass (known flake aside).
- [ ] **Step 5:** Commit: `git commit -m "Ask a scene's composer for the notes ahead of each tick and play them as events"`.

### Task 5: Sections in bars

**Files:**
- Modify: `Core/Sources/Conductor/SceneConductor+Sections.swift`
- Modify: `Core/Sources/Conductor/SceneConductor+Music.swift`
- Test: `Core/Tests/ConductorTests/MusicSectionTests.swift`

**Interfaces:**
- Consumes: `Section.bars`, `Composer.nextSection(after:candidates:settle:)`, `ComposerContext.sectionEndBar/nextSection`.
- Produces: in a music scene, a Section that has `bars` ends on the bar line `startBar + bars`; with Focus and `focusMinBars`, the length is `max(bars, focusMinBars)`; the next Section is picked when a Section starts (composer first, then the random pick from the Purpose's allowed list) and passed to the composer.

- [ ] **Step 1: Write the failing tests:** `aSectionOfSixteenBarsEndsOnItsBarLine` (the `.report` line of the next Section comes at the tick after `clock.time(ofStep: 16 × 16)`); `focusStretchesSectionsToTheMinimumBars`; `theNextSectionIsKnownWhenASectionStarts`; `aPurposeChangePicksTheNextSectionAgainAndComposesNothingTwice` (Review Focus 3: switch to Sleep mid-Section with a stub composer that counts calls per window; `nextSection` follows Sleep's allowed list; no window overlaps an earlier one).
- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Implement. Scenes without `music` keep the seconds-based Sections unchanged.
- [ ] **Step 4:** Run `swift test --skip tenMinutes`. Expected: all pass, including every Forest test.
- [ ] **Step 5:** Commit: `git commit -m "Count music Sections in bars and pick the next one when a Section starts"`.

### Task 6: Renderer: release, voice pools and the level wobble

**Files:**
- Modify: `Core/Sources/Renderer/Voice.swift` (pool size from `SceneElement.voices`; release fade)
- Modify: `Core/Sources/Renderer/SceneRenderer.swift` (apply `.setWobble`; step wobbles with the ramps)
- Create: `Core/Sources/Renderer/Wobble.swift`
- Test: `Core/Tests/RendererTests/MusicVoiceTests.swift`

**Interfaces:**
- Consumes: `EventPlay.release`, `Command.setWobble`, `SceneElement.voices`.
- Produces: a voice whose event has a `release` fades to silence over 30 ms from that time and is free again after it; an Element's level is multiplied by `1 + depth × sin(2π × rate × t)` while a wobble is set.

- [ ] **Step 1: Write the failing tests** (offline render, `TestAudio.swift` helpers): `aReleasedNoteIsSilentFortyMillisecondsAfterItsRelease` (a 2 s test tone with release at 0.5 s: RMS of 0.54…0.6 s below -60 dBFS); `anElementWithSixteenVoicesPlaysSixteenOverlappingNotes` (16 notes 10 ms apart; none dropped); `aWobbleModulatesTheLevelAtItsRate` (3.4 Hz, depth 0.12 on a steady test tone: the 10 ms RMS envelope's dominant frequency is 3.4 ± 0.2 Hz and its swing is 0.12 ± 0.03; no single 10 ms step changes the gain by more than 3%).
- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Implement. The release and the wobble use the renderer's ramp step (`stepRamps()`).
- [ ] **Step 4:** Run `swift test --skip tenMinutes`. Expected: all pass.
- [ ] **Step 5:** Commit: `git commit -m "Let a note end at a set time, size voice pools per Element, and wobble a layer's level"`.

### Task 7: Renderer: delay send, bus tone and compressor

**Files:**
- Modify: `Core/Sources/Renderer/SceneRenderer.swift` (graph: scene bus → tone low-pass → compressor → existing headroom and limiter; a delay bus fed by Voices with `delaySend > 0`)
- Create: `Core/Sources/Renderer/MusicBus.swift`
- Test: `Core/Tests/RendererTests/MusicBusTests.swift`

**Interfaces:**
- Consumes: `MusicSetup.delay/compressor`, `SceneElement.delaySend`, `Command.setDelay(seconds:)`, `Command.setBusTone(cutoff:)`.
- Produces: scenes without `music` get no new nodes. With `music`: an `AVAudioUnitDelay` (feedback, low-pass cutoff from `DelaySetup`) on a send; an `AVAudioUnitEQ` low-pass on the bus; an `AVAudioUnitEffect` dynamics processor with the `CompressorSetup` values.

- [ ] **Step 1: Write the failing tests:** `aDelaySendEchoesAfterItsTime` (an impulse on an Element with `delaySend` 0.5 and `.setDelay(seconds: 0.5625)`: a peak 0.5625 ± 0.005 s later); `theBusToneDullsTheMix` (white-noise test bed: energy above 8 kHz drops by at least 12 dB at cutoff 3800 against 18000); `theCompressorSitsAfterTheToneAndLowersALoudBed` (a steady 1 kHz sine whose RMS at the compressor's input is 12 dB over the threshold loses 4 to 10 dB inclusive, and the same sine 6 dB under the threshold changes by less than 0.5 dB, with the level read by a tap on the compressor's output node as RMS over the window from 1 s to 2 s; on the engine graph, the tone node's output connects to the compressor, and the compressor's output connects to the existing headroom and limiter chain); `aSceneWithoutMusicHasTheSameGraphAsBefore` (node count unchanged for forest).
- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Implement `MusicBus` and wire it in.
- [ ] **Step 4:** Run `swift test --skip tenMinutes`. Expected: all pass.
- [ ] **Step 5:** Commit: `git commit -m "Add the music bus: a delay send, a moving tone and a gentle compressor"`.

### Task 8: Render tool and the Lofi files

**Files:**
- Create: `tools/music-render/package.json` (`playwright-core`, exact version pinned, at least two weeks old)
- Create: `tools/music-render/render.mjs` (drives the installed Chrome with `channel: "chrome"`)
- Create: `tools/music-render/adapters/lofi.mjs` (the voices and pitches to render, and how to call the prototype's own voice functions on an `OfflineAudioContext`)
- Create: `tools/music-render/README.md` (how to run it)
- Create: `Resources/Audio/lofi/*.caf`, `*.m4a`, `manifest.json`

**Interfaces:**
- Produces: manifest entries `{ "<source>": { "kind": "notes" | "bed", "files": [...], "voice": "kick", "midi": 60, "levelDb": -14.2 } }`, with these voices: `kick`, `snare`, `snare-ghost`, `hat`, `hat-open`, `keys` (one reference every 4 semitones across the voicing range, MIDI 48 to 76), `bass` (every 4 semitones across its range), `melody` (MIDI 64 to 86, every 4 semitones), `pop` (vinyl pop), and beds `vinyl-hiss` and `vinyl-rumble` as AAC loops of at least 30 s. Dry voices only: no reverb, delay, saturation-on-the-sum, wow or flutter.

- [ ] **Step 1:** Write the adapter from `prototypes/music/lofi.html`: list each voice function, its parameters and the pitches. Where the prototype's timbre depends on velocity, render 2 velocity levels and add `"velocity"` to the entry.
- [ ] **Step 2:** Run `node render.mjs lofi` in `tools/music-render/`. Expected: WAV files, then `afconvert -f caff -d alac` for notes and `afconvert -f m4af -d aac -b 160000` for beds; a printed size for the folder.
- [ ] **Step 3:** Check: every file decodes with `afinfo`; a note file's first sample above -60 dBFS is within 1 ms of its start (no start delay); the folder is at most 8 MB.
- [ ] **Step 4:** Commit: `git commit -m "Render the Lofi prototype's voices to files with its own code"`.

### Task 9: LofiComposer

**Files:**
- Create: `Core/Sources/Conductor/Composers/LofiComposer.swift` (split into `LofiComposer+Patterns.swift` and `+Harmony.swift` if it passes 400 lines)
- Create: `Core/Sources/Conductor/Composers/MusicTheory.swift` (scales, chords, voicing by least movement, MIDI helpers)
- Modify: `Core/Sources/Conductor/Composer.swift` (`Composers.make(id: "lofi")`)
- Test: `Core/Tests/ConductorTests/LofiComposerTests.swift`

**Interfaces:**
- Consumes: `Composer`, `ComposerContext`, `ComposerOutput`, `Note` (Task 4); the voice names from Task 8.
- Produces: `struct LofiComposer: Composer`, following `prototypes/music/lofi.html`. Each rule cites the prototype line it follows in a short comment.

- [ ] **Step 1: Write the failing tests** (seeded `SeededGenerator`, a `MusicClock` at 80 BPM, swing 0.5): `theGrooveHasAKickOnTheFirstStepAndSnaresOnFiveAndThirteen` (steps 0, 4, 12 of each groove bar); `theIntroAndTheBreakdownHaveNoDrums`; `eachBarHasOneChordFromTheScenesProgression` (keys notes of a bar belong to one chord of the six progressions in the key); `theMelodyPlaysOnlyOnOddBars`; `focusKeepsEnergyBetween044And056`; `sleepWalksGrooveBreakdownDriftAndStaysInDrift` (via `nextSection` at settle 0.2, 0.5, 0.9, 1.0); `theMelodyStopsWhenSettlePassesSixTenths`; `notesStayInsideTheWindowAndInTimeOrder`; `remixChangesThePatternsButNotTheKey`.
- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Implement the composer: progressions, voicings, step chances with Amount as busy, mutation every 4 bars, the melody motif, energy easing per bar (factor 0.5), bus tone from energy within `busTone`, Sleep and Focus rules.
- [ ] **Step 4:** Run `swift test --skip tenMinutes`. Expected: all pass.
- [ ] **Step 5:** Commit: `git commit -m "Compose Lofi as the prototype does: progressions, drums, keys, bass, melody and vinyl"`.

### Task 10: The Lofi scene in the apps

**Files:**
- Create: `Resources/Scenes/lofi.json` (`kind: "music"`, `fit` all true, `symbol`, `line`, `music`, the Tempo Dial `{ "id": "tempo", "label": "Tempo", "user": { "label": "Tempo", "value": 0.5 } }`, Sections intro 8, groove 16, variation 16, breakdown 8, back 16, drift 8 bars with the prototype's energies and `next`, `purposes`, Elements with `vol`, `voices`, `tremolo` on keys, `delaySend` on melody, `sleepDb` drums 14, hats 16, keys 6, bass 9, melody 10, vinyl 3, and `art`)
- Modify: the Remix code in `Core/Sources/Common` so it leaves a music scene's tempo Dial unchanged
- Modify: `openspec/changes/add-scene-finder-and-library/specs/scene-finder/spec.md` only through the delta from Task 1; check `iOS/Home/AllScenesView.swift` and `macOS/ScenesSection.swift` show the Music group and fix them if not
- Test: `Core/Tests/ConductorTests/LofiSceneTests.swift`, `Core/Tests/RendererTests/LofiRenderTests.swift`, `Core/Tests/CommonTests/` (Remix and Mix), `TunerrUITests/MusicUITests.swift`

- [ ] **Step 1: Write the failing tests:** `lofiLoadsFromTheBundle`; `sixtySecondsOfLofiRenderWithNoDroppedNotesAndNoClipping` (offline, seeded: drop counter 0, peak below -0.3 dBFS); `lofiKicksLandWithinOneMillisecondOfTheirSteps` (onset detection on a kick-only render); `remixLeavesTheTempoDial` and `aSavedLofiMixKeepsItsTempo` (Review Focus 5); UI test `testLofiShowsUnderMusicAndPlays` (All scenes has the Music filter; Lofi opens; play becomes Pause; Tune has a Tempo row).
- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Write `lofi.json` and the art (palette, three ridges, a detail or two that move with a layer, such as a turntable that turns with the drums), and make the tests pass.
- [ ] **Step 4:** Run all checks: lint, the 700-line check, `swift test --skip tenMinutes`, both builds, and the UI tests (`TunerrUITests`) on a simulator of your own, with `-test-timeouts-enabled YES -maximum-test-execution-time-allowance 300`. Expected: all pass (known flake aside).
- [ ] **Step 5:** Save light and dark screenshots of Lofi's Home page and player to the scratchpad folder the controller names.
- [ ] **Step 6:** Commit: `git commit -m "Add the Lofi scene: music kind, Tempo in Tune, art, and an end-to-end render test"`.

### After Task 10 (controller)

- Render 60 s of the prototype in Chrome and 60 s of the app's Lofi offline, both in the groove Section, and put both on the assessment page for the owner (published from the main session).
- Install on the owner's iPhone.
- Steps 2 and 3 of the design get their own plans after the owner's verdict.

### Task 11: Amount and Distance on composed Elements

Added after the Task 10 review: design decision 7 asks for one Tune row per layer with level, Amount and Distance, and Task 3 decoded `notes` Elements with Volume only.

**Files:**
- Modify: `Core/Sources/Conductor/SceneFile.swift` (a `notes` Element decodes `amount`, `dist` and `labels` like an `events` Element and gets Amount and Distance controls)
- Modify: `Core/Sources/Conductor/SceneConductor+Music.swift` (fill `ComposerContext.amounts` from each composed Element's Amount control; pass its Distance to `NoteMap.play`)
- Modify: `Core/Sources/Renderer/Voice.swift` (a music Distance for composed voices)
- Modify: Remix in `Core/Sources/Conductor` and the saved changes in `Core/Sources/Common/Storage` as needed
- Modify: `Resources/Scenes/lofi.json` (each notes Element's default Amount, Distance and labels from `prototypes/music/lofi.html`)
- Modify: `openspec/changes/add-music-scenes/specs/music-engine/spec.md`, `specs/music-scenes/spec.md`
- Test: `Core/Tests/ConductorTests`, `Core/Tests/RendererTests`, `Core/Tests/CommonTests`, `TunerrUITests/MusicUITests.swift`

**Interfaces:**
- Consumes: `Controls` and the Amount and Distance control ids (`volume`, `amount`, `distance`), `ComposerContext.amounts`, `NoteMap.play(_:distance:)`.
- Produces: a music Distance that does not lower the level. It sets the reverb send as the prototype does (`0.03 + 0.5 × distance` for Lofi) and, only if the prototype does, a low-pass. Event Elements keep their current Distance.

- [ ] **Step 1: Write the failing tests:** `aNotesElementDecodesItsAmountDistanceAndLabels`; `theComposerGetsEachLayersAmount`; `aMusicDistanceChangesTheReverbSendNotTheDryLevel` (offline, 480-frame blocks: dry RMS within 0.5 dB between distance 0 and 1, wet RMS higher at 1); `remixMovesLofiAmountsInsideThePurposeRange` and keeps the tempo Dial; `aSavedLofiMixKeepsAmountAndDistance`; UI test: Lofi's Tune shows Amount and Distance on each layer row with the prototype's labels.
- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Implement. Also fix two comments from the Task 10 re-review: the `Composer.nextSection` doc (`Composer.swift:45`) says the pick may be any Section the Purpose allows and must have a way out; the comment on `aFirstTickMoreThanABarAfterTheStartStartsTheClockOnItsBar` (`LofiSceneTests.swift:159-160`) says it is a guard and does not reach the clock advance in `composeMusic`.
- [ ] **Step 4:** Run all checks: lint, the 700-line check, `swift test --skip tenMinutes`, both builds, the Music, Player and Settings UI tests, `openspec validate --strict add-music-scenes`. Save a light screenshot of Lofi's Tune to the scratchpad `lofi/` folder.
- [ ] **Step 5:** Commit: `git commit -m "Give Lofi's layers an Amount and a Distance in Tune, Remix and saved Mixes"`.
