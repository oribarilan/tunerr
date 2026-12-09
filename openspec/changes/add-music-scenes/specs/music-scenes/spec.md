# Spec Delta

## Purpose

Defines the music scenes: Lo-fi, Kalimba, Drift, Lounge, Jam and Techno. Each scene follows its browser prototype in `prototypes/music/`.

## ADDED Requirements

### Requirement: Lo-fi scene
Lo-fi SHALL be a scene of the kind Music. It SHALL follow `prototypes/music/lofi.html`: drums, hats, keys, bass, melody and vinyl, in the Sections intro, groove, variation, breakdown, back and drift. Its Sections SHALL be 8, 16, 16, 8, 16 and 8 bars long.

#### Scenario: Lo-fi opens
- **WHEN** the user starts Lo-fi
- **THEN** it plays on its beat clock and the player shows its layers in Tune

### Requirement: Lo-fi fit
Lo-fi SHALL fit Relax, Focus and Sleep.

#### Scenario: Lo-fi in Sleep
- **WHEN** Home shows Sleep
- **THEN** the stream has a page for Lo-fi

### Requirement: Lo-fi tempo
Tune SHALL offer a Tempo Dial from 70 to 90 BPM, with 80 as the default. A change SHALL take effect on the next bar line. Remix SHALL NOT change the Tempo. A saved Mix SHALL keep it.

#### Scenario: Remix keeps the tempo
- **WHEN** the Tempo is 76 BPM and the user taps Remix
- **THEN** the Tempo stays 76 BPM

#### Scenario: Saved tempo
- **WHEN** the user saves a Mix at 72 BPM and opens it later
- **THEN** Lo-fi starts at 72 BPM

### Requirement: Lo-fi layers in Tune
Each composed Lo-fi layer SHALL have an Amount and a Distance with the labels and defaults of `lofi.html`: Drums Busy 0.4 and Room 0.2, Hats Busy 0.45 and Room 0.25, Keys Comping 0.45 and Space 0.4, Bass Walk 0.35 and Space 0.1, Melody How often 0.35 and Echo 0.5, Crackle Crackle 0.45 and Muffle 0.3.

#### Scenario: Layer row
- **WHEN** the user opens Tune in Lo-fi and expands the Keys row
- **THEN** the row shows the Comping and Space sliders and no recording toggles

### Requirement: Lo-fi layer Distance
A Lo-fi layer's Distance SHALL set its reverb send to `0.03 + 0.5 × Distance` and its low-pass to `18000 × 0.1^Distance` Hz. The vinyl SHALL send nothing to the reverb. The melody's Echo SHALL set its delay send to `0.1 + 0.6 × Distance`.

#### Scenario: Far melody
- **WHEN** the user moves the melody's Echo from 0 to 1
- **THEN** the melody's echo and reverb grow and its tone dulls, and its level stays

### Requirement: Lo-fi Remix and saved Mixes
Remix SHALL move each composed Lo-fi layer's level and Amount inside the Purpose's Remix range. It SHALL keep the Distances and the Volumes of the vinyl hiss and rumble beds. A saved Mix SHALL keep each layer's Amount and Distance.

#### Scenario: Remix moves the Amounts
- **WHEN** the user taps Remix in Lo-fi with Focus
- **THEN** each layer's Amount is a new value from 0.30 to 0.65, and the Distances and the Tempo stay

#### Scenario: Remix keeps the vinyl beds
- **WHEN** the user taps Remix in Lo-fi with Relax
- **THEN** the hiss and rumble keep their Volumes

#### Scenario: Saved Amount
- **WHEN** the user saves a Mix with the Keys Amount at 0.8 and opens it later
- **THEN** the Keys Amount is 0.8

### Requirement: Lo-fi in Relax
In Relax, Lo-fi SHALL walk the whole arc of Sections. The Purpose rules of `lofi.html` SHALL apply: a hat, bass or melody part sits out of a Section now and then.

