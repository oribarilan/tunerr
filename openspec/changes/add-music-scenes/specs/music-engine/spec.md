# Spec Delta

## Purpose

Defines the music engine: the beat clock, composed Elements, Sections counted in bars, and the renderer features that music scenes need. The owner approved the approach on 2026-12-02 (design.md, approach A): render the prototypes' voices to files and play them on a beat clock.

## ADDED Requirements

### Requirement: Music clock
A music scene SHALL run on a clock with a tempo in BPM, steps per beat, beats per bar and a swing amount. The clock SHALL give the time of every step and beat on the renderer clock. It SHALL delay each odd step by `swing × stepSeconds × 0.66`.

#### Scenario: Steps at 80 BPM
- **WHEN** the clock has 80 BPM, 4 steps per beat and swing 0
- **THEN** a step lasts 0.1875 s and step 16 starts 3 s after step 0

#### Scenario: Swung step
- **WHEN** the clock has swing 0.5 at 80 BPM
- **THEN** step 1 starts 0.1875 + 0.5 × 0.1875 × 0.66 s after step 0 and step 2 starts 0.375 s after it

### Requirement: Tempo changes on the bar line
A tempo change SHALL take effect on the next bar line. The steps of the current bar SHALL keep their times. If the tempo changes several times inside one bar, the next bar SHALL use the last value. No step SHALL play twice or be skipped across the bar line.

#### Scenario: Two changes in one bar
- **WHEN** the tempo goes from 80 to 90 and then to 70 in the first bar
- **THEN** the first bar keeps its 80 BPM times and the second bar runs at 70 BPM

### Requirement: Composed Elements
An Element with the Timing `composed` SHALL get its notes from the scene's composer. The composer decides the time of every note, so the Timing has no grid or beat rule. The conductor SHALL turn each note into a play command for the Variant with the same voice and the nearest MIDI pitch, shifted by varispeed. A tie goes to the lower pitch. A notes Element with `tune: false` SHALL have no row in Tune, and Remix SHALL leave it.

#### Scenario: Nearest pitch
- **WHEN** a composer asks for the voice "keys" at MIDI 62 and the Variants are at MIDI 60 and 64
- **THEN** the conductor plays the MIDI 60 Variant raised by 2 semitones

### Requirement: Composed layer at Volume 0
The conductor SHALL send no short notes for a composed Element whose Volume is 0, and the composer SHALL keep composing it, so its pattern stays in step with the other layers. When the Volume rises from 0, the layer MAY stay silent for up to one bar and 1 s, until the notes composed from then on play. Held notes SHALL be sent at any Volume, so a held note that started at Volume 0 is there when the Volume rises.

#### Scenario: Keys muted and back
- **WHEN** the keys Volume goes to 0 for 8 bars and back to 0.5
- **THEN** no keys note plays while the Volume is 0, and keys notes play again within one bar and 1 s after the Volume rises

#### Scenario: Pad muted and back
- **WHEN** a pad chord starts while the pad Volume is 0, and the Volume then rises to 0.5
- **THEN** the chord is audible at once, at the level of its fade-in so far

### Requirement: Composer window
Each tick, the conductor SHALL ask the composer for the notes of a window that ends one bar or 1 s after the tick, whichever is shorter. The window SHALL start where the last window ended. After a clock jump or a long pause, the window SHALL start at the new time. No note SHALL carry a time that has already passed.

#### Scenario: Late ticks
- **WHEN** the ticks come 0.6 s apart for 60 s and the composer returns a note on every step
- **THEN** every note has a time at or after its tick, and no step is skipped or repeated

#### Scenario: Clock jump
- **WHEN** the clock jumps from 5 s to 60 s
- **THEN** no note has a time below 60 s

### Requirement: Sections in bars
A music Section SHALL give its length in bars and an energy. It SHALL end on the bar line that is its length after its start. A music Section with no bars SHALL last the scene's `sectionLength` in seconds, scaled by the scene's `music.sectionScale` for the Purpose (1 when the Purpose has no entry). The conductor SHALL pick the next Section when a Section starts, first from the composer, then at random from the Purpose's allowed list, and SHALL tell the composer which one it is.

#### Scenario: Sixteen bars
- **WHEN** a Section of 16 bars starts on bar 8
- **THEN** the next Section starts on the bar line of bar 24

