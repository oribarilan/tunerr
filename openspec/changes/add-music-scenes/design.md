# Design

## Context

Six browser prototypes make every sound with Web Audio oscillators, noise, filters and envelopes. No prototype uses a recording, and none seeds its random numbers. Four run on a grid (Lofi, Lounge, Jam, Techno). Kalimba times phrases in beats with no grid. Drift times bells in seconds. Each has Sections with an energy level, and five of the six have their own rules for Relax, Focus and Sleep. Techno has none.

| Prototype | Tempo | Grid | Layers | Sound that changes while a note rings | Longest tail |
|---|---|---|---|---|---|
| Drift | none | none, seconds | pads, drone, bells, shimmer | pads, drone, shimmer | bells 6 s, pad fade up to 75 s |
| Kalimba | 66 to 78, slower in Sleep | none, beats | kalimba, answer, low tines, pad | pad | tine 3.1 s |
| Lofi | 70 to 90 | 16ths, swing | drums, hats, keys, bass, melody, vinyl | keys tremolo, vinyl loops | keys 4 s |
| Lounge | 110 to 140 | 8ths, swing | brushes, rim, guitar, bass, vibes | vibes tremolo | vibes 5.5 s |
| Jam | 92 to 112, drifts 2 | 16ths, swing | drums, bass, clav, keys, guitar, horn | keys tremolo, guitar and horn vibrato | keys 4.1 s |
| Techno | 112 to 142 | 16ths, swing | kick, hats, clap, perc, bass, stab, acid | none inside a note; bass and stab dip on each kick | riser 3.8 s |

The engine today (map from 2026-12-02):

- `Timing` has `continuous` and `random`. The conductor ticks every 100 ms and schedules 0.3 s ahead, in seconds on the renderer clock, which counts samples.
- `Voice.swift` already schedules a one-shot at an exact future sample. Each event Element has 6 voices, with varispeed pitch, a low-pass for distance, pan, level and a reverb send. A seventh note is dropped without a sound.
- Beds play loops on two player slots that crossfade, through a low-pass.
- `SceneKind.music` exists. No scene uses it.
- Scene files carry `fit`, `art`, `sections` and `purposes`. Sleep settles over 1200 s.

## Goals / Non-Goals

Goals:

- The six scenes sound like the prototypes the owner approved, by the owner's ear on an iPhone.
- Notes land on the beat with no audible drift, clicks or dropped notes, on the iPhone and the Mac, in the foreground and the background.
- Music scenes work like the other scenes: Purpose, Sections, Tune, Remix, Save, the sleep timer, Now Playing, Home and the Mac menu.
- One test run proves timing with a seeded generator and an offline render.

Non-goals:

- Live synthesis, new instruments, user patterns, MIDI, tempo sync.
- The Lofi tape wow, flutter and wobble events, and the Techno master high-pass sweep. They move the whole mix in pitch or tone, which rendered files cannot follow. Their character goes into the rendered files where it can.

Anti-goals, which make the work a failure even if it runs:

- Timing that the owner can hear drift or swing unevenly.
- A battery cost clearly above a nature scene.
- A scene the owner judges clearly worse than its prototype.

## Approaches

The owner picked approach A on 2026-12-02.

- **A. Rendered notes on a beat clock (chosen).** Render the prototype's voices to files, add a clock and a grid to the conductor, and play the files through the existing voice and bed code. It reuses playback that is tested on the iPhone and the Mac. A held note's own sweep is fixed at render time, and the app grows by some MB.
- **B. Port the synthesizers to Swift.** Closest to the prototypes and no added size. It is the most code, runs on the audio thread where glitches and battery cost come from, and needs every sound tuned again.
- **C. Run the prototypes in a hidden web view.** Rejected: iOS does not keep a web view's audio running in the background or on the lock screen.

## Decisions

### 1. The clock lives in the conductor

A `MusicClock` value holds tempo in BPM, steps per bar, swing, and the bar and step it is on. It turns a step into seconds on the renderer clock. A tempo change takes effect on the next bar line, so the grid never jumps. Swing delays odd steps by `swing × stepSeconds × 0.66`, as all four grid prototypes do. Kalimba and Drift use the clock's beat length without a grid.

