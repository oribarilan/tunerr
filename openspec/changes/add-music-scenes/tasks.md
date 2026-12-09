# Tasks

Sections 1 to 11 cover step 1 of the design's order of work: the engine and Lofi, detailed in `plan-lofi.md`. Steps 2 and 3 run as three tracks in parallel, each on its own branch from `music`, each with its own plan: track A, Kalimba and Drift (`plan-kalimba-drift.md`, branch `music-a`); track B, Lounge and Jam (`plan-lounge-jam.md`, branch `music-b`); track C, Techno (`plan-techno.md`, branch `music-c`). Each track adds its own section below and ticks only that section.

## 1. Specs

- [x] 1.1 Write the spec deltas for the music engine, the Lofi scene and the All filter, and record the Timing and bus tone rulings in design.md decisions 2 and 6

## 2. Music clock

- [x] 2.1 Add `MusicClock` to `Conductor`: tempo, steps, swing on odd steps, tempo changes on the next bar line; verify with unit tests for step times, swing, tempo changes inside one bar and steps that never go backwards

## 3. Scene model

- [x] 3.1 Read the `music` block, Sections in bars, the Timing `composed`, the element kind `notes`, and `midi` and `voice` in the manifest; verify with unit tests that a music scene decodes, the Tempo Dial maps across its range, bad music scenes are rejected, and a scene without music decodes as before

## 4. Composer protocol

- [x] 4.1 Add the `Composer` protocol, `Note`, `NoteMap` and the music step in the conductor, with the new commands; verify with unit tests for nearest pitch and rate, the window length, late ticks, clock jumps, tempo changes at the bar line, the delay and wobble commands, and the bus tone command

## 5. Sections in bars

- [x] 5.1 Count music Sections in bars, stretch Focus Sections to the minimum, and pick the next Section when a Section starts; verify with unit tests, including a Purpose change inside a Section

## 6. Renderer: release, voices and wobble

- [x] 6.1 Add the release at a set time, voice pools per Element and the level wobble; verify with offline render tests for silence after a release, 16 overlapping notes and the wobble rate and depth

## 7. Renderer: music bus

- [x] 7.1 Add the delay send, the bus tone low-pass and the bus compressor; verify with offline render tests for the echo time, the tone, the compressor level and its place after the tone and an unchanged graph for a scene without music

## 8. Render tool and Lofi files

- [x] 8.1 Add the render tool in `tools/music-render/` and render the Lofi voices and beds to `Resources/Audio/lofi/`; verify that every file decodes with `afinfo`, notes have no start delay, and the folder is 8 MB or less

## 9. LofiComposer

- [x] 9.1 Add `LofiComposer` and its music theory helpers, following `prototypes/music/lofi.html`; verify with seeded tests for the groove, the chords, the melody bars, the Focus energy range, the Sleep path and the melody stop, the window and Remix

## 10. Lofi in the apps

- [x] 10.1 Add `lofi.json`, its art, the Tempo Dial that Remix leaves alone, and the Music group in All scenes on the iPhone and the Mac; verify with unit tests, a 60 s offline render with no dropped notes and no clipping, kick timing within 1 ms, both builds, lint, the 700-line check and the UI tests
- [x] 10.2 Owner's listening check: compare 60 s of the prototype and 60 s of the app on the assessment page, and listen on the iPhone

## 11. Amount and Distance

- [x] 11.1 Composed Elements get Amount and a music Distance (reverb send, no level change) in Tune, Remix and saved Mixes; Lofi defaults from the prototype.

## 12. Lounge and Jam (track B)

Plan: `plan-lounge-jam.md`, branch `music-b`. Track B adds no engine part.

- [x] 12.1 Write the spec deltas for Lounge and Jam and record the track B rulings in design.md decision 6
- [x] 12.2 Render the Lounge voices with the render tool to `Resources/Audio/lounge/`; verify that the manifest test passes, every file decodes with `afinfo` and the folder is 8 MB or less
- [x] 12.3 Add `LoungeComposer`; verify with seeded tests for the groove, the chords, the vibes phrases, the Focus energy range, the Sleep path and the drums stopping, the window, Remix, and a new pattern for each layer whose Amount changes
- [x] 12.4 Add `lounge.json`, its art and the Music group entry in the apps; verify with unit tests, a 60 s offline render with no dropped notes and no clipping, Mix tests, both builds, lint, the 700-line check and the UI tests
- [x] 12.5 Owner's listening check and art review of Lounge (approved 2026-12-03)
- [x] 12.6 Render the Jam voices to `Resources/Audio/jam/`; verify that the manifest test passes, every file decodes with `afinfo` and the folder is 8 MB or less
- [x] 12.7 Add the rhythm section of `JamComposer` (drums, bass, clav, keys) with the open hat cut-off; verify with seeded tests for the hat release, the bass and keys feel, the window and a new pattern for each layer whose Amount changes
- [x] 12.8 Add the leads and the arrangement of `JamComposer` (guitar, horn, Sections, Remix that keeps the vamp); verify with seeded tests for solos, trades, Sleep mid-solo and Remix mid-Section
- [x] 12.9 Add `jam.json`, its art and the Music group entry in the apps; verify with unit tests, a 60 s offline render with no dropped notes and no clipping, Mix tests, both builds, lint, the 700-line check and the UI tests
- [x] 12.10 Owner's listening check and art review of Jam (The owner heard Jam on the iPhone on 2026-12-03: "Jam sounds great".)