#### Scenario: Sections in seconds
- **WHEN** a music scene has Sections with no bars, `sectionLength` 90 to 180 s, and `sectionScale` 1.6 for Focus
- **THEN** a Section in Focus lasts 144 to 288 s

#### Scenario: Purpose change inside a Section
- **WHEN** the user changes from Relax to Sleep in the middle of a Section
- **THEN** the conductor picks the next Section again for Sleep, and no notes that it has already composed are composed again

### Requirement: Requested Section changes
A requested Section change in a music scene, such as Remix or a Purpose that does not allow the current Section, SHALL take effect as follows. In a Section in bars, it SHALL take effect on the next bar line after the notes already composed, or on the Section's own end line, when that comes first, so that a request never makes a Section longer than its bars. In a Section in seconds, it SHALL take effect on the next conductor tick.

#### Scenario: Remix inside a Section in bars
- **WHEN** the user taps Remix in bar 1 and the composed notes already reach past the bar line of bar 2
- **THEN** the remixed Section starts on the bar line of bar 3, and the composer knew of the change for the notes from that line on

#### Scenario: Remix just before the end line
- **WHEN** a Section ends on the bar line of bar 8 and the user taps Remix 0.5 s before that line
- **THEN** the remixed Section starts on the bar line of bar 8

#### Scenario: Remix inside a Section in seconds
- **WHEN** the user taps Remix 10 s into a Section that has no bars
- **THEN** the remixed Section starts on the next conductor tick, within 0.2 s

### Requirement: Amount of composed Elements
A composed Element MAY have an Amount control, as an event Element has. An Element with no Amount SHALL show no Amount slider in Tune and SHALL get an Amount of 0 in the composer's context. The conductor SHALL give the composer each composed Element's Amount. A composer SHALL write a new pattern for a layer whose Amount changes.

#### Scenario: New Amount
- **WHEN** the user moves the Drums Amount in Lo-fi
- **THEN** the composer gets the new Amount and writes a new drums pattern, and the hats, keys and bass keep theirs

#### Scenario: Element with no Amount
- **WHEN** a scene file has a notes Element with no `amount`
- **THEN** the scene loads and Tune shows that Element with its Volume and Distance only

### Requirement: Distance of composed Elements
A composed Element SHALL have a Distance control. Its Distance SHALL set its Space send and its low-pass from the music block's Distance pairs: the send in a straight line between its values at Distance 0 and 1, and the cutoff by the same ratio for each step. It SHALL NOT change the level, except for the dry level (see the requirement "Dry level at Distance"). An Element with its own send SHALL keep that send at every Distance. Event Elements SHALL keep their Distance.

#### Scenario: Far layer
- **WHEN** a composed Element in a scene with no `dryFarDb` plays a 200 Hz tone at Distance 0 and again at Distance 1
- **THEN** the dry level differs by less than 0.5 dB and the reverb is louder at Distance 1

### Requirement: Dry level at Distance
A music block MAY set `dryFarDb`, the dry level in dB at Distance 1. The dry level SHALL fall in a straight line in dB from 0 dB at Distance 0 to `dryFarDb` at Distance 1. The default SHALL be 0, and `dryFarDb` SHALL be 0 or less. An Element MAY carry its own Distance block, which SHALL replace the scene's for that Element.

#### Scenario: Dry level falls
- **WHEN** a music scene has `dryFarDb` -14 and a composed Element plays a 200 Hz tone at Distance 0 and again at Distance 1
- **THEN** the dry level at Distance 1 is 14 ± 0.5 dB lower

#### Scenario: Own Distance block
- **WHEN** an Element has its own Distance block with a send pair that differs from the scene's
- **THEN** the Element's Distance uses its own pair, and the other Elements use the scene's

### Requirement: Release at a set time
A note MAY carry a release time. A voice SHALL fade a short note to silence over 30 ms from that time and SHALL be free again after the fade. A held note SHALL fade as set in the requirement for held notes.

#### Scenario: Released note
- **WHEN** a 2 s tone has a release at 0.5 s
- **THEN** the level from 0.54 s to 0.6 s is below -60 dBFS

### Requirement: Fixed tempo
A music scene MAY set one tempo and name no Tempo Dial. Tune SHALL then show no Tempo Dial, and the clock SHALL keep that tempo. A `tempoDial` SHALL need a `tempo` range of two values, and a `tempo` of one value SHALL have no `tempoDial`. A scene file that breaks this rule SHALL NOT load.