The conductor keeps its 100 ms tick. Music Elements schedule further ahead than 0.3 s, one bar or 1 s, whichever is shorter, so a late tick never drops a beat. The renderer already drops a note whose time has passed; a test checks that no note is late at the tick rate.

### 2. One new Timing case

`Timing` gets one case, `composed`. It replaces the planned `grid` and `beats` (ruling in plan-lofi.md, which the owner approved on 2026-12-02). The composer decides every note's time, so the Element needs no grid or beat rule. The clock gives the composer both steps and beats. Elements with this Timing are decoded from scene files as kind `notes`. Validation rejects a `notes` Element in a scene with no `music` block.

### 3. One composer per scene, in Swift

The note choice differs too much between the six to fit one pattern format: chord tables and voice leading in Lofi and Lounge, vamps and solos in Jam, a random walk with phrase memory in Kalimba, chord drift in Drift, step mutation in Techno. Each scene gets a composer type (for example `LofiComposer`) behind one protocol. Each tick, a composer gets the clock, the Section, the energy, the Purpose, the Sleep settle and the user's Tune values, and returns the notes for the next window: layer, file, pitch, level, time and, where needed, a release time.

Shared helpers hold scales, chords, voicings and step chances. A composer uses the conductor's random generator, so tests can seed it. A scene file holds the data: tempo range, Sections, layers, files, Purpose rules, fit and art. The composer holds the logic.

### 4. Sections in bars

Music Sections give a length in bars and an energy. The conductor counts bars for them, not seconds. Purpose allowed-Section lists use the existing `purposes` field. Sleep uses the engine's settle (1200 s), not the prototypes' 1800 s, so every scene winds down the same. Each composer maps settle to its prototype's Sleep rules (quieter layers, fewer notes, lower energy, a final Section it stays in). A music scene with no bars counts Sections in seconds (decision 7).

### 5. Rendered files

A tool in `tools/music-render/` loads each prototype's own voice functions in a headless browser and renders single notes with `OfflineAudioContext`. It writes one file per voice, per reference pitch, and per velocity level where the timbre changes with velocity. It also writes a manifest. App code does not copy prototype code; the tool only runs it.

