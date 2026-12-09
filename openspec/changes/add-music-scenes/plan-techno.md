# Techno Implementation Plan (track C)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add the kick dip to the renderer and ship the Techno scene end to end for the owner's listening check.

**Architecture:** A composed Element can name a `dip`: each note of its source Element (the kick) dips the Element's level and lets it recover, as the prototype's sidechain does. `TechnoComposer` follows `prototypes/techno/tunerr-techno.html` on the existing music clock, composer protocol, voices, delay and compressor from step 1. Sounds whose tone follows energy are rendered at 4 brightness steps, and the composer picks one by voice name.

**Tech Stack:** Swift 6, Swift Testing, AVAudioEngine, SwiftUI; the render tool in `tools/music-render/` (Node, `playwright-core`, installed Chrome, `afconvert`).

**Spec:** `openspec/changes/add-music-scenes/design.md` and `proposal.md`. This plan covers the Techno part of step 3 of the design's order of work. Lounge and Jam are track B; Kalimba and Drift are track A.

**Order across tracks:** do the tasks in the order 1, 3, 4, 2, 5, 6. Task 2 starts only after track A's Task 5 is merged into `music`. Before Task 2, merge `music` into `music-c`. Track A adds a per-voice gain stack in `Core/Sources/Renderer/EventVoices+Layer.swift`. Build the dip as one more factor in that stack. Do not add a second gain path in `Voice.swift`. Keep the names `LevelDip`, `DipEnvelope`, `triggerDips` and `clearDips`.

**Shared render checks:** before the track branches are cut, `music` gets `Core/Tests/RendererTests/MusicRenderChecks.swift` with `render`, `voicesInUse` and `loudness` taken out of `LofiRenderTests.swift`, each taking a scene id. Use it. Do not move these helpers again.

**Branch:** `music-c`, cut from `music` after the Lo-fi fix wave merges into `music`. Merge back into `music` only after the owner's verdict. Tracks A and B run on their own branches at the same time.

## Global Constraints