#### Scenario: Full arc
- **WHEN** Lo-fi plays in Relax for several Sections
- **THEN** it can play the breakdown and the drift Sections

### Requirement: Lo-fi in Focus
In Focus, Lo-fi SHALL use only the groove and variation Sections. Each Section SHALL last at least 24 bars. The energy SHALL stay between 0.44 and 0.56.

#### Scenario: Focus length
- **WHEN** Lo-fi plays in Focus and a groove Section of 16 bars starts
- **THEN** the Section lasts 24 bars

### Requirement: Lo-fi in Sleep
In Sleep, Lo-fi SHALL walk groove, breakdown and drift by thirds of the settle, and SHALL stay in drift at the end. The melody SHALL stop when the settle passes 0.6. The energy SHALL never rise during Sleep.

#### Scenario: Settle thirds
- **WHEN** the settle is 0.2, 0.5, 0.9 and 1.0
- **THEN** the Sections are groove, breakdown, drift and drift

#### Scenario: Melody stops
- **WHEN** the settle passes 0.6 in Sleep
- **THEN** the melody plays no more notes

### Requirement: Lo-fi listening check
The owner SHALL judge Lo-fi by ear against its prototype before any other music scene is built. The controller SHALL put 60 s of the prototype and 60 s of the app, both in the groove Section, on the assessment page. The owner SHALL also listen on the iPhone.

#### Scenario: Owner verdict
- **WHEN** the owner has heard both on the assessment page and on the iPhone
- **THEN** the owner decides whether Kalimba, Drift, Lounge, Jam and Techno go ahead

### Requirement: Techno scene
Techno SHALL be a scene of the kind Music. It SHALL follow `prototypes/techno/tunerr-techno.html`: kick, hats, clap, perc, bass, chords and acid, in the Sections intro, groove, stripped, lift, peak and breakdown. Its Sections SHALL be 16, 16, 16, 16, 16 and 8 bars long. The crash and the risers SHALL be their own layer and SHALL NOT follow the Volume or Distance of the hats. The composer SHALL NOT move the level of a layer by itself; the engine's level movement does that.

#### Scenario: Techno opens
- **WHEN** the user starts Techno in Relax
- **THEN** it plays on its beat clock in the intro Section and the player shows its layers in Tune

### Requirement: Techno kick dip
The Techno bass and chords Elements SHALL name the kick as the source of a level dip with depth 0.35, hold 0.02 s and recovery 0.07 s (`tunerr-techno.html`, line 260).

#### Scenario: Bass under the kick
- **WHEN** a Techno kick plays
- **THEN** the bass and the chords dip by about 9 dB and recover within 0.25 s

### Requirement: Techno fit
Techno SHALL fit Relax and Focus. It SHALL NOT fit Sleep, and the player SHALL give the reason "Too driving to fall asleep to".

#### Scenario: Techno in Sleep
- **WHEN** Home shows Sleep
- **THEN** the stream has no page for Techno, and the player says "Too driving to fall asleep to"

### Requirement: Techno tempo
Tune SHALL offer a Tempo Dial from 112 to 142 BPM, with 126 as the default. A change SHALL take effect on the next bar line. Remix SHALL NOT change the Tempo. A saved Mix SHALL keep it.

#### Scenario: Remix keeps the tempo
- **WHEN** the Tempo is 134 BPM and the user taps Remix
- **THEN** the Tempo stays 134 BPM

#### Scenario: Saved tempo
- **WHEN** the user saves a Mix at 120 BPM and opens it later
- **THEN** Techno starts at 120 BPM

### Requirement: Techno layers in Tune
The crash and risers layer SHALL have no row in Tune, as in the prototype. Remix SHALL leave the Volume of the crash and risers layer. Each composed Techno layer SHALL have an Amount labeled Busy and a Distance labeled Space, with these defaults: Kick Busy 0.2 and Space 0.05, Hats 0.5 and 0.25, Clap 0.3 and 0.45, Perc 0.4 and 0.4, Bass 0.5 and 0.1, Chords 0.4 and 0.6, Acid 0.5 and 0.35.