- Pitch: one reference every 4 semitones, shifted at most 2 semitones with the existing varispeed. A layer whose timbre suffers can render every pitch.
- Long sounds: vinyl renders as a loop of 30 s or more and plays as a bed. Pads, drones and shimmer (Kalimba and Drift, step 2) play as held notes on voices, one mono loop per reference pitch, not as beds, because beds have no varispeed and play one loop. A chord change fades one stack of held notes over the other at a set time, which replaces a crossfade of a bed at a set time for these scenes. Loops are 16 s (shimmer 8 s) to keep decoded memory at 64 MB or less per scene. Drift is the exception at 68 MB: its 23 loops and 18 bells (two velocities, which set the FM brightness) are all needed to cover the pitch range.
- Vibrato and per-note filter sweeps render into each note. Layer tremolo does not; the renderer adds it (decision 6).
- Format: short notes in Apple Lossless in CAF, 44.1 kHz, mono unless the prototype voice is stereo. MP3 adds a start delay that breaks timing, so notes do not use it. Long loops (pads, drones, shimmer, vinyl hiss) use AAC at about 160 kbps: they start on a crossfade, so a start delay does not matter (builder's call, 2026-12-02).
- Drift's pads render one pad note at a time, as a loop per pitch, and the held notes of a chord stack. Per-chord loops would need about 33 files of 30 s or more.
- Sounds whose tone follows energy or a slow sine (Techno acid, bass and stab cutoff, open-hat length, Jam clav) render at 4 brightness steps per pitch. The composer picks the nearest step. Short notes are small, so this costs little. A sound with brightness steps renders one voice per step, named `<voice>-b<n>` with n from 0 (dullest) to 3, and the composer picks the voice. Acid slides render as the prototype's longer slide note with no glide; the owner judges this by ear in step 3 (builder's call).
- Size budget: all six scenes together at 50 MB or less, all in the app bundle, no download after install. The tool reports the size per scene (builder's call; the owner can change it).
- Effects: the dry voice only. Reverb and delay come from the renderer, so distance and Space work as in other scenes.

### 6. Renderer additions

- A release at a set time: a note can end with a short fade at a sample time, for notes that ring until the next note and for hats that cut each other off.
- A level wobble per layer at a set rate and depth, for tremolo.
- A level dip per layer that an event on another layer starts, with depth and recovery time, for the Techno kick.
- Held notes: a looped clip on a voice, with a fade-in `1 − e^(−3t/fadeIn)` and a fade-out `e^(−3t/fadeOut)` from the release, silent and free at the release plus `1.8 × fadeOut`. This replaces the crossfade of a bed at a set time (decision 5).
- A delay send with feedback and a low-pass, per scene, for Lofi, Jam and Techno.
- A low-pass per event layer that the composer can move, for bus sweeps and Sleep. The low-pass of a voice is the lower of the layer cutoff and the voice's Distance cutoff, on the voice's existing low-pass, so it adds no nodes.
- A gain per layer or per voice of a layer, and a Distance offset per note. A gain for a whole layer uses the existing level command; the per-voice gain is its own command.
- A dry level that falls with Distance (`dryFarDb`) and a Distance block per Element that replaces the scene's.
- Voice pools sized per layer from the scene file. Chord layers need about 16 voices; the default stays 6.
- A gentle compressor on the scene bus, set per scene from the prototype (threshold about -16 dB, headroom 8 dB, as the compressor test measured).

Ruling for Techno (track C): the kick dip is set per Element in the scene file (`dip`), not by a command. The renderer applies it at its 10 ms ramp step. It triggers one step early, so the dip's bottom lands about 10 ms after the kick (the prototype's starts on the sample). The hat cut-off needs no renderer work: the composer sets `Note.release` of an open hat to the time of the next hat, with the existing 30 ms release. Only Jam uses it (`jam.html:443`), so track B does it; Techno and Lo-fi hats ring out as in their prototypes. Techno's crash and risers are their own Element, so they do not follow the Hats Volume and Distance. The Techno composer has no level wander of its own, because the engine's level movement gives it; two wanders would stack to about ±4 dB. In Focus Techno has no crash and no build, also after a switch from Relax. Techno's compressor has threshold -14 dB and headroom 7 dB: a sine 12 dB over the threshold loses 9.3 dB (headroom 6 loses 9.9 dB, 8 loses 8.6 dB), the prototype's ratio 4 giving about 9 dB; a sine 6 dB under it loses nothing. Its output level is -8.5 dB, which puts its groove within 0.1 dB of Forest.

Ruling for Lofi (step 1): the moving low-pass is one bus low-pass, `busTone`, because the prototype's tape low-pass acts on the whole mix. A low-pass per layer and the kick dip come with the scenes that need them (steps 2 and 3).

Ruling for Lounge and Jam (track B, 2026-12-02):

- Hat cut-off: it needs no renderer part. The composer sets an open hat's `release` to the nominal (unjittered) step time of the next hat, which is the use of the release that this decision names. Hats are exempt from the global release formula. Track C's composers follow this ruling.
- Vibrato and pitch bends render into separate voices (`guitar-vib`, `guitar-bend1`, `horn-fall-55` and so on), one per shape, because they depend on note length.
- Sounds whose take varies per hit and repeat every beat (the Lounge brush sweep) render two takes as two voices.
- Brightness voices (decision 5) are named `<voice>-b0` to `<voice>-b3`, for example the Jam bass `bass-b0` to `bass-b3`.
- The composers add no level wander of their own. The engine's level movement gives it.
- A layer whose Amount changes gets a new pattern. The other layers keep theirs.
- Jam's Sleep goes to simmer after the first Section. This simplifies `jam.html:582`, because `nextSection` has no random generator.
- Jam's 2 BPM tempo drift is not part of this step. It waits for a composer tempo output in the engine (in the backlog).