#### Scenario: Scene with no Tempo Dial
- **WHEN** a music scene has `tempo` [60] and no `tempoDial`
- **THEN** Tune shows no Tempo Dial and the clock runs at 60 BPM

#### Scenario: Tempo Dial with a fixed tempo
- **WHEN** a scene file has `tempo` [60] and a `tempoDial`
- **THEN** the scene does not load

### Requirement: Held notes
A note MAY be held: it plays a looped clip with a fade-in time and a fade-out time. The level SHALL rise as `1 − e^(−3t/fadeIn)` from the start time. From the release time, the level SHALL fall as `e^(−3t/fadeOut)`, and the voice SHALL be silent and free at the release time plus `1.8 × fadeOut`.

#### Scenario: Fade-in
- **WHEN** a held note with a fade-in of 10 s starts
- **THEN** its level at 10 s is `1 − e^(−3)` of its full level, within 0.5 dB

#### Scenario: Fade-out and free voice
- **WHEN** a held note with a fade-out of 5 s is released at 20 s
- **THEN** its level at 25 s is `e^(−3)` of its level at 20 s, within 0.5 dB, and its voice is free from 29 s

### Requirement: Held notes after Pause and at any Volume
A held note SHALL sound at any Volume of its Element. After Pause and Play, the held notes that had started SHALL sound again within 0.5 s of Play. A sounding held note SHALL follow a change of its Element's Distance, or of the layer tone, within 0.2 s.

#### Scenario: Pause and Play
- **WHEN** a pad chord sounds, the user taps Pause and then Play
- **THEN** the chord sounds again within 0.5 s of Play, with no new start

### Requirement: Release of every held note of a layer
A composer MAY release every held note of a layer at a set time. Each held note of the layer SHALL then fade out from that time with its own fade-out.

#### Scenario: Chord change
- **WHEN** a pad layer holds four notes and the composer releases the layer at 40 s and starts four new held notes at 40 s
- **THEN** the old stack fades out and the new stack fades in over the same time, and the voices of the old stack are free by 40 s plus 1.8 × its fade-out

### Requirement: Layer tone
A music scene MAY let the composer set a low-pass per composed Element. The renderer SHALL apply it to every voice of the Element, and each voice SHALL use the lower of that cutoff and its Distance cutoff, on the voice's existing low-pass.

#### Scenario: Dull pad
- **WHEN** the composer sets a 500 Hz tone on an Element that plays noise
- **THEN** the energy above 4 kHz falls by 20 dB or more

#### Scenario: Distance wins when lower
- **WHEN** a voice has a Distance cutoff of 1 kHz and the layer tone is 8 kHz
- **THEN** the voice sounds as with the Distance cutoff alone

### Requirement: Layer gain
A composer MAY set a gain per composed Element, or per named voice of an Element. The renderer SHALL multiply the level of each note by the layer gain and the voice's gain. A gain for a whole Element SHALL use the Element's level command, and the per-voice gain SHALL change only the notes of that voice.

#### Scenario: One voice muted
- **WHEN** an Element has the voices "root" and "fifth" and the composer sets the fifth's gain to 0
- **THEN** the fifth's frequency is gone and the root's level changes by less than 0.5 dB

### Requirement: Distance offset per note
A note MAY carry a Distance offset. The note's Distance SHALL be its Element's Distance plus the offset, clamped to 0 to 1. A held note's Distance SHALL follow its Element's Distance while it sounds.

#### Scenario: Offset clamps
- **WHEN** an Element is at Distance 0.9 and a note has an offset of 0.3
- **THEN** the note plays at Distance 1

#### Scenario: Held note follows Distance
- **WHEN** the user moves a pad's Distance from 0 to 1 while a chord sounds
- **THEN** the sounding notes grow in reverb send and dull in tone within 0.2 s

### Requirement: Voice pools per Element
A scene file MAY set the number of voices of an Element. The default SHALL stay at 6. A note SHALL drop only when all voices of its Element are busy.

#### Scenario: Chord layer
- **WHEN** an Element has 16 voices and 16 notes start 10 ms apart
- **THEN** all 16 notes play

