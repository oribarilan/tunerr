# Spec Delta

## Purpose

Defines the screen that plays a Scene: the full-screen player, its land panel with the control bar, Tune with the element mixer, Remix, and the hidden test panel. The `add-scene-finder-and-library` change adds the Paper glow art, the shared transition from Home and the Timer and Save buttons.

## ADDED Requirements

### Requirement: Full-screen player
The player SHALL fill the screen with the Scene's art and SHALL show the Scene name, the current Section and one large play and pause button. A plain color field per Scene is enough for the art in this change.

#### Scenario: Open a Scene
- **WHEN** the user opens the Forest
- **THEN** the player shows "Forest", the current Section name and the play button over the Forest's art

### Requirement: Player layout
The player SHALL follow P5 Land panel in `showcases/tunerr-horizon-player.html`, chosen by the owner on 2026-11-30. The Scene's nearest layer SHALL be the panel: it rises a little and carries the play button on its crest, the user Dials below it and the control bar. Every Scene SHALL put these controls in the same places, and its art SHALL fit around them. An indoor Scene SHALL use a surface such as a table edge as its panel.

#### Scenario: Controls kept
- **WHEN** the player is open
- **THEN** the name, the Section, play and pause, the user Dials, the Purpose control, Remix and Tune are all reachable

#### Scenario: Same places in every Scene
- **WHEN** the user opens Campfire and then Train ride
- **THEN** the play button, the Dials and the control bar are in the same places in both

### Requirement: Controls rest
While the Scene plays with Tune and every menu closed, after 4 s without a touch the controls SHALL fade and the panel SHALL sink to its Home height. The name and the Section SHALL stay. The first tap after that SHALL only bring the controls back. A paused Scene SHALL never rest. With Reduce Motion the panel SHALL move at once and the controls SHALL fade.

#### Scenario: Rest and wake
- **WHEN** the Scene plays and the user does not touch the screen for 4 s, then taps the play button's place
- **THEN** the controls fade and the panel sinks, and the tap brings them back without pausing

### Requirement: Play and pause
Play SHALL fade the Scene in over about 1 second. Pause SHALL fade it out over about 1 second and then stop all audio.

#### Scenario: Pause
- **WHEN** the Scene plays and the user taps pause
- **THEN** the sound fades out within about 1 second and then stops

### Requirement: Play while the phone is in silent mode
The app SHALL play the Scene when the iPhone's silent switch is on.

#### Scenario: Silent switch on
- **WHEN** the silent switch is on and the user taps play
- **THEN** the Scene is audible

### Requirement: User Dials on the player
The player SHALL show a slider for each Dial that the user sets (for example Intensity in Rain storm). It SHALL show no other Dials. A Scene with no user Dials SHALL show only its Section.

#### Scenario: Scene without user Dials
- **WHEN** the user opens the Forest
- **THEN** the player shows no Dial sliders

### Requirement: Control bar
The player SHALL show the Purpose as a small label above the Scene name, and a tap on it SHALL open the Purpose choices. The player SHALL have a control bar on the panel with a Remix button and a Tune button. Other changes MAY add buttons to the bar. The bar's place on the screen SHALL follow the player layout.

#### Scenario: Purpose control
- **WHEN** the user taps the Purpose label and picks Focus
- **THEN** the Scene continues with the Focus limits and the label shows Focus

### Requirement: Tune on the panel
The Tune button SHALL pull the panel higher while the Scene keeps playing, to show the overall volume and one row per Element. Dragging the panel's top edge up SHALL open Tune and dragging it down SHALL close it. A drag past 130 pt or a fast flick SHALL complete the move; a shorter drag SHALL spring back.

#### Scenario: Tune while playing
- **WHEN** the Scene plays and the user opens Tune
- **THEN** the sound continues without a break and the sky, the name and the Section stay visible above the panel

#### Scenario: Close Tune by drag
- **WHEN** Tune is open and the user drags the panel's top edge down 200 pt
- **THEN** the panel sinks back and the Dials and the control bar show again

### Requirement: Element rows
Each Element row SHALL show the Element's name, its Volume slider and an activity dot that lights up when the Element plays an event or a gust. A tap on the row's expand button SHALL show its other Controls in slot order and its variant toggles.

#### Scenario: Expand a row
- **WHEN** the user taps the expand button on the Birds row
- **THEN** the row shows the Amount and Distance controls and the variant toggles A, B and C

### Requirement: Overall volume
The overall volume SHALL change the level of the whole Scene without changing any Element's Volume.

#### Scenario: Overall volume down
- **WHEN** the user lowers the overall volume
- **THEN** all Elements get quieter by the same amount and their own Volume controls do not move

### Requirement: Remix
Remix SHALL give each Element a new random Volume inside the current Purpose's limits and SHALL start a new Section that the Purpose allows. The player SHALL then offer Undo for 5 s, which restores the Volumes and the Section from before. The limits are provisional until the owner tunes them by ear.

#### Scenario: Remix and undo
- **WHEN** the Forest plays in Focus and the user taps Remix, then Undo within 5 s
- **THEN** the Volumes and the Section change inside the Focus limits, and Undo brings back the ones from before

### Requirement: Sleep is always dark
With the Purpose Sleep, the player SHALL use a dark, dim appearance whatever the system setting is. With other Purposes it SHALL follow the system setting.

#### Scenario: Sleep in light mode
- **WHEN** the phone is in light mode and the user picks Sleep
- **THEN** the player turns dark and dim

### Requirement: Test panel
The app SHALL have a test panel, hidden by default, that holds the fast-forward switch and the line that names the latest Section change or Reaction. A long press on the Scene name SHALL open it.

#### Scenario: Open the test panel
- **WHEN** the user opens the test panel
- **THEN** it shows the fast-forward switch and the latest event line

### Requirement: Accessible controls
Every control SHALL have a VoiceOver label that names its Element and its purpose, and SHALL work with Dynamic Type.

#### Scenario: VoiceOver on a slider
- **WHEN** VoiceOver focuses the birds' Amount slider
- **THEN** VoiceOver reads the Element name, the control label and its current value
