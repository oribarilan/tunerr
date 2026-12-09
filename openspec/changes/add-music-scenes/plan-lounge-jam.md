# Lounge and Jam Implementation Plan (track B)

These rulings made during the work supersede this plan where they differ: no composer level wander, the Mix tests in `MusicMixTests`, the open hat's release at the nominal step time, and 5 ms and 10 ms timing tolerances.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship the Lounge and Jam music scenes end to end on the step-1 music engine, each ready for the owner's listening check and art review.

**Architecture:** Each scene gets an adapter for the render tool, which renders the prototype's own voices to files; a composer that follows the prototype bar by bar, as `LofiComposer` does; and a scene file with art. Track B adds no engine part: everything the two prototypes need maps onto the clock, `Note.release`, the level wobble, the delay send, the bus tone, the compressor and the music Distance that Lo-fi built.

**Tech Stack:** Swift 6, Swift Testing, AVAudioEngine, SwiftUI; Node with `playwright-core` driving Chrome for `tools/music-render`; `afconvert`.

**Spec:** `openspec/changes/add-music-scenes/design.md` and `proposal.md`, step 3 of the order of work, Lounge and Jam only. Techno (kick dip) and Kalimba and Drift (step 2) are in other plans. Prototypes: `prototypes/music/lounge.html` and `prototypes/music/jam.html` in `prototypes/` of the main checkout (untracked on purpose).

**Shared render checks:** before the track branches are cut, `music` gets `Core/Tests/RendererTests/MusicRenderChecks.swift` with `render`, `voicesInUse` and `loudness` taken out of `LofiRenderTests.swift`, each taking a scene id. Use it. Do not move these helpers again.

**Branch:** `music-b`, cut from `music` after the Lo-fi fix wave has merged into `music`, in a worktree of its own. The controller merges `music-b` into `music` after the owner approves each scene (Lounge can merge before Jam). Do not merge into `v1` or `main`. Do not push or tag.

## Global Constraints

- Obey `AGENTS.md`: `swift format lint --strict -r -p iOS macOS Core/Sources Core/Tests Core/Package.swift TunerrUITests` with no findings; every Swift file at 700 lines or less; `xcodegen generate`; do not commit `Tunerr.xcodeproj`.
- No engine changes: do not edit `Core/Sources/Renderer/`, `MusicClock.swift`, `SceneConductor*.swift`, `NoteMap.swift`, `MusicSetup.swift` or `Command.swift`. If a task seems to need one, stop and report it.
- `Conductor` does not import AVFoundation. App code does not copy prototype code; the render tool runs it.
- Short notes: Apple Lossless in CAF, 44.1 kHz, mono. No MP3. Each scene's folder at 8 MB or less (the render tool checks). All six scenes together at 50 MB or less.
- A note's `release` is the prototype's note-off time plus one time constant of its release, minus the renderer's 30 ms fade (ledger ruling, Lo-fi Task 9).
- Tempo is the user's Dial inside the prototype's range, with one word per BPM; Remix leaves it; a saved Mix keeps it. Swing stays at the prototype default.
- Sleep uses the engine's settle (1200 s), not the prototypes' 1800 s.
- Both scenes fit Relax, Focus and Sleep (design decision 8).
- Each scene plays within 2 dB of Forest by the Lo-fi loudness measure (150 Hz high-pass RMS, groove, Relax), set with `music.outputDb`.
- In music scenes, Remix moves only composed Elements (levels, Amounts) and patterns; beds keep their Volume.
- Each composer rule cites the prototype line it follows in a short comment.
- Shared files that tracks A and C may also touch: `Composer.swift` (`Composers.make`), `MusicTheory.swift`, `BundledScenes.swift` (`sceneIDs`), `tasks.md`, `specs/music-scenes/spec.md`, `MusicUITests.swift`. Add to them; do not reorder or rewrite what is there.
- Build `ComposerOutput` with `notes` and `busTone` only. If a later merge adds fields, follow the merged Interfaces.
- No attribution lines in commits.

## Review Focus

1. Purpose changes to Sleep in the middle of a Jam solo or trade: the lead stops at the next Section, the next Section follows Sleep's path, and no note is written twice or before its window. Test in Task 8.
2. A Jam open hat on the last steps of a bar before a fill, a Section change or `hits`: it always gets a release at the next hat it meets, and never rings its full 0.32 s over a closed hat. Test in Task 7.
3. Tempo Dial at either end (Lounge 110 and 140, Jam 92 and 112) for 30 minutes in each Purpose: no dropped note, and the Lounge brush sweep uses the take whose length is nearest the beat. Tests in Tasks 3, 4 and 9.
4. Remix in the middle of a Jam Section: patterns change, the vamp stays, and outside `trade` and `hits` at most one lead plays a bar. Test in Task 8.
5. A tick window that splits a guitar strum or a keys roll (notes 4 to 16 ms apart, humanized a few ms off the step): each note plays once and none starts before its window. Window-size tests in Tasks 3 and 7.