The master reverb stays the engine's, with the scene's Space wet level. The prototypes' generated reverbs are not copied.

### 7. Tune, Remix and Save

Tune shows one row per layer with level, Amount (the prototype's busy or density control) and Distance, as other scenes do. Tempo is a Dial in Tune inside the prototype's range (owner, 2026-12-02); a change takes effect on the next bar line. Kalimba's Tempo Dial sets the base tempo from 66 to 78 BPM; the composer moves the beat with energy (x0.92 to x1.08) and slows it by up to 25% in Sleep, as `kalimba.html:316` does. Drift has no tempo and no Tempo Dial. A music scene with no bars counts Sections in seconds, scaled per Purpose by `music.sectionScale`, with no Relax start hold.

Where the prototype's Amount changes the sound and not how often notes play, the layer is split or the Amount changes (builder's call): Drift's drone fifth renders as its own loop and the drone's Amount sets its level; Lofi crackle renders as events on a step over a hiss loop, and Amount sets how often; Kalimba pad Glow moves the layer low-pass; Drift pad Movement is dropped and the pad filter wanders at the prototype default of 0.45, and Drift Pads has no Amount; the detune is fixed at render time; Drift shimmer Sparkle sets the shimmer level. Swing stays at the prototype default. The prototype's slow level wiggle (plus or minus 1.5 dB) is the engine's existing level movement. Remix moves the composed layers' levels and Amounts in the Purpose's Remix range and changes the composer's random seed, so the patterns change too. Bed Elements of a music scene, such as Lofi's vinyl hiss and rumble, keep their levels, because the prototype moves them only with their layer (owner's test on the iPhone, 2026-12-02). A saved Mix keeps levels, Amounts, Distance and Tempo, not the patterns.

### 8. Fit

| Scene | Relax | Focus | Sleep |
|---|---|---|---|
| Drift | yes | yes | yes |
| Kalimba | yes | yes | yes |
| Lofi | yes | yes | yes |
| Lounge | yes | yes | yes |
| Jam | yes | yes | yes |
| Techno | yes | yes | no: "Too driving to fall asleep to" |

The owner chose this table on 2026-12-02. It follows the prototypes' own Purpose modes. Techno has no Purpose modes; its Focus mode would keep only the groove Sections. The listening research found instrumental music costs some focus on order-dependent tasks, less than speech (`research/reports/Listening targets and tuning defaults.md`).

### 9. Art

Each scene gets Home and player art in the existing art system: a palette, three ridges and details that move with a layer, for example a vinyl record for Lofi or tines for Kalimba. Screenshots go to the owner before a scene is merged.

### 10. Order of work

1. Clock, composed Timing, composer protocol, renderer additions, the render tool, and Lofi end to end. The owner compares Lofi with its prototype on the assessment page and on the iPhone before the next step.
2. Kalimba and Drift, which add beat timing, free timing and long chord loops. Drift has no tempo, so its Sections count seconds.
3. Lounge, Jam and Techno, which add the kick dip and the hat cut-off.

The delay is part of step 1, because Lofi uses it.

The work stays on the branch `music` and this spec change. The release line `v1` merges into `music` regularly, so the core changes do not drift apart. `music` merges into the release line only when the owner decides that music ships.

## Risks / Trade-offs

- [Rendered notes sound flatter than live synthesis] → Render velocity levels where the timbre changes; the owner checks Lofi before the other five.
- [A late conductor tick drops a beat] → Schedule up to one bar ahead; test with ticks delayed by 50 ms.
- [Voice pools run out on chords and long tails] → Size pools per layer; a test counts dropped notes at the highest density.
- [App size grows] → Lossless files are larger than MP3. The tool reports the size per scene; if the total passes 40 MB, use fewer reference pitches first.
- [Composers drift from their prototypes] → Each composer cites the prototype lines it follows; seeded tests check patterns against the prototype's rules.

## Open Questions

None. The owner answered the fit table and Tempo on 2026-12-02.