#### Scenario: Layer row
- **WHEN** the user opens Tune in Techno and expands the Chords row
- **THEN** the row shows the Busy and Space sliders at 0.4 and 0.6

### Requirement: Techno in Relax
In Relax, Techno SHALL walk the whole arc of Sections, so every Section can occur.

#### Scenario: Full arc
- **WHEN** Techno plays in Relax for several Sections
- **THEN** it can play intro, groove, stripped, lift, peak and breakdown

### Requirement: Techno in Focus
In Focus, Techno SHALL use only the groove and stripped Sections. It SHALL start no crash and no riser (a riser already playing ends with its note), and SHALL NOT build in the breakdown, also after a switch from Relax to Focus.

#### Scenario: Focus Sections
- **WHEN** Techno plays in Focus for 30 minutes
- **THEN** only groove and stripped Sections play, and no crash and no riser sounds

#### Scenario: Switch to Focus
- **WHEN** the user changes from Relax to Focus during a build
- **THEN** no new crash or riser starts later than one bar and 1 s after the switch, and a riser already playing ends with its note

### Requirement: Techno listening check
The owner SHALL judge Techno by ear against its prototype before `music-c` merges into `music`. The controller SHALL put 60 s of the prototype and 60 s of the app on the assessment page, in the groove and peak Sections, and install the app on the owner's iPhone.

#### Scenario: Owner verdict
- **WHEN** the owner has heard both on the assessment page and on the iPhone
- **THEN** the owner decides whether `music-c` merges into `music`

### Requirement: Lounge scene
Lounge SHALL be a scene of the kind Music. It SHALL follow `prototypes/music/lounge.html`: brushes, rim, guitar, bass and vibes, in the Sections intro, verse, bridge, solo, calm and hush. Its Sections SHALL be 4, 12, 8, 12, 8 and 8 bars long. A Lounge bar SHALL be 16 eighth-note steps, the prototype's two-bar cycle.

#### Scenario: Lounge opens
- **WHEN** the user starts Lounge
- **THEN** it plays on its beat clock and the player shows its layers in Tune

#### Scenario: Bar length
- **WHEN** Lounge plays at 124 BPM
- **THEN** one bar lasts 16 eighth-note steps (about 3.9 s), and a Tempo or Remix change takes effect at the next bar line

### Requirement: Lounge fit
Lounge SHALL fit Relax, Focus and Sleep.

#### Scenario: Lounge in Sleep
- **WHEN** Home shows Sleep
- **THEN** the stream has a page for Lounge

### Requirement: Lounge tempo
Tune SHALL offer a Tempo Dial from 110 to 140 BPM, with 124 as the default. A change SHALL take effect on the next bar line. Remix SHALL NOT change the Tempo. A saved Mix SHALL keep it.

#### Scenario: Remix keeps the tempo
- **WHEN** the Tempo is 118 BPM and the user taps Remix
- **THEN** the Tempo stays 118 BPM

#### Scenario: Saved tempo
- **WHEN** the user saves a Mix at 130 BPM and opens it later
- **THEN** Lounge starts at 130 BPM

### Requirement: Lounge layers in Tune
Each composed Lounge layer SHALL have an Amount and a Distance with the labels and defaults of `lounge.html`: Brushes Busy 0.4 and Room 0.3, Rim Busy 0.3 and Room 0.3, Guitar Comping 0.5 and Room 0.25, Bass Walk 0.35 and Room 0.15, Vibes Phrases 0.45 and Space 0.45.

#### Scenario: Layer row
- **WHEN** the user opens Tune in Lounge and expands the Vibes row
- **THEN** the row shows the Phrases and Space sliders and no recording toggles

### Requirement: Lounge layer Distance
A Lounge layer's Distance SHALL set its reverb send to `0.04 + 0.55 × Distance` and its low-pass to `18000 × 0.12^Distance` Hz.