- Obey `AGENTS.md`: lint with `swift format lint --strict -r -p iOS macOS Core/Sources Core/Tests Core/Package.swift TunerrUITests` (no findings), every Swift file at 700 lines or less, `xcodegen generate`, do not commit `Tunerr.xcodeproj`.
- Do not merge into `v1` or `main`. Do not push or tag. No attribution lines in commits.
- `Conductor` does not import AVFoundation. App code does not copy prototype code; the render tool runs it.
- Collisions with tracks A and B: put new engine code in new files. Do not add `Command` cases (the dip comes from the scene file). Outside new files, change only the lines each task names in `Voice.swift`, `SceneRenderer.swift`, `SceneElement.swift`, `SceneFile.swift`, `SceneFileError.swift` and `Composer.swift`. In `specs/music-scenes/spec.md` and `tasks.md`, add a Techno block after the existing blocks; do not rewrite other lines.
- Do not build what track A builds: beat timing, free timing, Sections in seconds, a low-pass per layer, the bed crossfade at a set time. Techno needs none of them.
- Techno: tempo 112 to 142 BPM, default 126; swing 0.12 (prototype default 12%); 16ths, 4 beats per bar.
- Fit: Relax yes, Focus yes, Sleep no with the reason "Too driving to fall asleep to".
- The master high-pass sweep is a non-goal. The riser plays without it.
- Short notes: Apple Lossless in CAF, 44.1 kHz. No MP3. The Techno folder is 6 MB or less (builder's call inside the 50 MB budget for all six scenes).
- Carry over from Lo-fi (its progress notes, which are not in the repository): `level = note.velocity` (the render tool already divides each file by its velocity); a release is the prototype's note-off plus 1τ of its decay; offline tests render in 480-frame blocks; Remix moves only composed Elements; size `voices` for notes scheduled up to 1 s ahead plus notes still sounding; the composer keeps the same notes for the same seed at any tick size.

## Review Focus

1. Peak at 142 BPM with every Amount at 1: no note is dropped and nothing clips. Test in Task 6.
2. Pause and Play while kicks are scheduled ahead: after Play, bass and chords come back at full level and dip only under new kicks. Test in Task 2.
3. Focus for 30 minutes: only Groove and Stripped play, with no crash and no riser. Test in Task 5.
4. A Tempo change in the breakdown: the riser still ends on the drop's bar line when the change lands before the build, and within one bar's tempo difference when it lands inside the build. Test in Task 4.
5. An Amount moved in the middle of a bar: the layer's pattern changes on the next bar line, and no step is composed twice. Test in Task 4.

---

### Task 1: Spec deltas and rulings

**Files:**
- Modify: `openspec/changes/add-music-scenes/specs/music-engine/spec.md` (ADDED: Level dip)
- Modify: `openspec/changes/add-music-scenes/specs/music-scenes/spec.md` (a Techno block after the Lo-fi block)
- Modify: `openspec/changes/add-music-scenes/design.md` (decisions 5 and 6: rulings below)
- Modify: `openspec/changes/add-music-scenes/tasks.md` (a "Techno (track C)" section mirroring Tasks 2 to 6)
- Create: `openspec/changes/add-music-scenes/plan-techno.md` (this plan)

- [ ] **Step 1:** Write the music-engine requirement "Level dip": a composed Element MAY name a source Element, a depth, a hold and a recovery; each note of the source sets the Element's gain to the depth at the note's time, holds it, then recovers toward 1 with the recovery as time constant; a later note restarts the dip; Play after a pause starts with no dip. Scenario "Kick dip": bass with depth 0.35, hold 0.02 s and recovery 0.07 s is about 9 dB lower 10 ms after a kick and within 0.5 dB of its level 0.25 s after it.
- [ ] **Step 2:** Write the music-scenes requirements for Techno, each with a scenario: Techno scene (kind Music; layers kick, hats, clap, perc, bass, chords, acid; Sections intro, groove, stripped, lift, peak and breakdown of 16, 16, 16, 16, 16 and 8 bars); Techno fit (Relax and Focus; in Sleep the stream has no Techno page and the player says "Too driving to fall asleep to"); Techno tempo (112 to 142 BPM, default 126, next bar line, Remix keeps it, a saved Mix keeps it); Techno layers in Tune (Busy and Space with the defaults of Task 5); Techno in Relax (every Section can occur); Techno in Focus (only Groove and Stripped, no crash and no riser); Techno listening check (owner's verdict before `music-c` merges into `music`).
- [ ] **Step 3:** In `design.md`, record these rulings. Decision 5: a sound with brightness steps renders one voice per step, named `<voice>-b<n>` with n from 0 (dullest) to 3, and the composer picks the voice; acid slides render as the prototype's longer slide note with no glide. Decision 6: the kick dip is set per Element in the scene file (`dip`), not by a command; the renderer applies it at its 10 ms ramp step, so the dip triggers one step early and its bottom lands about 10 ms after the kick (the prototype's starts on the sample). The hat cut-off needs no renderer work: the composer sets `Note.release` of an open hat to the time of the next hat, with the existing 30 ms release; only Jam uses it (`jam.html:443`), so track B does it; Techno and Lo-fi hats ring out as in their prototypes.
- [ ] **Step 4:** Add the Techno section to `tasks.md` and save this plan as `plan-techno.md`.
- [ ] **Step 5:** Run `openspec validate --strict add-music-scenes`. Expected: valid.
- [ ] **Step 6:** Commit: `git commit -m "Spec the kick dip and the Techno scene"`.

### Task 2: Kick dip

**Files:**
- Create: `Core/Sources/Conductor/LevelDip.swift`
- Modify: `Core/Sources/Conductor/SceneElement.swift` (one stored property `dip`)
- Modify: `Core/Sources/Conductor/SceneFile.swift` (decode `dip` on an element, next to `tremolo`)
- Modify: `Core/Sources/Conductor/SceneFileError.swift` (scene-level check of `dip.by`, next to the composed-Element checks)
- Create: `Core/Sources/Renderer/DipEnvelope.swift`
- Create: `Core/Sources/Renderer/SceneRenderer+Dips.swift`
- Modify: `Core/Sources/Renderer/Voice.swift` (`EventVoices`: `var dip = DipEnvelope()`; `level(at:)` multiplies by `dip.gain(at:)`)
- Modify: `Core/Sources/Renderer/SceneRenderer.swift` (set each `EventVoices.dip.setup` from `element.dip` where the voices are made; call `triggerDips(for:)` in the `.play` case; call `clearDips()` in `resumeEngine()` next to the voice stop)
- Test: `Core/Tests/ConductorTests/LevelDipFileTests.swift`, `Core/Tests/RendererTests/DipTests.swift`

**Interfaces:**
- Produces:
  - `public struct LevelDip: Equatable, Sendable { public var source: String; public var depth: Double; public var hold: Double; public var recovery: Double }` (depth is the gain at the bottom, 0...1; hold and recovery in seconds)
  - `SceneElement.dip: LevelDip?`
  - JSON on a `notes` or `events` Element: `"dip": {"by": "kick", "depth": 0.35, "hold": 0.02, "recovery": 0.07}`
  - `struct DipEnvelope { var setup: LevelDip?; mutating func trigger(at time: Double); func gain(at time: Double) -> Double; mutating func prune(before time: Double); mutating func clear() }`
  - `extension SceneRenderer { func triggerDips(for event: EventPlay); func clearDips() }`

`gain(at:)` takes the latest trigger at or before `time`: 1 before any trigger; `depth` up to `trigger + hold`; then `1 - (1 - depth) × exp(-(time - trigger - hold) / recovery)`. Triggers arrive up to 1 s ahead, so keep them sorted; `prune(before:)` drops all but the latest trigger at or before the time, and runs from `EventVoices.step`.

- [ ] **Step 1: Write the failing tests:**
  - `aDipDecodesOnANotesElement` (the JSON above round-trips to `LevelDip(source: "kick", depth: 0.35, hold: 0.02, recovery: 0.07)`)
  - `aDipFromAnUnknownElementIsRejected` (`SceneFileError.unknownName("snare", place: "elements[1].dip.by")`)
  - `aDipOnABedIsRejected` and `aDipWithDepthAboveOneOrNoRecoveryIsRejected` (`invalidValue(place: "elements[1].dip")`)
  - `aDipHoldsThenRecoversWithItsTimeConstant` (unit, `DipEnvelope`: trigger at 1.0; `gain(0.99) == 1`; `gain(1.01) == 0.35`; `abs(gain(1.09) - (1 - 0.65 × exp(-1))) < 1e-9`)
  - `aLaterKickRestartsTheDip` (triggers at 1.0 and 1.05: `gain(1.06) == 0.35`)
  - `aKickDipsTheBassByAbout9dBAndItRecovers` (offline, 480-frame blocks at 48 kHz: a bass Element with the dip plays a 2 s steady 100 Hz test tone at 0.5 s; the kick Element plays a silent clip at 1.0 s; 10 ms RMS from 1.01 to 1.02 s is at least 8 dB under the RMS from 0.9 to 0.98 s; RMS from 1.25 to 1.27 s is within 0.5 dB of it)
  - `aDipFollowsOnlyItsSource` (a hats play at 1.0 s leaves the bass RMS within 0.1 dB)
  - `playAfterPauseStartsWithNoDip` (Review Focus 2: a kick play scheduled at 1.5 s, pause at 1.0 s, Play; the bass RMS from 1.5 to 1.6 s is within 0.5 dB of before)
- [ ] **Step 2:** Run `swift test --filter "LevelDipFileTests|DipTests"` in `Core/`. Expected: FAIL, `LevelDip` not found.
- [ ] **Step 3:** Implement. `triggerDips(for:)` calls `trigger(at: event.time)` on every `EventVoices` whose `dip.setup?.source == event.element`. Reject `dip` on `bed` and `noise` Elements at load, as `tremolo` is.
- [ ] **Step 4:** Run `swift test --skip tenMinutes` in `Core/`. Expected: all pass, except the known flakes `inRealTimeAnEventStartsAtItsTimeWhenRendersRunAfterTheClockReading` and the forest-to-ocean crossfade, which must pass alone.
- [ ] **Step 5:** Commit: `git commit -m "Dip an Element's level under each note of another, for the Techno kick"`.

### Task 3: Render the Techno voices

**Files:**
- Create: `tools/music-render/adapters/techno.mjs` (`page = "techno/tunerr-techno.html"`, `setup`, `notes`, `beds = []`)
- Create: `Resources/Audio/techno/*.caf`, `manifest.json`
- Modify: `tools/music-render/README.md` (Techno line)

**Interfaces:**
- Produces these sources (voice in brackets when it differs from the source):

| Layer | Sources | Prototype |
|---|---|---|
| kick | `kick` | `voiceKick` 255 |
| hats | `hat-1` to `hat-4` (4 takes of the closed hat, each its own voice); `hat-open-b0` to `-b3` at energy 0.2, 0.45, 0.7, 0.95 | 263, 325 |
| build | `crash`; `riser-112`, `riser-126`, `riser-142` (32 steps at that tempo, plus 0.02 s, no start trim) | 317 |
| clap | `clap-1`, `clap-2` (2 takes) | 268 |
| perc | `rim`, `tom-0`, `tom-3`, `tom-7` | 297 |
| bass | `bass-b<n>-<midi>-v<65 or 95>` [`bass-b<n>`], midi 29, 33, 37, 41, 45, 49; base cutoff 160, 270, 450, 750 Hz | 276 to 286 |
| stab | `stab-am7-b<n>`, `stab-fmaj7-b<n>`, `stab-dm7-b<n>` at energy 0.2, 0.45, 0.7, 0.95 | 287 |
| acid | `acid-b<n>-<midi>-v<60 or 100>` [`acid-b<n>`], midi 53, 57, 61, 65, 69, 73, 77; base cutoff 400, 800, 1500, 2800 Hz; rendered as a slide note with no glide | 304 to 314 |

The adapter sets the page globals before each call and restores them after: `energy`, `bar`, `step`, `chordIdx`, the `PROG` entry's `root` (so root + note gives the reference pitch), and the `#tempo` input at 112 (the longest bass and acid notes). For a base cutoff, override `bassCutoff`, and set `energy` and the sine phase in `voiceAcid` so that its `cut` equals the step. For `riser` and `crash`, point the page's `bus` at the layer input and `reverb` at an unconnected gain, as they write to the bus. Every voice renders dry.

- [ ] **Step 1:** Write the adapter from the table, citing the prototype lines in comments.
- [ ] **Step 2:** Run `node render.mjs techno --prototypes <main checkout>/prototypes` in `tools/music-render/`. Expected: 135 sources and a printed folder size.
- [ ] **Step 3:** Check: every file decodes with `afinfo`; every note's first sample above -60 dBFS is within 1 ms of its start (the tool checks); the folder is 6 MB or less; `hat-1` to `hat-4` differ.
- [ ] **Step 4:** Commit: `git commit -m "Render the Techno prototype's voices to files with its own code"`.

### Task 4: TechnoComposer

**Files:**
- Create: `Core/Sources/Conductor/Composers/TechnoComposer.swift` (state, `compose`, Sections, energy, chords, fills, the build)
- Create: `Core/Sources/Conductor/Composers/TechnoComposer+Patterns.swift` (step chances, generate, mutate)
- Create: `Core/Sources/Conductor/Composers/TechnoComposer+Voices.swift` (brightness steps, voice names, releases, velocity wander)
- Modify: `Core/Sources/Conductor/Composer.swift` (one line: `case "techno": TechnoComposer()`)
- Test: `Core/Tests/ConductorTests/TechnoComposerTests.swift`

**Interfaces:**
- Consumes: `Composer`, `ComposerContext`, `ComposerOutput`, `Note`, `MusicClock`, `SeededGenerator`, `MusicTheory` helpers; the voice names of Task 3.
- Produces: `struct TechnoComposer: Composer`. Layer ids: `kick`, `hats`, `clap`, `perc`, `bass`, `stab`, `acid`. `nextSection` returns nil (the prototype picks at random from `next`, line 376). `busTone` stays nil.

Rules, each cited in a short comment: `PROG` 141 to 146 (chord index 0 and 1 Am7, 2 Fmaj7, 3 Dm7; bass and acid follow the root); Section parts and the build flag 159 to 166, held in the composer by Section id, with energy from the scene file; busy = Amount plus `(energy - 0.55) × 0.7`, clamped (169); step chances 182 to 200; at least one stab per bar (205, 209); energy eases by 0.6 at a Section start and 0.5 each bar (361, 378); a part other than kick sits out with chance 0.15 and acid joins lift with chance 0.4 (364, 365); a crash when the energy target rises by more than 0.15, not on the first Section of a run (369); the chord moves at each Section start and every 8 bars (370, 380); mutate 1 to 3 steps every 4 bars (207, 379); the clap plays the last bar of a Section without build (382) and fills steps 12 to 15 with the kick silent after step 12 (337, 342, 343); the build's clap roll over the last 2 bars (336, 341) with the riser (381); velocity × (0.9 to 1.1) and every note but the kick ±2 ms (345); each layer's level wanders ±1.5 dB, applied to velocity (389, 390).

Brightness picks (nearest in log frequency for cutoffs, nearest value for energy): bass base cutoff `(140 + 420 × energy) × (0.6 + 0.8 × (0.5 + 0.5 × sin((bar + step / 16) / 32 × 2π)))` (276); acid `300 + 2600 × energy × (0.5 + 0.5 × sin((bar + step / 16) / 12 × 2π))` (310); stab and open hat by energy (289, 266). Releases: bass `t + 0.6 × dur + 0.03` with `dur = 0.85 × stepSeconds` (278, 283); acid `t + 0.7 × dur + 0.02` with `dur = stepSeconds × (slide ? 1.9 : 0.7)` (305, 312); every other note rings out. Riser: at the build's bar `end - 2`, the shortest `riser-*` file at least as long as the time to the drop (a file lasts `32 × 60 / (4 × tempo in its name)` seconds), released at the drop's bar line, computed from `clock.time(ofStep:)` when the window reaches that bar. An Amount that moved since a layer's last generate regenerates that layer on the next bar line.

- [ ] **Step 1: Write the failing tests** (seeded `SeededGenerator`, a `MusicClock` at 126 BPM, swing 0.12, windows of one tick unless named):
  - `aGrooveBarHasAKickOnEveryBeatAndClapsOnTwoAndFour` (kick on steps 0, 4, 8, 12; clap on 4 and 12; 182, 188)
  - `hatsOpenOnTheOffbeatEighths` (an open hat on steps 2, 6, 10, 14 of every bar with hats; 185)
  - `bassNeverPlaysOnABeatAndFollowsTheChordRoot` (midi in root + {0, 7, 10, 12}; 194)
  - `acidPlaysTwoOctavesAboveTheRootAndSlidesLastLonger` (midi in root + 24 + {0, 3, 7, 10, 12, 15}; slide release later than a plain note's; 199, 305)
  - `everyBarWithChordsHasAStab` (205)
  - `introPlaysOnlyKickHatsAndPercAndTheBreakdownHasNoKick` (160, 165)
  - `aSectionStartMakesNewPatternsAndMutationChangesAtMostThreeStepsEveryFourBars` (203, 207, 379)
  - `theChordMovesEveryEightBarsAndAtEachSectionStart` (370, 380)
  - `theLastBarOfASectionHasAClapFill` (claps on 12 to 15 with rising velocity, no kick on 13 to 15; 342, 343)
  - `theBreakdownBuildsAClapRollAndARiserThatEndsOnTheDrop` (the riser's release equals `clock.time(ofStep: end × 16)` within 1 ms; 341, 381)
  - `aTempoChangeBeforeTheBuildKeepsTheRiserOnTheDrop` (Review Focus 4: set 142 BPM two bars before the build; the release is on the drop line within 1 ms)
  - `aRisingSectionStartsWithACrashButTheFirstSectionDoesNot` (369)
  - `brightnessFollowsEnergyAndTheSlowSine` (bass, acid, stab and open-hat voices match the formulas at energy 0.2 and 0.95)
  - `theKickIsOnItsStepAndOtherNotesWithinTwoMilliseconds` (345)
  - `velocitiesWanderWithinOneAndAHalfDecibels` (390)
  - `aNewAmountChangesThePatternOnTheNextBarLine` (Review Focus 5: Amount set at step 5; steps 6 to 15 unchanged, the next bar differs; no step twice)
  - `notesStayInsideTheWindowInTimeOrderAtAnyTickSize` (same seed, ticks of 0.02 s and 0.1 s: same voices, pitches and times)
  - `remixChangesThePatternsButNotTheChords`
- [ ] **Step 2:** Run `swift test --filter TechnoComposerTests` in `Core/`. Expected: FAIL.
- [ ] **Step 3:** Implement. Use one random draw order per step that does not depend on the window, as `LofiComposer` does. Read Section length from `context.sectionEndBar`; a riser already sent keeps its release if Remix shortens the Section.
- [ ] **Step 4:** Run `swift test --skip tenMinutes` in `Core/`. Expected: all pass (known flakes aside).
- [ ] **Step 5:** Commit: `git commit -m "Compose Techno as the prototype does: step patterns that mutate, sections, fills and the build"`.

### Task 5: The Techno scene in the apps

**Files:**
- Create: `Resources/Scenes/techno.json`
- Test: `Core/Tests/ConductorTests/TechnoSceneTests.swift`, `Core/Tests/ConductorTests/TechnoManifestTests.swift`, `Core/Tests/CommonTests/TechnoCatalogTests.swift`, `TunerrUITests/MusicUITests.swift` (one more test)

`techno.json`: `kind: "music"`, `symbol` (an SF Symbol such as `hifispeaker`), `line`, `sub`, `fit` `{"relax": true, "focus": true, "sleep": "Too driving to fall asleep to"}`, `start: "intro"`, `space` `{"seconds": 2.2, "decay": 3.5, "wet": 1}` (impulse at line 222). `music`: `{"composer": "techno", "tempo": [112, 142], "tempoDial": "tempo", "stepsPerBeat": 4, "beatsPerBar": 4, "swing": 0.12, "delay": {"steps": 3, "feedback": 0.38, "cutoff": 2500}, "compressor": {"threshold": -14, "headroom": <Task 6>, "attack": 0.005, "release": 0.15}, "distance": {"send": [0.04, 0.64], "cutoff": [18000, 2700]}, "outputDb": <Task 6>}` (lines 218, 236, 238, 249, 250). Tempo Dial value 0.4667 with the 31 words "112 BPM" to "142 BPM". Sections and `next` lists as lines 160 to 165 (duplicates keep the weights), bars 16, 16, 16, 16, 16 and 8, a short `note` each. `purposes`: `{"focus": ["groove", "stripped"]}`; no Sleep list.

Elements (all `notes`, labels Busy and Space; `vol`, `amount`, `dist` from line 148 to 154): kick 0.8, 0.2, 0.05; hats 0.5, 0.5, 0.25; build, the crash and risers in their own Element with no Tune row, which Remix does not move (the prototype sends them to the bus); clap 0.5, 0.3, 0.45; perc 0.45, 0.4, 0.4; bass 0.65, 0.5, 0.1 with `dip` (by kick, 0.35, 0.02, 0.07; line 260); stab named Chords 0.45, 0.4, 0.6 with the same `dip` and `delaySend` [0.45, 0.45]; acid 0.4, 0.5, 0.35. `levelDb` maps from the render tool. Start `voices` at 8 each; Task 6 sizes them.

Art: a palette from the prototype's colors (ink #101517, teal #2f6470, signal #c06a2b), three ridges of a warehouse roofline, and details that move with a layer: a speaker stack that pulses with the kick, and a light that pulses with the chords.

- [ ] **Step 1: Write the failing tests:** `technoLoadsFromTheBundle`; `theRenderedTechnoManifestDecodesWithEveryFileInTheFolder`; `everyBrightnessVoiceTheComposerPicksIsInTheScene` (all four steps for bass, acid, stab chords, open hat, and the three risers); `technosTempoReadsInBeatsPerMinute` ("126 BPM" at the default); `technosBassAndChordsDipUnderTheKick` (both decode `LevelDip(source: "kick", depth: 0.35, hold: 0.02, recovery: 0.07)`; the audio is covered by Task 2, because the kick and the bass share the low band and a scene render cannot separate them); `inFocusTechnoPlaysOnlyGrooveAndStrippedWithNoCrashOrRiser` (Review Focus 3: 30 minutes seeded); `inRelaxTechnoReachesEverySection`; `technoIsNotInTheSleepStreamAndSaysWhy` (`SceneCatalog`: `unfitReason(.sleep) == "Too driving to fall asleep to"`); `remixLeavesTechnosTempo`; UI test `testTechnoShowsUnderMusicAndPlays` (the Music filter lists Techno; it opens; Play becomes Pause; Tune shows Tempo and the Chords row with Busy and Space).
- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Write `techno.json` and the art, and make the tests pass.
- [ ] **Step 4:** Run lint, the 700-line check, `swift test --skip tenMinutes`, both builds, and the Music UI tests on a simulator of your own with `-test-timeouts-enabled YES -maximum-test-execution-time-allowance 300`. Expected: all pass (known flakes aside).
- [ ] **Step 5:** Save light and dark screenshots of Techno's Home page and player to the scratchpad folder the controller names.
- [ ] **Step 6:** Commit: `git commit -m "Add the Techno scene: tempo, layers with the kick dip, Focus on the groove, and art"`.

### Task 6: Techno render checks and levels

**Files:**
- Create: `Core/Tests/RendererTests/TechnoRenderTests.swift` (reuse the Lo-fi helpers; if another track has moved them into a shared file, use that file)
- Modify: `Resources/Scenes/techno.json` (`voices`, `headroom`, `outputDb`)
- Modify: `openspec/changes/add-music-scenes/design.md` (decision 6: Techno's measured headroom)

- [ ] **Step 1: Write the failing tests:**
  - `technoVoicePoolsHoldEveryNoteForHalfAnHour` (arguments Relax and Focus × tempo Dial 0, 0.5, 1, every Amount at 1: dropped count 0; Review Focus 1)
  - `sixtySecondsOfTechnoPeakRenderWithNoDroppedNotesAndNoClipping` (offline, seeded, 142 BPM in Peak: drops 0, peak below -0.3 dBFS)
  - `technoKicksLandWithinOneMillisecondOfTheirSteps` (onset detection on a kick-only render)
  - `technosCompressorLowersALoudSine` (as the Lo-fi test: a sine 12 dB over -14 dB loses 6 to 10 dB; one 6 dB under changes by less than 0.5 dB)
  - `technosGroovePlaysAsLoudAsForest` (150 Hz-cut RMS of Groove in Relax within 2 dB of Forest, as `lofisGroovePlaysAsLoudAsForest`)
- [ ] **Step 2:** Run them. Expected: FAIL where the values are still placeholders.
- [ ] **Step 3:** Set each `voices` to the measured worst case plus 2; set `headroom` to the whole dB value whose loss on the 12 dB-over sine is nearest 9 dB (the prototype's ratio 4); set `outputDb` from the loudness test.
- [ ] **Step 4:** Run all checks: lint, the 700-line check, `swift test --skip tenMinutes`, both builds, `openspec validate --strict add-music-scenes`. Expected: all pass (known flakes aside).
- [ ] **Step 5:** Commit: `git commit -m "Size Techno's voices and set its compressor and level from measurements"`.

### After Task 6 (controller)

- Render 60 s of the prototype in Chrome and 60 s of the app's Techno offline, both in Groove and in Peak, RMS-matched, and put them on the assessment page for the owner (published from the main session). Say on the page that the master high-pass sweep under the riser is left out, and that the chords' echoes do not dip under the kick (the prototype's echo returns through the dip).
- Install on the owner's iPhone. Send the Task 5 screenshots.
- Merge `music-c` into `music` only after the owner's verdict and art approval.
