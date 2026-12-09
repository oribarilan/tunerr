# Spec Delta

## Purpose

Defines Home: the Horizon scene stream in the Paper glow look. The user picks a Purpose with a sideways swipe and a scene by paging, and Surprise me and the last pick sit in a bottom row that stays open. The look of each page is in the scene-library spec. The owner chose this design on 2026-11-29 from `showcases/tunerr-stream.html` (S2 Horizon) and `showcases/tunerr-horizon-finalists.html` (M2 Paper glow).

## ADDED Requirements

### Requirement: Scene stream
The Listen tab SHALL show one full-screen page per scene that fits the current Purpose, in a vertical stream. A vertical swipe SHALL move to the next or the previous page. Each page SHALL show the scene's art and a caption with the scene's kind as a label, its name, its one-line description and the user's named Mixes for that scene.

#### Scenario: Sleep stream
- **WHEN** Home shows Sleep
- **THEN** the stream has a page for every scene that fits Sleep and no page for Cafe or Library

#### Scenario: Page down
- **WHEN** the user swipes up on the Forest page
- **THEN** the next scene's page moves into place and its caption shows its kind, name and description

### Requirement: Home buttons
Home SHALL show an All scenes button and a Settings button at the top. They SHALL stay in place while the user swipes or pages.

#### Scenario: Settings from any page
- **WHEN** the user has paged to the third scene of Focus and taps Settings
- **THEN** the Settings screen opens

### Requirement: Purpose by swipe
A sideways swipe anywhere on the stream SHALL change the Purpose. A swipe to the left SHALL go to the next Purpose and a swipe to the right to the previous one, in the order Relax, Focus, Sleep, and the order SHALL wrap. The Purpose words at the top SHALL show the current Purpose and its two neighbours. A tap on a neighbour word SHALL also change the Purpose.

#### Scenario: Wrap from Sleep
- **WHEN** Home shows Sleep and the user swipes left
- **THEN** Home shows Relax

#### Scenario: Tap a neighbour word
- **WHEN** Home shows Relax and the user taps the word Focus
- **THEN** Home shows Focus

### Requirement: The swipe follows the finger
After the finger moves 8 pt, the gesture SHALL lock to one direction. During a sideways drag, the sky SHALL blend toward the next Purpose's sky in step with the drag, and the sun or moon SHALL move along its arc. A release past 30% of the screen width, or a fast flick, SHALL complete the change with a spring. A shorter release SHALL spring back.

#### Scenario: Half drag
- **WHEN** the user drags sideways across half the screen width and lets go
- **THEN** the Purpose changes, and during the drag the sky was halfway between the two Purposes

#### Scenario: Short drag
- **WHEN** the user drags sideways across 20% of the screen width and lets go slowly
- **THEN** the Purpose stays the same and the sky springs back

### Requirement: Purpose sky
The sky SHALL show the current Purpose: dusk with a low sun for Relax, day with a high sun for Focus, and night with a moon and stars for Sleep. Text on the sky SHALL stay readable at every point of a swipe.

#### Scenario: Sleep sky
- **WHEN** Home shows Sleep
- **THEN** the sky is dark with stars and a moon

#### Scenario: Readable mid swipe
- **WHEN** the user holds a drag halfway from Focus to Sleep
- **THEN** the Purpose words and the caption keep enough contrast to read

### Requirement: Surprise me
As soon as a Purpose is shown, Home SHALL offer Surprise me. It SHALL start at once a scene that fits the Purpose, and SHALL prefer scenes that the user has played least. A pull down at the top of the stream past 96 pt SHALL also run Surprise me.

#### Scenario: Surprise under Sleep
- **WHEN** Home shows Sleep and the user taps Surprise me
- **THEN** a scene that fits Sleep starts, and it is one of the scenes the user has played least

#### Scenario: Pull to surprise
- **WHEN** the user is on the first page and pulls down 120 pt and lets go
- **THEN** Surprise me runs

### Requirement: Last pick
Home SHALL offer the user's last pick for the current Purpose directly after Surprise me in the bottom row, smaller and quieter than Surprise me. A pick SHALL be a scene with its auto-saved settings or a named Mix. Tapping it SHALL start it at once. With no history for that Purpose, Home SHALL show no last pick. While a scene is open in the session, the playing scene SHALL take the last pick's place, as the Bottom layout requirement says.

#### Scenario: Last pick for Relax
- **WHEN** the user last used Relax with the named Mix "Forest, few birds" and Home shows Relax
- **THEN** "Forest, few birds" shows next to Surprise me, and one tap starts it

### Requirement: Bottom layout
Home SHALL show Surprise me, the last pick and the two tabs in one glass row at the bottom, as in the open row of B6 Collapsing dock in `showcases/tunerr-horizon-bottom.html`, chosen by the owner on 2026-11-30. The row SHALL always be open: on every page, after every page change and Purpose change, and with no time limit. It SHALL not shrink. The owner chose the always-open row on 2026-12-02.

#### Scenario: Open on a later page
- **WHEN** the user pages down to the third page of Relax and waits 5 s
- **THEN** Surprise me, the last pick and the tabs show and respond to a tap

#### Scenario: Open after a Purpose change
- **WHEN** the user is on the third page of Relax and swipes to Focus, then waits 5 s
- **THEN** the row is open on the Focus page

### Requirement: Playing scene in the bottom row
While a scene is open in the session, playing or paused, and the player is closed, the row SHALL show that scene in the last pick's place: its small art, its name (the Mix name for a Mix), a level icon and a play/pause button. The owner chose this on 2026-12-02. The button SHALL play or pause the scene without opening the player. A tap on the rest of the slot SHALL open the player from the small art with no restart and no crossfade. With no scene in the session, the row SHALL not change.