#### Scenario: Far guitar
- **WHEN** the user moves the guitar's Room from 0 to 1
- **THEN** the guitar's reverb grows and its tone dulls, and its level stays

### Requirement: Lounge Remix and saved Mixes
Remix SHALL move each composed Lounge layer's level and Amount inside the Purpose's Remix range, and SHALL change the patterns. It SHALL keep the Distances and the Tempo. A saved Mix SHALL keep each layer's Amount and Distance. The composer SHALL add no level wander of its own; the engine's level movement gives it.

#### Scenario: Remix moves the Amounts
- **WHEN** the user taps Remix in Lounge with Focus
- **THEN** each layer's Amount is a new value inside the Focus Remix range, and the Distances and the Tempo stay

#### Scenario: Saved Amount
- **WHEN** the user saves a Mix with the Guitar Amount at 0.8 and opens it later
- **THEN** the Guitar Amount is 0.8

### Requirement: Lounge in Relax
In Relax, Lounge SHALL walk the whole arc of Sections. The Purpose rules of `lounge.html` SHALL apply: the rim or the vibes sit out a Section now and then, outside the solo. A brush fill, a stop or a count-in SHALL come on a Section's last bar.

#### Scenario: Full arc
- **WHEN** Lounge plays in Relax for several Sections
- **THEN** it can play the bridge, solo, calm and hush Sections

### Requirement: Lounge in Focus
In Focus, Lounge SHALL use only the verse and bridge Sections. Each Section SHALL last at least 16 bars. The energy SHALL stay between 0.44 and 0.56.

#### Scenario: Focus length
- **WHEN** Lounge plays in Focus and a bridge of 8 bars starts
- **THEN** the Section lasts 16 bars

### Requirement: Lounge in Sleep
In Sleep, Lounge SHALL walk verse, calm and hush by thirds of the settle, and SHALL stay in hush at the end. The drums (brushes and rim) SHALL stop in each Section that starts after the settle passes 0.5. The energy SHALL never rise during Sleep.

#### Scenario: Settle thirds
- **WHEN** the settle is 0.2, 0.5, 0.9 and 1.0
- **THEN** the Sections are verse, calm, hush and hush

#### Scenario: Drums stop
- **WHEN** a Section starts in Sleep with the settle at 0.6
- **THEN** the brushes and the rim play no notes in it

### Requirement: Lounge Amount change
When the user changes a Lounge layer's Amount in Tune, that layer SHALL get a new pattern. The other layers SHALL keep their patterns.

#### Scenario: Amount slider
- **WHEN** the user moves the Brushes Busy slider
- **THEN** that layer gets a new pattern and the other layers keep theirs

### Requirement: Lounge listening check
The owner SHALL judge Lounge by ear against its prototype. The controller SHALL put 60 s of the prototype and 60 s of the app, both in the verse, on the assessment page. The owner SHALL also listen on the iPhone and see the art.

#### Scenario: Owner verdict
- **WHEN** the owner has heard both on the assessment page and on the iPhone
- **THEN** the owner decides whether Lounge goes ahead

### Requirement: Jam scene
Jam SHALL be a scene of the kind Music. It SHALL follow `prototypes/music/jam.html`: drums, bass, clav, keys, guitar and horn, in the Sections groove, solo, trade, breakdown, hits and simmer. Its Sections SHALL be 16, 16, 16, 8, 4 and 16 bars long. A Jam bar SHALL be 16 steps of sixteenth notes.

#### Scenario: Jam opens
- **WHEN** the user starts Jam
- **THEN** it plays on its beat clock and the player shows its layers in Tune

### Requirement: Jam fit
Jam SHALL fit Relax, Focus and Sleep.

#### Scenario: Jam in Sleep
- **WHEN** Home shows Sleep
- **THEN** the stream has a page for Jam

### Requirement: Jam tempo
Tune SHALL offer a Tempo Dial from 92 to 112 BPM, with 100 as the default. A change SHALL take effect on the next bar line. Remix SHALL NOT change the Tempo. A saved Mix SHALL keep it. Jam's own 2 BPM tempo drift is not part of this change.