---

### Task 1: Spec deltas and task list

**Files:**
- Modify: `openspec/changes/add-music-scenes/specs/music-scenes/spec.md` (add the Lounge and Jam requirements after Lo-fi's)
- Modify: `openspec/changes/add-music-scenes/design.md` (rulings, below)
- Modify: `openspec/changes/add-music-scenes/tasks.md` (a new heading "Lounge and Jam (track B)")
- Create: `openspec/changes/add-music-scenes/plan-lounge-jam.md` (a copy of this plan)

- [ ] **Step 1:** Write the Lounge requirements with scenarios, as Lo-fi's are written: scene (kind Music; brushes, rim, guitar, bass, vibes; Sections intro, verse, bridge, solo, calm, hush of 4, 12, 8, 12, 8 and 8 bars, where a Lounge bar is two 4/4 bars of eighth notes, lounge.html:208-216, 228); fit; tempo (110 to 140 BPM, default 124, lounge.html:120); layers in Tune (Brushes Busy 0.4 Room 0.3, Rim Busy 0.3 Room 0.3, Guitar Comping 0.5 Room 0.25, Bass Walk 0.35 Room 0.15, Vibes Phrases 0.45 Space 0.45, lounge.html:199-203); layer Distance (send `0.04 + 0.55 × Distance`, low-pass `18000 × 0.12^Distance` Hz, lounge.html:376-377); Remix and saved Mixes; Relax (whole arc; rim or vibes sit out a Section now and then; a brush fill, a stop or a count-in on a Section's last bar, lounge.html:530, 561-574); Focus (verse and bridge, at least 16 bars, energy 0.44 to 0.56, lounge.html:218, 512, 524); Sleep (verse, calm, hush by thirds of the settle and stays in hush; the drums stop in Sections that start after settle 0.5; energy never rises, lounge.html:506, 513, 519, 531); listening check.
- [ ] **Step 2:** Write the Jam requirements the same way: scene (drums, bass, clav, keys, guitar, horn; Sections groove 16, solo 16, trade 16, breakdown 8, hits 4, simmer 16 bars, jam.html:215-222); fit; tempo (92 to 112 BPM, default 100, jam.html:119); layers in Tune (Drums Busy 0.5 Room 0.2, Bass Moves 0.5 Depth 0.1, Clav Chops 0.5 Space 0.3, Keys Swell 0.4 Wash 0.5, Guitar Licks 0.5 Echo 0.35, Horn Blow 0.5 Hall 0.45, jam.html:195-200); layer Distance (send `0.04 + 0.6 × Distance`, low-pass `18000 × 0.15^Distance` Hz; the guitar's Echo sets its delay send to `0.05 + 0.4 × Distance`, jam.html:411-413); open hat (a new hat ends a ringing open hat, jam.html:443); Remix and saved Mixes (Remix keeps the vamp); Relax; Focus (groove, solo, trade; energy 0.45 to 0.60, jam.html:226, 625, 663); Sleep (simmer after the first Section and stays; energy never rises, jam.html:582, 626); listening check.
- [ ] **Step 3:** In `design.md`, record these rulings under decisions 5 and 6. The hat cut-off needs no renderer part: the composer sets an open hat's `release` to the time of the next hat, which is the use that decision 6 names for the release. Vibrato and pitch bends render into separate voices (`guitar-vib`, `guitar-bend1`, `horn-fall-55` and so on), one per shape, because they depend on note length. Sounds whose take varies per hit and repeat every beat (the Lounge brush sweep) render two takes as two voices. Jam's 2 BPM tempo drift is not in this step; it waits for a composer tempo output in the engine (the controller put it in the backlog).
- [ ] **Step 4:** Add the "Lounge and Jam (track B)" checklist to `tasks.md`, mirroring Tasks 2 to 9 of this plan, and copy this plan into the change folder.
- [ ] **Step 5:** Run `openspec validate --strict add-music-scenes`. Expected: valid (say so if the CLI is missing).
- [ ] **Step 6:** Commit: `git commit -m "Spec the Lounge and Jam scenes"`.

### Task 2: Render the Lounge voices

**Files:**
- Create: `tools/music-render/adapters/lounge.mjs`
- Modify: `tools/music-render/README.md` (list the scene)
- Create: `Resources/Audio/lounge/*.caf`, `manifest.json`
- Test: `Core/Tests/ConductorTests/LoungeManifestTests.swift` (as `LofiManifestTests.swift`)

**Interfaces:**
- Consumes: the adapter contract of `adapters/lofi.mjs` (`page`, `setup`, `notes`, `beds`; `play(layer, spec)` gets `{ in, delayIn }`; files are divided by `velocity`).
- Produces these sources (layer: voice, files):
  - `brushes`: `kick` (v 0.6); `tap` at v 0.3 and 0.7 (`tap-v30`, `tap-v70`; its decay follows v, lounge.html:391); `sweep-110a`, `sweep-110b`, `sweep-124a`, `sweep-124b`, `sweep-140a`, `sweep-140b` (v 1, length one beat at that tempo, lounge.html:394-399).
  - `rim`: `rim` (v 0.7).
  - `guitar`: `guitar-40` to `guitar-72` every 4 semitones (v 1, 1.2 s, the string variant 0 of `ksBuffer`), through the guitar body EQ (peaking 180 Hz +5 dB Q 1.2, high shelf 3000 Hz -7 dB, lounge.html:359-362), which the adapter builds in front of `layer.in`.
  - `bass`: `bass-36` to `bass-52` every 4 (v 1, hold 5 steps at 110 BPM × 0.92, file 0.4 s longer, lounge.html:447-458).
  - `vibes`: `vibes-66` to `vibes-86` every 4 (v 1, hold 16 steps at 110 BPM, file 1.6 s longer, lounge.html:460-470).
  - No beds. Dry voices only; the vibes motor tremolo is not rendered.

- [ ] **Step 1: Write the failing test** `theRenderedLoungeManifestDecodesWithEveryFileInTheFolder` (copy of the Lofi one, for `lounge`).
- [ ] **Step 2:** Run `swift test --filter LoungeManifestTests` in `Core/`. Expected: FAIL (no folder).
- [ ] **Step 3:** Write the adapter. `setup` replaces `window.AudioContext` as Lofi's does and calls `initAudio()`. Each `play` calls the prototype's own voice function (`voiceKick`, `voiceTap`, `voiceSweep`, `voiceRim`, `pluckNote`, `voiceBass`, `voiceVibes`).
- [ ] **Step 4:** Run `node render.mjs lounge` in `tools/music-render/`. Expected: "All checks passed" and a size under 8 MB (estimate about 1.5 MB). Paste the printed `levelDb` maps into the scene file in Task 4.
- [ ] **Step 5:** Run the manifest test. Expected: PASS.
- [ ] **Step 6:** Commit: `git commit -m "Render the Lounge prototype's voices with its own code"`.

### Task 3: LoungeComposer

**Files:**
- Create: `Core/Sources/Conductor/Composers/LoungeComposer.swift` and `LoungeComposer+Patterns.swift` (each under 400 lines)
- Create: `Core/Sources/Conductor/Composers/LevelWander.swift`
- Modify: `Core/Sources/Conductor/Composers/MusicTheory.swift` (add `ChordQuality.sevenSharp11`, tones `[4, 6, 10, 14]`, lounge.html:165)
- Modify: `Core/Sources/Conductor/Composer.swift` (`case "lounge": LoungeComposer()`)
- Test: `Core/Tests/ConductorTests/LoungeComposerTests.swift`, `LevelWanderTests.swift`

**Interfaces:**
- Consumes: `Composer`, `ComposerContext`, `ComposerOutput`, `Note`, `MusicTheory.voicing(of:after:in:using:)`, `Chord`, `RandomNumberGenerator.uniform()`; the voices of Task 2.
- Produces:
  - `public struct LoungeComposer: Composer`, on a clock of 2 steps per beat and 8 beats per bar, so that one clock bar is the prototype's 16-step cycle (lounge.html:228).
  - `struct LevelWander: Sendable` with `mutating func gain(at time: Double, using: inout some RandomNumberGenerator) -> Double`: every 2 to 7 s a new target from -1.5 to +1.5 dB, approached with a time constant from 1 to 3 s (lounge.html:588-590, jam.html:721). One per layer; it multiplies each note's velocity. (Lo-fi leaves this out; that is a backlog item, not this plan.)

Rules to follow, by prototype line: the key (C, F, Bb, Eb or G) and the home progression are picked once (167, 222); one chord per 4/4 bar, two per cycle, voiced in 52...74 by least movement (182-195, 317-327); the tritone substitution at 0.1 in Focus, 0.5 in a solo, else 0.3 (319-320); the next chord is voiced early so the guitar can anticipate it, also across a Section change (327, 561-567); patterns per layer from the Amount pushed by energy and pulled down by the settle (225, 236-276), new ones at each Section, 1 to 3 steps changed every second cycle (271-275, 554); vibes phrases with rests (278-314); fills on the last cycle in Relax only (481-484, 568-574); the brush sweep on every even step (478); energy easing 0.6 at a Section start and 0.5 per cycle (510-520); the layer level for energy, `edb` brushes (-5, 1), rim (-3, 0), guitar (0, 0), bass (-1, 1), vibes (-1, 1), folded into velocity as Lofi does (199-203, 576); parts sit out in Relax at 0.12 (530); Sleep stops the drums for Sections that start after settle 0.5 (531); Sleep path (506); bus tone a steady 11000 Hz (346). Releases: guitar `t + dur + 0.06 - 0.03` (436), bass the same (453), vibes `t + dur + 0.3 + 0.15 - 0.03` (467). Timing humanized ±4 ms (486); strum gaps 4 to 10 ms (443); the tap 4 ms after the kick (487). The brush sweep uses the take whose tempo (110, 124, 140) is nearest, a random one of its two.

- [ ] **Step 1: Write the failing tests** (seeded `SeededGenerator`, a `MusicClock` at 124 BPM, 2 steps per beat, 8 beats per bar, swing 0.06):
  - `theRimPlaysTheBossaClaveEveryCycle` (in Focus, so no fills: rim notes on steps 0, 3, 6, 10 and 13 of each cycle where rim plays; level 0.85 on step 0 before the jitter and wander).
  - `theBrushesSweepOnEveryBeatAndKickOnEachBarsFirstBeat` (a `sweep-*` note on every even step, a kick on steps 0 and 8).
  - `theSweepTakeFollowsTheTempo` (at 110 BPM only `sweep-110a/b`, at 140 only `sweep-140a/b`).
  - `eachHalfCycleHasOneChord` (the guitar's chord strokes on steps 0 to 6 and 8 to 14 each use the pitch classes of one chord of the Section's progression or its tritone substitute).
  - `theBassPlaysTheRootOnEachBarsFirstStep` (steps 0 and 8: the half's root, 36...47).
  - `vibesNotesOnStrongEighthsAreChordTones` (even-step vibes notes are tones of the half's chord, in 65...86).
  - `aRingingNoteReleasesOneTimeConstantAfterItsNoteOff` (guitar, bass and vibes: `release - time` equals the hold plus the tail minus 0.03 within 1 ms).
  - `fillsPlayOnlyInRelax` (the last cycle of a verse before a bridge: a roll in Relax, plain patterns in Focus).
  - `focusKeepsEnergyBetween044And056`, `energyNeverRisesInSleep`.
  - `sleepWalksVerseCalmHushAndStaysInHush` (`nextSection` at settle 0.2, 0.5, 0.9 and 1.0 from verse gives verse, calm, hush, hush).
  - `theDrumsStopInSleepAfterHalfTheSettle` (no brushes or rim notes in a Section that starts at settle 0.6).
  - `notesStayInsideTheWindowAndInTimeOrder` and `twoTickSizesWriteTheSameNotes` (Review Focus 5: windows of 0.1 s and 0.37 s, same seed, same voices, pitches and times within 1 µs).
  - `remixChangesThePatternsButNotTheKey`.
  - `LevelWanderTests`: `theWanderStaysWithinOneAndAHalfDecibels` and `theWanderMovesSlowly` (no 10 ms step changes the gain by more than 0.1 dB).
- [ ] **Step 2:** Run `swift test --filter "LoungeComposerTests|LevelWanderTests"`. Expected: FAIL.
- [ ] **Step 3:** Implement. Compose a cycle when the window first reaches it and keep its notes pending, as `LofiComposer.compose` does; clamp a note that falls before the window start to the window start.
- [ ] **Step 4:** Run `swift test --skip tenMinutes` in `Core/`. Expected: all pass (known flakes aside: `inRealTimeAnEventStartsAtItsTimeWhenRendersRunAfterTheClockReading` and the forest-to-ocean crossfade test must pass alone).
- [ ] **Step 5:** Commit: `git commit -m "Compose Lounge as the prototype does: clave, brushes, nylon guitar, walking bass and vibes phrases"`.

### Task 4: The Lounge scene in the apps

**Files:**
- Create: `Resources/Scenes/lounge.json`
- Modify: `Core/Tests/CommonTests/BundledScenes.swift` (append `"lounge"` to `sceneIDs`)
- Test: `Core/Tests/ConductorTests/LoungeSceneTests.swift`, `Core/Tests/RendererTests/LoungeRenderTests.swift`, `Core/Tests/CommonTests/MusicMixTests.swift` (new, parameterized over the track B scene ids), `TunerrUITests/MusicUITests.swift` (append)

Scene file: `kind` `music`, `title` "Lounge", `sub` and `line` from the prototype's subtitle (lounge.html:112) in the style of `lofi.json`, an SF Symbol that `SceneSymbolTests` accepts, `fit` all true, `start` `intro`, `space` `{seconds 1.9, decay 3.5, wet 1}` (348), `music` `{composer "lounge", tempo [110, 140], tempoDial "tempo", stepsPerBeat 2, beatsPerBar 8, swing 0.06, focusMinBars 16, compressor {threshold -16, headroom 8, attack 0.01, release 0.2}, busTone [11000, 11000], distance {send [0.04, 0.59], cutoff [18000, 2160]}, outputDb <measured>}`; the Tempo Dial with value `0.466667` (124 BPM) and the words "110 BPM" to "140 BPM"; the Sections of Task 1 with energies 0.25, 0.5, 0.6, 0.78, 0.2, 0.06 and `next` lists from lounge.html:210-215; `purposes` focus [verse, bridge], sleep [verse, calm, hush]; Elements with `vol`, `amount`, `dist`, `labels` from lounge.html:199-203, `sleepDb` brushes 14, rim 14, guitar 6, bass 8, vibes 9, `tremolo` on vibes `{rate 5.2, depth 0.2}` (364-365), `voices` from the pool test, and the `levelDb` maps from Task 2; `art` with a palette, three ridges and two details that move with a layer (for example a vibraphone that hops with the vibes and a guitar that nods with the guitar).

- [ ] **Step 1: Write the failing tests:** `loungeLoadsFromTheBundle`; `loungePlaysTheFirstStepOfBarZero`; `inSleepLoungeWalksVerseCalmHush` (seeds 1 to 5); `inFocusLoungePlaysOnlyVerseAndBridgeForAtLeast16Bars`; `remixMovesLoungeAmountsInsideThePurposeRange`; `theLoungeTempoDialReads124BPM` (bpm within 0.01 of 124); in `LoungeRenderTests`: `loungeVoicePoolsHoldEveryNoteForHalfAnHour` (Relax, Focus, Sleep × Dial 0, 0.5, 1: no dropped note), `sixtySecondsOfLoungeRenderWithNoDroppedNotesAndNoClipping`, `loungeNotesLandWithinOneMillisecondOfTheirTimes` (onsets of a kick-only render against the kick notes' composed times), `loungesVersePlaysAsLoudAsForest` (within 2 dB, the Lo-fi measure); in `MusicMixTests`: `remixLeavesTheTempoDial`, `aSavedMixKeepsItsTempo`, `aSavedMixKeepsAmountAndDistance`; UI test `testLoungeShowsUnderMusicAndPlays`. Use the render helpers in `Core/Tests/RendererTests/MusicRenderChecks.swift`.
- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Write `lounge.json` and the art. Set `voices` per Element to the pool test's worst case plus 2. Set `outputDb` from the loudness test.
- [ ] **Step 4:** Run all checks: lint, the 700-line check, `swift test --skip tenMinutes`, both builds, `openspec validate --strict add-music-scenes`, and the Music, Player and AllScenes UI tests on a simulator of your own with `-test-timeouts-enabled YES -maximum-test-execution-time-allowance 300`. Expected: all pass (known flakes aside).
- [ ] **Step 5:** Save light and dark screenshots of Lounge's Home page, player and Tune to the scratchpad folder the controller names.
- [ ] **Step 6:** Commit: `git commit -m "Add the Lounge scene: its file, art, Tempo and an end-to-end render test"`.

### Task 5 (controller): Lounge owner check

- Render 60 s of the prototype in Chrome and 60 s of the app's Lounge offline, both in the verse, RMS-matched, and put them on the assessment page with the art screenshots (published from the main session).
- Install on the owner's iPhone. Record the verdict in the ledger and add any side item to `backlog.md`. Merge `music-b` into `music` when the owner approves.

### Task 6: Render the Jam voices

**Files:**
- Create: `tools/music-render/adapters/jam.mjs`
- Modify: `tools/music-render/README.md`
- Create: `Resources/Audio/jam/*.caf`, `manifest.json`
- Test: `Core/Tests/ConductorTests/JamManifestTests.swift`

**Interfaces:**
- Consumes: the adapter contract. Jam's voices write to `layer.vin` (jam.html:383), so each `play` passes `{ ...layer, vin: layer.in }`. `setup` calls `initAudio(offline)` (366).
- Produces (layer: voice, files; pitched voices every 4 semitones):
  - `drums`: `kick`; `snare` at v 0.2 and 0.9 (decay follows v, 435); `rim`; `hat` at v 0.3 and 0.75 (length follows v, 444); `hat-open` (v 0.6); `crash` (v 0.8); `tom-0`, `tom-1`, `tom-2` (v 0.7).
  - `bass`: four brightness voices `bass-b1` to `bass-b4` at 26 to 50, with the low-pass cutoff `cut` (460) at 500, 800, 1100 and 1400 Hz: the adapter calls `voiceBass` with v 1 and sets the page's `energy` to `(cut - 960) / 500` first; `bass-dead` (dead true, 26 to 50); `bass-slide` (slide true, cut 950). Hold 4 steps at 92 BPM × 0.92, file 0.3 s longer.
  - `clav`: `clav` at 64 to 84 and v 0.4, 0.6, 0.8 and 1.0 (brightness and length follow v, 468-471; these are the 4 brightness steps of design decision 5); `clav-mute` at 64 to 84.
  - `keys`: `keys` at 52 to 72 and v 0.45 and 0.85 (the FM index follows v, 477). Hold 16 steps at 92 BPM, file 1.5 s longer. No tremolo.
  - `guitar` (through the amp drive the adapter builds in front of `layer.in`: gain 2.5, `tanh(2.2x)` curve, gain 0.8, 389-391; no echo): `guitar` at 60 to 92 and v 0.5 and 0.9, hold 0.22 s, no vibrato; `guitar-vib` the same with hold 8 steps at 92 BPM × 0.95 and the vibrato at a fixed 5.6 Hz, 22 cents, from 0.15 s to full at 0.6 s (493); `guitar-bend1`, `guitar-bend2` at v 0.75, with that vibrato (492).
  - `horn`: `horn` at 52 to 84 and v 0.5 and 0.9, hold 0.25 s, no vibrato; `horn-vib` with hold 8 steps at 92 BPM × 0.95, vibrato a fixed 5.05 Hz, 15 cents, from 0.2 s to full at 0.7 s (507); `horn-fall-30`, `horn-fall-55`, `horn-fall-85` at v 0.75 with `fall` true and hold 0.30, 0.55 and 0.85 s (505, 516), which ring out with no release.
- If the folder is over 8 MB, render `guitar` and `horn` at one velocity (0.75) first and say so in the report.

- [ ] **Step 1:** Write the failing manifest test for `jam`.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3:** Write the adapter.
- [ ] **Step 4:** Run `node render.mjs jam`. Expected: "All checks passed", size printed (estimate 6 to 8 MB).
- [ ] **Step 5:** Run the manifest test. Expected: PASS.
- [ ] **Step 6:** Commit: `git commit -m "Render the Jam prototype's voices with its own code"`.

### Task 7: JamComposer: the rhythm section

**Files:**
- Create: `Core/Sources/Conductor/Composers/JamComposer.swift` (state, `compose`, Sections, vamps, energy) and `JamComposer+Patterns.swift` (drums, bass, clav, keys)
- Modify: `Core/Sources/Conductor/Composer.swift` (`case "jam": JamComposer()`)
- Test: `Core/Tests/ConductorTests/JamComposerTests.swift`

**Interfaces:**
- Consumes: as Task 3, plus `LevelWander`; the voices of Task 6.
- Produces: `public struct JamComposer: Composer` on 4 steps per beat, 4 beats per bar. `enum JamLayer: String, CaseIterable { case drums, bass, clav, keys, guitar, horn }` with each layer's `feel` and `jitter` in seconds (jam.html:195-200). Task 8 adds the leads to this type.

Rules, by jam.html line: the vamps as data, starting on vamp 0 as the prototype does (169-184, 228); the chord changes every `bars` bars (243); a new vamp at a Section start by `VAMP_CHANCE` of the next Section, decided on the last bar (223, 678-679); busy from the Amount, energy, heat and settle (234-235); drums, bass, clav and keys patterns, `tidy`, mutations every second bar and keys every fourth (250-307, 665-669); a player sits out of a groove at 0.12 (615); `dyn` per layer (523, 550, 557, 564); the backbeat 7 ms late (536) and the cross-stick below energy 0.32 (536); a crash on each Section's first step except the first Section, breakdown and simmer (525, 619); fills (351-360, 680-685); the bass walk-in and the semitone lead-in (543-547, 686-690); energy easing 0.5 per bar toward the Section's energy plus its build (622-628, 662-663); per-layer push (632) and timing `t + feel + push + gauss × jitter` (711). Brightness: bass cutoff `260 + 700 × v + 500 × energy` to the nearest of the four voices; clav and keys by velocity through the NoteMap. Releases: an open hat ends at the next hat it meets, in its bar or on step 0 of the next bar (443); bass `t + dur` (464, tail 0.03 minus the fade); keys `t + dur + 0.3 - 0.03` (481); dead bass, clav and hats ring out. The keys level carries the tremolo's 0.82 (386). Bus tone nil. No tempo drift (240, 629-631): see the Task 1 ruling.

- [ ] **Step 1: Write the failing tests** (seeded, 100 BPM, swing 0.22):
  - `theGrooveHasAKickOnStepZeroAndTheBackbeatOnFiveAndThirteen` (a kick note on step 0 of every groove bar; `snare` notes at velocity at least 0.5 (or `rim` below energy 0.32, jam.html:536) on steps 4 and 12, 7 ms after their step within the drums' push and jitter).
  - `anOpenHatStopsAtTheNextHat` (Review Focus 2: every `hat-open` note has `release` equal to the next `hat` or `hat-open` note's time within 1 µs, or to the time of step 0 of the next bar when no hat follows in its bar; seeds 1 to 20, including bars with fills).
  - `theBassRingsUntilItsNextNote` (each bass note's release is at or before the next bass note's time plus 1 ms).
  - `clavAndKeysPlayTheVampsVoicing` (clav pitches are the top `n` notes of the chord's voicing plus 12; keys play the voicing, with the root plus 24 in simmer).
  - `theBassBrightnessFollowsVelocityAndEnergy` (a bass note's voice is the one nearest `260 + 700v + 500e`).
  - `theVampChangesOnlyOnASectionsFirstBar`.
  - `aCrashOpensEachSectionButBreakdownAndSimmer`.
  - `playersSitOffTheBeatByTheirFeel` (over 64 bars, the mean offset of keys notes from their steps is 12 ± 4 ms and of clav notes -3 ± 4 ms).
  - `focusKeepsEnergyBetween045And060`, `energyNeverRisesInSleep`.
  - `notesStayInsideTheWindowAndInTimeOrder`, `twoTickSizesWriteTheSameNotes`.
- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Implement, composing bar by bar into pending notes as `LofiComposer` does.
- [ ] **Step 4:** Run `swift test --skip tenMinutes`. Expected: all pass.
- [ ] **Step 5:** Commit: `git commit -m "Compose Jam's rhythm section: drums, bass, clav and keys on the vamps"`.

### Task 8: JamComposer: leads and the arrangement

**Files:**
- Create: `Core/Sources/Conductor/Composers/JamComposer+Leads.swift`
- Modify: `JamComposer.swift`, `JamComposer+Patterns.swift`
- Test: `Core/Tests/ConductorTests/JamLeadTests.swift`

**Interfaces:**
- Consumes: Task 7's `JamComposer` and `JamLayer`.
- Produces: guitar and horn notes; `nextSection(after:candidates:purpose:settle:)` returns `"simmer"` in Sleep (jam.html:582; builder's call: the prototype's 50 % chance of one more groove cannot be drawn in `nextSection`, which has no generator, so Sleep goes to simmer after the first Section) and nil otherwise; `remix(using:)` makes new patterns and forgets the motifs and the trade calls, and keeps the vamp.

Rules, by jam.html line: lead range and register climb (206-208); `phraseBar` on the Dorian scale of the vamp key, snapping to chord tones on beats and phrase ends (185-190, 310-338); the solo plan with rests, the band dropping back while the soloist breathes, the motif restated (339-350, 634-647, 523, 550, 556); trades of 2 bars with echoed rhythms (648-657); hits with the figure on every part (224, 254-263, 611, 673); a short lick in a groove at 0.3 × (1 - settle) (674-677); the comping thins in a solo and a trade (235); lead velocity (572). Voices: a guitar note longer than 0.22 s uses `guitar-vib`, a bend uses `guitar-bend1` or `guitar-bend2`; a horn note longer than 0.25 s uses `horn-vib`; a fall uses the `horn-fall-*` voice nearest its length and no release. Releases: guitar `t + dur + 0.05 - 0.03` (497), horn `t + dur + 0.05 - 0.03` (516).

- [ ] **Step 1: Write the failing tests:**
  - `aSoloHasOneLead` (in a solo, every lead note is the soloist's).
  - `inATradeTheLeadsTakeTurnsEveryTwoBars` (bars 0-1 one lead, bars 2-3 the other, and so on).
  - `leadNotesAreOnTheVampsDorianScale` (every lead pitch class is in the Dorian scale of the vamp key, outside bends' start).
  - `theHitsSectionPlaysTheFigureTogether` (drums, bass, clav, keys and both leads have notes only on the figure's steps, plus the drums' eighth hats).
  - `longLeadNotesUseTheVibratoVoices` (guitar notes over 0.22 s use `guitar-vib` or a bend voice; horn notes over 0.25 s use `horn-vib` or a fall).
  - `aPurposeChangeToSleepInASoloEndsTheSoloAtTheNextSection` (Review Focus 1: switch to Sleep mid-solo through the conductor; the next Section is simmer, which has no lead notes because its parts are drums, bass and keys; no window overlaps).
  - `remixKeepsTheVampAndChangesThePatterns` (Review Focus 4: outside trade and hits, at most one lead has notes in any bar).
  - `inSleepJamGoesToSimmerAndStays` (seeds 1 to 5).
- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `swift test --skip tenMinutes`. Expected: all pass.
- [ ] **Step 5:** Commit: `git commit -m "Give Jam its soloists: solos, trades, hits and licks on the Dorian scale"`.

### Task 9: The Jam scene in the apps

**Files:**
- Create: `Resources/Scenes/jam.json`
- Modify: `Core/Tests/CommonTests/BundledScenes.swift` (append `"jam"`), `Core/Tests/CommonTests/MusicMixTests.swift` (add `jam` to its arguments)
- Test: `Core/Tests/ConductorTests/JamSceneTests.swift`, `Core/Tests/RendererTests/JamRenderTests.swift`, `TunerrUITests/MusicUITests.swift` (append)

Scene file: as Task 4, with `title` "Jam", `sub` and `line` from jam.html:111, `start` `groove`, `space` `{seconds 1.9, decay 3.2, wet 1}` (374), `music` `{composer "jam", tempo [92, 112], tempoDial "tempo", stepsPerBeat 4, beatsPerBar 4, swing 0.22, delay {steps 3, feedback 0.32, cutoff 2400}, compressor {threshold -14, headroom 8, attack 0.006, release 0.2}, distance {send [0.04, 0.64], cutoff [18000, 2700]}, outputDb <measured>}` (no `busTone`, no `focusMinBars`); the Tempo Dial at 0.4 (100 BPM) with the words "92 BPM" to "112 BPM"; the Sections of Task 1 with energies 0.5, 0.52, 0.62, 0.32, 0.82, 0.28 and `next` lists from jam.html:216-221 (duplicates kept); `purposes` focus [groove, solo, trade], sleep [groove, simmer]; Elements from jam.html:195-200 with `sleepDb` drums 10, bass 6, clav 14, keys 3, guitar 12, horn 12 (210), `tremolo` on keys `{rate 4.3, depth 0.22}` (386), `delaySend` [0.05, 0.45] on guitar, `voices` from the pool test, `levelDb` from Task 6; `art` with a palette, three ridges and two details (for example a horn that pulses with the horn and a drum kit that jolts with the drums).

- [ ] **Step 1: Write the failing tests:** `jamLoadsFromTheBundle`; `jamPlaysTheFirstStepOfBarZero`; `inFocusJamPlaysOnlyGrooveSoloAndTrade`; `remixMovesJamAmountsInsideThePurposeRange`; `theJamTempoDialReads100BPM`; in `JamRenderTests`: `jamVoicePoolsHoldEveryNoteForHalfAnHour` (Relax, Focus, Sleep × Dial 0, 0.5, 1), `sixtySecondsOfJamRenderWithNoDroppedNotesAndNoClipping`, `jamNotesLandWithinOneMillisecondOfTheirTimes`, `theJamGuitarEchoesAfterThreeSteps` (a guitar-only render: the echo peak 3 steps after each note within 5 ms), `jamsGroovePlaysAsLoudAsForest`; UI test `testJamShowsUnderMusicAndPlays`.
- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Write `jam.json` and the art; set `voices` and `outputDb` from the tests.
- [ ] **Step 4:** Run all checks as in Task 4 Step 4. Expected: all pass.
- [ ] **Step 5:** Save light and dark screenshots of Jam's Home page, player and Tune.
- [ ] **Step 6:** Commit: `git commit -m "Add the Jam scene: its file, art, Tempo, echo and an end-to-end render test"`.

### Task 10 (controller): Jam owner check

- As Task 5, in the groove Section. Tell the owner that Jam's tempo does not drift yet and that the horn falls and guitar bends use fixed lengths.
- Before the final review of `music-b`: lint, the 700-line check, the full `swift test` (with the long renders), both builds, the UI tests.
