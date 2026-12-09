# Spec Delta

## Purpose

Defines the set of version 1 scenes: which scenes exist, their kinds, their art and details, which Purposes each one fits, which Elements are sharp, and how their audio is credited. The fit table comes from `research/reports/Listening targets and tuning defaults.md`.

## ADDED Requirements

### Requirement: Version 1 scenes
The app SHALL offer ten scenes: Forest, Rain storm, Rain on a tent, Night meadow, Campfire and Ocean beach (kind Nature); Cafe, Library and Train ride (kind Urban); and Noise (kind Noise).

#### Scenario: All scenes
- **WHEN** the user opens All scenes with the Nature filter
- **THEN** it shows the six Nature scenes, and the All filter shows all ten

### Requirement: Recorded scenes follow their prototype
Each recorded scene SHALL have the Elements, sources, default Controls, Dials, Sections and Reactions of its file `prototypes/scenes/<id>/scene.json`. The app MAY tune levels by ear, and the scene's design notes SHALL record each change.

#### Scenario: Rain storm Elements
- **WHEN** the user opens Tune in Rain storm
- **THEN** it lists Light rain, Heavy rain, Wind, Thunder and Drips, as the prototype does

### Requirement: Scene fit per Purpose
Each scene SHALL fit or not fit each Purpose. Every scene SHALL fit Relax except Cafe and Train ride. Every scene SHALL fit Focus except Cafe, and Cafe SHALL fit Focus only after the owner confirms by ear that no word in its murmur can be understood. Every scene SHALL fit Sleep except Cafe and Library.

#### Scenario: Cafe and Sleep
- **WHEN** Home shows Sleep
- **THEN** the stream has no Cafe page

#### Scenario: Cafe and Relax
- **WHEN** the user plays Cafe from All scenes and opens the Purpose control
- **THEN** Relax is disabled and shows a reason such as "Voices and clinks keep the mind busy"

### Requirement: Unfit Purpose in the player
When the user plays a scene from All scenes, the player SHALL show each Purpose that does not fit the scene as disabled, with a short reason in plain words.

#### Scenario: Library opened from All scenes
- **WHEN** the user plays Library and opens the Purpose control
- **THEN** Sleep is disabled and shows a reason such as "Footsteps and coughs can wake you"

### Requirement: Sharp Elements
Each recorded scene SHALL mark as sharp each event Element whose sounds are sudden, harsh or alarming. Version 1 marks Thunder in Rain storm and Rain on a tent, Pops and log shifts in Campfire, Woodpecker in Forest, Gulls and Boat horn in Ocean beach, Brakes and Level crossing bell in Train ride, Cups and spoons, Espresso machine and Door bell in Cafe, and Far cough and Chairs and books in Library.

#### Scenario: Sharp Elements in Rain storm
- **WHEN** the app loads the Rain storm definition
- **THEN** Thunder is marked sharp and Light rain is not

### Requirement: Sharp list is provisional
The list of sharp Elements SHALL stay provisional until the owner answers the sharp questions of the listening round `prototypes/assessment/rounds/2026-11-29-tuning.json`. Each change from those answers SHALL be recorded in the scene's design notes.

#### Scenario: Owner keeps an Element calm
- **WHEN** the owner's answer marks Door bell as not sharp
- **THEN** the Cafe definition marks Door bell as not sharp

### Requirement: Paper glow art
Each scene SHALL have art drawn in code, with no image files: a sky in the current Purpose's colours with a glowing sun or moon, and three paper-cut land layers in the scene's colours with soft shadows and a fine grain. When the user pages, the far, middle and near layers SHALL move at different speeds. The player and the lock screen SHALL show the same art.

#### Scenario: Depth when paging
- **WHEN** the user drags halfway to the next page
- **THEN** the near layer has moved farther than the far layer

#### Scenario: Purpose change in the player
- **WHEN** a scene plays in the player and the user picks Sleep
- **THEN** the player's sky turns to the Sleep night sky

### Requirement: Scene details
Each scene SHALL show only one or two details: paper-cut shapes of the sources of its signature sounds, set in its land layers. The other Elements SHALL have no detail. Details SHALL move with their layer when the user pages.

#### Scenario: Campfire details
- **WHEN** Home shows the Campfire page
- **THEN** the land shows the fire and its sparks, and no owl, insects or pines

### Requirement: Detail layouts
The details of each scene SHALL follow its file `showcases/compose-scenes/<id>.js`, as placed with the layout tool `showcases/tunerr-compose.html`. These layouts SHALL stay provisional until the owner finalizes each scene in that tool. Wind details SHALL offer the classic wind spiral among their shapes.

#### Scenario: Layout from the tool
- **WHEN** the owner pastes a finished layout for Forest
- **THEN** the Forest details take the shapes, layers, places and sizes from that layout

### Requirement: Settled layouts
The owner has settled three layouts. Campfire SHALL show the fire as cut triangles on the near layer, with rising sparks above it. Rain on a tent SHALL show fine slanted rain over the sky, the paper tent with a lit door on the rise at the right, and thunder. Train ride SHALL be seen from outside: a paper train with lit windows runs slowly along a rail on the middle land, past telegraph poles, above the player's controls.

#### Scenario: Rain on a tent details
- **WHEN** Home shows Rain on a tent
- **THEN** the page shows slanted rain, the paper tent with a lit door and thunder, and no drips or wind detail

### Requirement: Details follow the sound
A detail for an event Element SHALL animate when that Element plays an event, such as an owl call, a fire pop or thunder. The animation SHALL come from the real event in the playing scene. A detail for a steady Element SHALL move slowly and without pause.

#### Scenario: Owl call
- **WHEN** Night meadow plays and its Owl plays an event
- **THEN** the owl detail moves once, at the time of the call

### Requirement: Details in Sleep
With Sleep, details SHALL be dimmer, and their motion SHALL be slower and smaller. Thunder SHALL never flash with Sleep; it MAY only brighten the far sky slowly.

#### Scenario: Thunder at night
- **WHEN** Rain storm plays with Sleep and Thunder plays an event
- **THEN** the sky brightens slowly and does not flash

### Requirement: Window scenes
Cafe and Library SHALL be seen through a window drawn in code, so the Purpose sky and an outside land stay visible. Their details SHALL sit in the room. The room wall SHALL change tone with the Purpose so that the text and buttons over it stay readable.

#### Scenario: Library window
- **WHEN** Home shows the Library page with Focus
- **THEN** the page shows the window with the day sky and the land outside

#### Scenario: Train from outside
- **WHEN** Home shows the Train ride page with Sleep
- **THEN** the page shows the train on the middle land with its windows lit, and no window frame

### Requirement: Still art with Reduce Motion
When the system setting Reduce Motion is on, the sky, the land and the details SHALL stay still, and event details SHALL not animate.

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and Campfire plays
- **THEN** the fire does not flicker and the sparks do not rise

### Requirement: Credits for every file
The CREDITS file and the in-app Credits page SHALL list every bundled audio file with its Freesound URL, author and license. Every CC-BY file SHALL have an entry.

#### Scenario: New scene added
- **WHEN** the build includes the Cafe audio
- **THEN** CREDITS lists each Cafe source, including the CC-BY ones with their authors