#### Scenario: Remix keeps the tempo
- **WHEN** the Tempo is 96 BPM and the user taps Remix
- **THEN** the Tempo stays 96 BPM

#### Scenario: Saved tempo
- **WHEN** the user saves a Mix at 108 BPM and opens it later
- **THEN** Jam starts at 108 BPM

### Requirement: Jam layers in Tune
Each composed Jam layer SHALL have an Amount and a Distance with the labels and defaults of `jam.html`: Drums Busy 0.5 and Room 0.2, Bass Moves 0.5 and Depth 0.1, Clav Chops 0.5 and Space 0.3, Keys Swell 0.4 and Wash 0.5, Guitar Licks 0.5 and Echo 0.35, Horn Blow 0.5 and Hall 0.45.

#### Scenario: Layer row
- **WHEN** the user opens Tune in Jam and expands the Horn row
- **THEN** the row shows the Blow and Hall sliders and no recording toggles

### Requirement: Jam layer Distance
A Jam layer's Distance SHALL set its reverb send to `0.04 + 0.6 × Distance` and its low-pass to `18000 × 0.15^Distance` Hz. The guitar's Echo SHALL set its delay send to `0.05 + 0.4 × Distance`.

#### Scenario: Far guitar
- **WHEN** the user moves the guitar's Echo from 0 to 1
- **THEN** the guitar's echo and reverb grow and its tone dulls, and its level stays

### Requirement: Jam open hat
A new hat SHALL end a ringing open hat. The composer SHALL set the open hat's release to the nominal step time of the next hat. An open hat SHALL never ring over a closed hat.

#### Scenario: Open hat then closed hat
- **WHEN** an open hat plays and a closed hat follows on a later step
- **THEN** the open hat's release is the time of the closed hat

### Requirement: Jam Remix and saved Mixes
Remix SHALL move each composed Jam layer's level and Amount inside the Purpose's Remix range, and SHALL change the patterns. It SHALL keep the vamp, the Distances and the Tempo. A saved Mix SHALL keep each layer's Amount and Distance. The composer SHALL add no level wander of its own.

#### Scenario: Remix keeps the vamp
- **WHEN** the user taps Remix in the middle of a Jam Section
- **THEN** the patterns change and the vamp stays

#### Scenario: Saved Amount
- **WHEN** the user saves a Mix with the Clav Amount at 0.8 and opens it later
- **THEN** the Clav Amount is 0.8

### Requirement: Jam in Relax
In Relax, Jam SHALL walk the whole arc of Sections.

#### Scenario: Full arc
- **WHEN** Jam plays in Relax for several Sections
- **THEN** it can play the breakdown, hits and simmer Sections

### Requirement: Jam in Focus
In Focus, Jam SHALL use only the groove, solo and trade Sections. The energy SHALL stay between 0.45 and 0.60.

#### Scenario: Focus Sections
- **WHEN** Jam plays in Focus for several Sections
- **THEN** it plays no breakdown, hits or simmer Section

### Requirement: Jam in Sleep
In Sleep, Jam SHALL move to simmer after the first Section and stay there. The energy SHALL never rise during Sleep.

#### Scenario: Simmer stays
- **WHEN** Jam plays in Sleep and the first Section ends
- **THEN** every later Section is simmer

### Requirement: Jam Amount change
When the user changes a Jam layer's Amount in Tune, that layer SHALL get a new pattern. The other layers SHALL keep their patterns.

#### Scenario: Amount slider
- **WHEN** the user moves the Drums Busy slider
- **THEN** that layer gets a new pattern and the other layers keep theirs

### Requirement: Jam listening check
The owner SHALL judge Jam by ear against its prototype. The controller SHALL put 60 s of the prototype and 60 s of the app, both in the groove Section, on the assessment page. The owner SHALL also listen on the iPhone and see the art.