## 13. Step 2, track A: Kalimba and Drift

Detailed in `plan-kalimba-drift.md`, branch `music-a`. Tasks 9 and 13 of that plan are the controller's owner checks.

- [x] 13.1 Write the spec deltas for held notes, layer tone and gain, Sections in seconds, Kalimba and Drift, and record the rulings in design.md decisions 5, 6 and 7
- [x] 13.2 Let a music scene count Sections in seconds and run on one tempo with no Tempo Dial; verify with unit tests for the fixed tempo, the Purpose scale and no Relax start hold
- [x] 13.3 Let a composer hold notes and set a tone, a gain and a distance offset per layer, and make `amount` optional on a notes Element; verify with unit tests
- [x] 13.4 Renderer: held notes, with fades, release by layer, Volume 0 and Pause and Play; verify with offline render tests
- [x] 13.5 Renderer: layer tone, per-voice gain and the dry level at Distance; verify with offline render tests and an unchanged graph for a scene without music
- [x] 13.6 Render tool: loops and the Kalimba files; verify that every file decodes, loops have no step at the seam, the folder is 8 MB or less and decoded memory is 64 MB or less
- [x] 13.7 Add `KalimbaComposer`; verify with seeded tests for scales, phrases, answers, the beat, Sections, the pad and Remix
- [x] 13.8 Add `kalimba.json`, its art and the Tempo Dial in both apps; verify with unit tests, an offline render, both builds, lint, the 700-line check and the UI tests
- [x] 13.9 Owner's listening check of Kalimba (The owner approved Kalimba on 2026-12-03: same character, nothing off, art good.)
- [x] 13.10 Render the Drift files; verify as in 13.6
- [x] 13.11 Add `DriftComposer`; verify with seeded tests for chords, pads, drone, bells, shimmer, the Purpose rules and Remix
- [x] 13.12 Add `drift.json`, its art and the scene in both apps; verify as in 13.8
- [x] 13.13 Owner's listening check of Drift and the end of the branch (The owner approved Drift on 2026-12-03: same character, nothing off, art good.)

## 14. Techno (track C)

Detailed in `plan-techno.md`, branch `music-c`. Tick only this section.

- [x] 14.1 Spec the level dip and the Techno scene, and record the rulings in design.md decisions 5 and 6
- [x] 14.2 Add the kick dip: `dip` on an Element in the scene file, the dip envelope in the renderer; verify with unit tests for decoding, rejection of a bad `dip`, hold and recovery, a restart by a later kick, about 9 dB under a kick, a dip that follows only its source and Play after a pause with no dip
- [x] 14.3 Render the Techno voices to `Resources/Audio/techno/` with the render tool, with brightness steps; verify that every file decodes with `afinfo`, notes have no start delay and the folder is 6 MB or less
- [x] 14.4 Add `TechnoComposer`, following `prototypes/techno/tunerr-techno.html`, with no level wander of its own; verify with seeded tests for the groove, hats, bass, acid, chords, Sections, mutation, fills, the build and the riser on the drop line (also after a Tempo change), Focus with no crash and no build (also after a switch from Relax), brightness picks, Amount changes on the bar line and window and Remix
- [x] 14.5 Add `techno.json`, its art and the Techno entries in the scene lists; the crash and risers are their own Element with no Tune row; the bass and chords dip under the kick (0.35, 0.02 s, 0.07 s); verify with unit tests, the Focus and Relax Section tests, the Sleep reason, Remix keeping the Tempo, both builds, lint, the 700-line check and the UI test
- [x] 14.6 Size the voices and set the compressor and level from measurements; verify with offline render tests for dropped notes at 142 BPM, clipping, kick timing within 1 ms, the compressor and the loudness against Forest
- [x] 14.7 Owner's listening check: compare 60 s of the prototype and 60 s of the app in groove and peak on the assessment page, and listen on the iPhone