#### Scenario: Pause from the row
- **WHEN** the user plays Forest, closes the player and taps the play/pause button in the row
- **THEN** the row shows Forest with a Play button, and the player stays closed

#### Scenario: Open the playing scene again
- **WHEN** Forest plays with the player closed and the user taps Forest in the row
- **THEN** the player grows from the small art and shows Forest, which plays on with no restart

### Requirement: Level icon
The level icon in the row SHALL animate while the scene plays, and SHALL stay still while it is paused or Reduce Motion is on.

#### Scenario: Level icon on a later page
- **WHEN** Forest plays with the player closed and the user pages down to the third page
- **THEN** the row still shows Forest with the moving level icon

### Requirement: Playing scene's page
While a scene is open in the session, its page in the stream SHALL show "Playing" with a level icon in place of "Tap to play" while the scene plays, and "Paused" with a still level icon while it is paused. The level icon SHALL follow the Level icon requirement. Every other page SHALL show "Tap to play". A tap on the session scene's page SHALL open the player from the page's land with no restart: a paused scene SHALL stay paused, as a tap on the scene in the row does.

#### Scenario: Paused scene's page
- **WHEN** the user plays Forest, closes the player and pauses Forest from the row
- **THEN** Forest's page shows "Paused", and a tap on the page opens the player with Forest still paused

### Requirement: Open and close the player
Tapping a page SHALL open the player with a shared transition: the scene's landscape grows to fill the screen and its name moves to its place in the player. Dragging the player down SHALL close it, following the finger. A release past 130 pt, or a fast flick, SHALL close it. A shorter release SHALL spring back.

#### Scenario: Close by drag
- **WHEN** the player is open and the user drags it down 200 pt and lets go
- **THEN** the player shrinks back into its page on Home

#### Scenario: Drag that springs back
- **WHEN** the user drags the player down 60 pt and lets go slowly
- **THEN** the player stays open

### Requirement: Tabs
Home SHALL have two tabs: Listen, which holds the scene stream, and My mixes. The My mixes tab is defined in the mixes spec.

#### Scenario: Switch to My mixes
- **WHEN** the user taps My mixes
- **THEN** the My mixes tab shows Saved and History

### Requirement: First launch
When the user has no history, Home SHALL open on Relax at its first page, SHALL show no last pick and SHALL show no intro screens.

#### Scenario: First open
- **WHEN** the user opens the app for the first time
- **THEN** Home shows the Relax stream with Surprise me and no last pick

### Requirement: Launch into Home
The iPhone app SHALL have no splash screen. The system launch screen SHALL be one plain colour with no name, logo or text.

#### Scenario: Launch screen
- **WHEN** the app starts from closed
- **THEN** the system launch screen shows one plain colour with no name, logo or text, and Home follows it with no screen between them

### Requirement: Launch colour
The launch colour's light value SHALL be near Home's first frame on Relax in light mode. Its dark value SHALL be between Home's first frame on Relax in dark mode and on Sleep, because a launch in dark mode is often a Sleep launch at night.

#### Scenario: Launch in dark mode
- **WHEN** the app starts from closed in dark mode
- **THEN** the launch colour lies between Home's first frame on Relax in dark mode and Home's first frame on Sleep

### Requirement: Home's first frame
Home's first frame SHALL show the sky, the land and the text of the Purpose that Home opens on, all at once. Nothing SHALL wait for the audio engine or a timer before that frame.

#### Scenario: First frame
- **WHEN** the app starts from closed and its last session used Sleep
- **THEN** the launch colour gives way to Home with the Sleep sky, the Forest land, the Purpose words and the caption in one frame, with no black frame, no Tunerr name and no Relax frame between them

### Requirement: All scenes
The All scenes button SHALL open a grid of every scene with no Purpose filter. A filter SHALL offer All, Nature, Urban and Noise. Scenes that fit no current Purpose SHALL be reachable here.

#### Scenario: Open All scenes
- **WHEN** the user taps All scenes
- **THEN** the grid shows every version 1 scene, Cafe and Library included

#### Scenario: Filter by kind
- **WHEN** the user picks the Urban filter
- **THEN** the grid shows Cafe, Library and Train ride only

### Requirement: Setup sheet on first use
The first time the user starts a scene with a Purpose, from a page, Surprise me or the last pick, the setup sheet of the profile capability SHALL open before playback starts, when that Purpose has questions with no answer. After Done or Skip, the scene SHALL start.

#### Scenario: First Sleep start
- **WHEN** the user taps a Sleep page for the first time and has answered no questions
- **THEN** the Sleep setup sheet opens, and the scene starts after Done or Skip

### Requirement: Profile effects on Home
Scenes that the profile switch Hide people sounds removes SHALL leave the stream, Surprise me and the last pick, and SHALL stay in All scenes. With Steady first on, steady scenes SHALL come first in the Relax and Sleep streams, and Surprise me SHALL prefer them for those Purposes.

#### Scenario: Hidden but reachable
- **WHEN** Hide people sounds is on and Home shows Focus
- **THEN** the stream has no Library page, and All scenes still shows Library

#### Scenario: Steady first order
- **WHEN** Steady first is on and Home shows Sleep
- **THEN** the steady scenes come before Forest in the stream

### Requirement: Reduce Motion on Home
When the system setting Reduce Motion is on, a Purpose change and a page change SHALL be a short crossfade instead of a slide, the sun or moon SHALL fade to its new place, and the art SHALL stay still.

#### Scenario: Swipe with Reduce Motion
- **WHEN** Reduce Motion is on and the user swipes from Relax to Focus
- **THEN** the Focus page fades in with no sliding motion