#### Scenario: Owner verdict
- **WHEN** the owner has heard both on the assessment page and on the iPhone
- **THEN** the owner decides whether Jam goes ahead

### Requirement: Kalimba scene
Kalimba SHALL be a scene of the kind Music. It SHALL follow `prototypes/music/kalimba.html`: kalimba, answer, low tines and pad, in the Sections sparse, flowing, layered and rest. Its pad SHALL play as held notes, four to a key, and a new key SHALL fade the old stack out while the new one fades in.

#### Scenario: Kalimba opens
- **WHEN** the user starts Kalimba
- **THEN** it plays on its beat clock and the player shows its layers in Tune

### Requirement: Kalimba fit
Kalimba SHALL fit Relax, Focus and Sleep.

#### Scenario: Kalimba in Sleep
- **WHEN** Home shows Sleep
- **THEN** the stream has a page for Kalimba

### Requirement: Kalimba tempo
Tune SHALL offer a Tempo Dial from 66 to 78 BPM, with 72 as the default. The Dial SHALL set the base tempo. The composer SHALL move the beat with the energy, from 0.92 to 1.08 times the base, and SHALL slow it by up to 25% in Sleep as the settle grows. Remix SHALL NOT change the Tempo. A saved Mix SHALL keep it.

#### Scenario: Sleep slows the beat
- **WHEN** the Tempo is 72 BPM, the energy is 0.5 and the settle is 1 in Sleep
- **THEN** the tempo is 25% lower and the beat is 1 / 0.75 times as long (about 33% longer) than at settle 0

#### Scenario: Saved tempo
- **WHEN** the user saves a Mix at 68 BPM and opens it later
- **THEN** Kalimba starts at 68 BPM

### Requirement: Kalimba layers in Tune
Each Kalimba layer SHALL have an Amount and a Distance with the labels and defaults of `kalimba.html`: Kalimba How busy 0.5 and Distance 0.3, Answer How often 0.45 and Distance 0.5, Low tines How often 0.4 and Distance 0.35, Pad Glow 0.4 and Space 0.5. The Pad's Glow SHALL move the pad's low-pass.

#### Scenario: Pad row
- **WHEN** the user opens Tune in Kalimba and expands the Pad row
- **THEN** the row shows the Glow and Space sliders

### Requirement: Kalimba Remix and saved Mixes
Remix SHALL move each Kalimba layer's level and Amount inside the Purpose's Remix range and SHALL change the phrases but not the key. It SHALL keep the Distances. A saved Mix SHALL keep each layer's Amount, Distance and the Tempo.

#### Scenario: Remix keeps the key
- **WHEN** the user taps Remix in Kalimba
- **THEN** the phrases are new, and the key, the Distances and the Tempo stay

### Requirement: Kalimba in Relax
In Relax, Kalimba SHALL walk all its Sections, and a canon of the answer SHALL happen only in Layered. The Section energies SHALL apply in full. Its Sections SHALL last 60 to 120 s.

#### Scenario: Relax canon
- **WHEN** Kalimba plays Layered in Relax for several phrases
- **THEN** the answer can enter as a canon

### Requirement: Kalimba in Focus
In Focus, Kalimba SHALL use only the sparse and flowing Sections. The energy SHALL stay between 0.42 and 0.54 after the first 120 s, because Focus starts at 0.6 and eases to 0.54 with a 15 s time constant. Each Section SHALL last 1.6 times as long as in Relax.

#### Scenario: Focus energy
- **WHEN** Kalimba plays in Focus for 10 minutes
- **THEN** the energy stays between 0.42 and 0.54 after the first 120 s

### Requirement: Kalimba in Sleep
In Sleep, Kalimba SHALL go from sparse to rest as the settle grows, and stay in rest. The energy SHALL never rise during Sleep. Its Sections SHALL last 1.3 times as long as in Relax.

#### Scenario: Sleep settles
- **WHEN** the settle is 0.2, 0.6 and 1.0
- **THEN** the Sections are sparse, rest and rest