### Requirement: Level wobble
An Element MAY carry a wobble with a rate in Hz and a depth. The renderer SHALL multiply the Element's level by `1 + depth × sin(2π × rate × t)`. The level SHALL change smoothly, by no more than 3% in 10 ms.

#### Scenario: Keys tremolo
- **WHEN** an Element has a wobble of 3.4 Hz and depth 0.12 on a steady tone
- **THEN** the level swings by 0.12 ± 0.03 at 3.4 ± 0.2 Hz

### Requirement: Delay send
A music scene MAY set a delay with a time in steps, a feedback and a low-pass cutoff. An Element that plays notes or events, with a delay send above 0, SHALL feed it. An Element MAY give its delay send as a pair at Distance 0 and at Distance 1; each note's send SHALL then follow its Distance in a straight line. The conductor SHALL set the delay time to the step count times the step length, and SHALL set it again when the tempo changes on a bar line. A scene without music SHALL get no delay.

#### Scenario: Echo with Distance
- **WHEN** an Element with the delay send pair 0.1 and 0.7 plays a note at Distance 0 and again at Distance 1
- **THEN** the echo is 7 times louder, against the dry note, at Distance 1

#### Scenario: Echo time
- **WHEN** an Element with send 0.5 plays an impulse and the delay time is 0.5625 s
- **THEN** an echo peaks 0.5625 ± 0.005 s later

### Requirement: Bus tone
A music scene MAY set a range for a low-pass on the whole scene bus. The composer SHALL move the cutoff inside that range, and the conductor SHALL send a command when the value changes, with the time of the bar line it belongs to. The renderer SHALL glide the cutoff to the new value over 2 s from that time.

#### Scenario: Dull bus
- **WHEN** the cutoff moves from 18000 Hz to 3800 Hz
- **THEN** the energy above 8 kHz drops by at least 12 dB

### Requirement: Bus compressor
A music scene MAY set a compressor on the scene bus with a threshold, a headroom, an attack and a release. The compressor SHALL sit after the bus tone and before the limiter.

#### Scenario: Loud bed
- **WHEN** a steady 1 kHz sine has an RMS at the compressor's input that is 12 dB over the threshold
- **THEN** a tap on the compressor's output node reads a level 4 to 10 dB lower, inclusive, as RMS over the window from 1 s to 2 s

#### Scenario: Quiet bed
- **WHEN** the same sine has an RMS 6 dB under the threshold
- **THEN** the tap on the compressor's output node reads a level that changes by less than 0.5 dB over the same window

#### Scenario: Glide
- **WHEN** the composer moves the cutoff from 18000 Hz to 3800 Hz for the bar that starts at 4 s
- **THEN** the cutoff is still 18000 Hz just before 4 s and reaches 3800 Hz by 6 s

### Requirement: Music output level
A music scene MAY set an output level in dB, 0 or lower. The renderer SHALL apply it after the bus compressor, so the scene plays as loud as the recorded scenes.

#### Scenario: Lofi level
- **WHEN** Lofi plays its groove in Relax
- **THEN** its level with the content under 150 Hz cut is within 2 dB of Forest's

#### Scenario: Bus order
- **WHEN** a music scene plays
- **THEN** on the engine graph the tone node's output connects to the compressor, and the compressor's output connects to the existing headroom and limiter chain

### Requirement: Known composer
A music scene SHALL name a composer that the app has. A scene that names another composer SHALL be rejected when it loads.

#### Scenario: Unknown composer
- **WHEN** a scene names the composer "jazz"
- **THEN** the scene does not load, and the error names the composer

### Requirement: Scene without music
A scene with no music block SHALL get no new nodes in its audio graph.

#### Scenario: Forest graph
- **WHEN** Forest plays
- **THEN** its audio graph has the same nodes as before this change

### Requirement: Level dip
A composed Element MAY name a source Element, a depth, a hold and a recovery. Each note of the source Element SHALL set the Element's gain to the depth at the note's time, hold it for the hold, then raise it toward 1 with the recovery as time constant. A later note of the source SHALL restart the dip. Play after a pause SHALL start with no dip. The scene file SHALL set the dip per Element, and no command SHALL carry it.

#### Scenario: Kick dip
- **WHEN** the bass has a dip by the kick with depth 0.35, hold 0.02 s and recovery 0.07 s, and a kick plays
- **THEN** the bass is about 9 dB lower 10 ms after the kick, and within 0.5 dB of its level 0.25 s after it