### Requirement: Drift scene
Drift SHALL be a scene of the kind Music with no tempo and no Tempo Dial. It SHALL follow `prototypes/music/drift.html`: pads, drone, bells and shimmer, in the Sections rising, open, deep and still. Its pads, drone and shimmer SHALL play as held notes. Its Sections SHALL last 90 to 180 s.

#### Scenario: Drift opens
- **WHEN** the user starts Drift
- **THEN** it plays, Tune shows its layers and no Tempo Dial

### Requirement: Drift fit
Drift SHALL fit Relax, Focus and Sleep.

#### Scenario: Drift in Sleep
- **WHEN** Home shows Sleep
- **THEN** the stream has a page for Drift

### Requirement: Drift layers in Tune
Drift's layers SHALL have these labels and defaults from `drift.html`: Pads Space 0.5 and no Amount, Drone Fifth 0.5 and Space 0.3, Bells How often 0.4 and Distance 0.5, Shimmer Sparkle 0.5 and Haze 0.6. The pad Movement control of the prototype SHALL NOT exist; the pad filter SHALL wander at the prototype's default of 0.45. The Drone's Fifth SHALL set the level of the fifth part. The Shimmer's Sparkle SHALL set the shimmer's level.

#### Scenario: Pads row
- **WHEN** the user opens Tune in Drift and expands the Pads row
- **THEN** the row shows the Space slider and no Amount slider

### Requirement: Drift chords
Drift SHALL hold one chord at a time, as stacks of held notes. A chord change SHALL fade the old stack out while the new one fades in, over the same time, with no gap and no jump in level.

#### Scenario: Chord change
- **WHEN** Drift changes its chord
- **THEN** the pads, drone and shimmer of the old chord fade out and those of the new chord fade in over the same time

### Requirement: Drift Remix and saved Mixes
Remix SHALL move each Drift layer's level, and the Amount of each layer that has an Amount, inside the Purpose's Remix range. It SHALL keep the Distances. A saved Mix SHALL keep each layer's Amount and Distance.

#### Scenario: Saved Fifth
- **WHEN** the user saves a Mix with the Drone Fifth at 0.8 and opens it later
- **THEN** the Drone Fifth is 0.8

### Requirement: Drift in Relax
In Relax, Drift SHALL visit all its Sections, and its first Section SHALL last its seconds, with no 3-minute hold.

#### Scenario: Relax start
- **WHEN** Drift starts in Relax and its start Section lasts 90 s
- **THEN** the next Section starts at 90 s

### Requirement: Drift in Focus
In Focus, Drift SHALL use the rising, open and still Sections. Its Sections SHALL last 1.6 times as long as in Relax.

#### Scenario: Focus Sections
- **WHEN** Drift plays in Focus
- **THEN** it never plays the deep Section, and each Section lasts 144 to 288 s

### Requirement: Drift in Sleep
In Sleep, Drift SHALL use the deep and still Sections, and the chord SHALL last longer as the settle grows. Its Sections SHALL last 1.3 times as long as in Relax. The bells SHALL come less often as the settle grows.

#### Scenario: Sleep Sections
- **WHEN** Drift plays in Sleep
- **THEN** it plays only deep and still

### Requirement: Kalimba listening check
The owner SHALL judge Kalimba by ear against its prototype. The controller SHALL put 60 s of the prototype and 60 s of the app on the assessment page. The owner SHALL also listen on the iPhone.

#### Scenario: Kalimba verdict
- **WHEN** the owner has heard both on the assessment page and on the iPhone
- **THEN** the owner decides whether Kalimba goes ahead

### Requirement: Drift listening check
The owner SHALL judge Drift by ear against its prototype. The controller SHALL put 90 s of the prototype and 90 s of the app in Relax, and 60 s of each in Sleep, on the assessment page. The owner SHALL also listen on the iPhone.

#### Scenario: Drift verdict
- **WHEN** the owner has heard both on the assessment page and on the iPhone
- **THEN** the owner decides whether Drift goes ahead
