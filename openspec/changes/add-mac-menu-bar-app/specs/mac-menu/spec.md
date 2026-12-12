# Spec Delta

## Purpose

Defines the Tunerr menu on the Mac: the menu bar icon, the menu window, its horizon card and control row, the Scenes and Tune sections and when they open, the scene list, keyboard control and accessibility. The owner chose this design on 2026-11-30 as design D in `showcases/tunerr-mac.html`.

## ADDED Requirements

### Requirement: Menu bar app
The Mac app SHALL run as a menu bar item with no Dock icon and no main window. A click on the menu bar icon SHALL open the Tunerr menu, a small window directly under the icon that looks like a menu, and the menu SHALL take keyboard focus. A click outside the menu, a second click on the icon or Esc SHALL close it. While the menu is open, it SHALL stay under the icon when the icon grows or shrinks, and it SHALL close when the icon moves to another display. Closing the menu SHALL NOT stop the sound.

#### Scenario: Close while playing
- **WHEN** Forest plays and the user clicks a document window behind the open menu
- **THEN** the menu closes and Forest keeps playing

### Requirement: Right-click menu
A right click or a Control-click on the menu bar icon SHALL open a standard menu with Settings… (Command-Comma), About Tunerr and Quit Tunerr (Command-Q), in this order, with a separator above Quit Tunerr. It SHALL close the Tunerr menu if it is open. A plain click SHALL still open the Tunerr menu.

#### Scenario: Open Settings from the icon
- **WHEN** the user right-clicks the menu bar icon and picks Settings…
- **THEN** the Settings window opens in front of the other windows

#### Scenario: Control-click
- **WHEN** the Tunerr menu is open and the user Control-clicks the menu bar icon
- **THEN** the Tunerr menu closes and the menu with Settings…, About Tunerr and Quit Tunerr opens

### Requirement: Menu bar icon
The menu bar icon SHALL be a template image that follows the menu bar's colour: the SF Symbol `sun.horizon.fill` while a scene plays, and `sun.horizon` when it is paused or nothing plays. While a sleep timer runs, the time left in whole minutes SHALL show next to the icon. The icon's accessibility label SHALL name the app, the scene, whether it plays and the time left.

#### Scenario: Timer running
- **WHEN** Campfire plays with 24 minutes left on the timer
- **THEN** the menu bar shows the filled icon and "24 min", and VoiceOver reads "Tunerr, Campfire, playing, timer 24 minutes"

### Requirement: Horizon card
The top of the menu SHALL show the current scene's horizon card: the Purpose sky with its sun or moon, the scene's Paper glow land and details from the scene-library spec, the Purpose, the scene name and the current Section. The play and pause button SHALL sit on the near land's crest, in the same place for every scene. With no scene played yet, the menu SHALL show no card. In the card's place, it SHALL show the line "Silence is overrated."

#### Scenario: Paused scene
- **WHEN** the user paused Ocean beach and opens the menu
- **THEN** the card shows Ocean beach with the play button on its crest

#### Scenario: First open
- **WHEN** the user opens the menu for the first time
- **THEN** the menu shows the line "Silence is overrated.", the Scenes section and no card

### Requirement: Sections open in place
When Tune or Scenes opens, closes or replaces the other, the card, the volume slider and the control row SHALL stay where they are, and the menu SHALL grow or shrink at its bottom edge. When one section replaces the other, the old section SHALL go at once and the new one SHALL fade in, so that the two never show on top of each other. The owner asked for this on 2026-12-11.

#### Scenario: Switch from Tune to Scenes
- **WHEN** Tune is open and the user clicks Scenes
- **THEN** the card and the row do not move, Tune goes at once, and the scene list fades in as the menu grows

### Requirement: Still card art
The card SHALL show a still frame of the scene's art, also while the scene plays, because the art's motion draws poorly at the card's size. The owner chose this on 2026-12-11.

#### Scenario: Playing scene
- **WHEN** the Forest plays and the menu is open
- **THEN** the card shows the Forest's art without motion

### Requirement: Volume slider
Directly under the card, the menu SHALL always show a full-width slider for the open scene's overall volume, with `speaker.fill` at the leading end and `speaker.wave.3.fill` at the trailing end, as the Sound slider in Control Center. It SHALL change the overall volume of the scene-player spec while the scene keeps playing. VoiceOver SHALL read it as "Volume" with the value as a percent. With no card, it SHALL not show.

#### Scenario: Lower the volume from the menu
- **WHEN** Forest plays and the user drags the volume slider to the middle
- **THEN** Forest gets quieter at once and keeps playing, and VoiceOver reads "Volume, 50 percent"

### Requirement: Control row
Under the volume slider, the menu SHALL show one row of controls in this order: Remix, Sleep timer, Tune and Scenes. Tune and Scenes SHALL show their symbol and their word, and no word in the row SHALL be cut off at the menu's width, including the Sleep timer's time left. Tune and Scenes SHALL show as pressed while their section is open. With no card, the row SHALL show only the Purpose menu.

#### Scenario: Controls while playing
- **WHEN** Rain storm plays and the user opens the menu
- **THEN** the row shows Remix, Sleep timer, Tune and Scenes under the card

#### Scenario: Long timer
- **WHEN** a 480-minute timer runs and the user opens the menu
- **THEN** the row shows "480 min", "Tune" and "Scenes" in full

### Requirement: One section at a time
Tune and Scenes SHALL each open their section in place, under the control row. Opening one SHALL close the other. A second click on the same button SHALL close its section. The menu SHALL grow and shrink to fit what it shows, up to the height of the screen, and SHALL scroll inside above that height.

#### Scenario: Switch from Scenes to Tune
- **WHEN** the Scenes section is open and the user clicks Tune
- **THEN** the Scenes section closes and the Tune section opens in its place

### Requirement: Open on the list when nothing plays
When the user opens the menu and no scene plays, the Scenes section SHALL be open. When the user opens the menu and a scene plays, no section SHALL be open.

#### Scenario: Open while playing
- **WHEN** Forest plays and the user opens the menu
- **THEN** the menu shows the card and the control row only

#### Scenario: Open while paused
- **WHEN** Forest is paused and the user opens the menu
- **THEN** the menu shows the card, the control row and the open Scenes section

### Requirement: Pick a scene
A click on a scene in the list SHALL start it at once and close the Scenes section. When no scene was open, the section SHALL close when the scene has loaded, as its card comes in. The menu SHALL stay open. When another scene plays, the crossfade from the playback-session spec SHALL apply. A click on the current scene while it is paused SHALL resume it.

#### Scenario: Pick when nothing plays
- **WHEN** nothing plays and the user clicks Night meadow in the list
- **THEN** Night meadow starts, the list folds away and the menu shows the Night meadow card

### Requirement: Scene list
The Scenes section SHALL show every scene that fits the current Purpose, grouped by kind, under the kind names and in the order that Core defines, the same as on the iPhone. Within a group the scenes SHALL keep the bundled order. A group with no scene SHALL not show. Each row SHALL show the scene's SF Symbol from its scene file and its name. The current scene's row SHALL show a check mark, and a level indicator while it plays.

#### Scenario: Relax list
- **WHEN** the Purpose is Relax and the user opens Scenes
- **THEN** the list shows the Nature scenes, then Library under Urban, then the other kinds, and no Cafe or Train ride row

### Requirement: Collapsible groups
A click anywhere on a group's header in the Scenes section SHALL collapse or expand that group. The header SHALL show a disclosure chevron that turns as the group opens and closes, while the kind's name stays in place. A collapsed group SHALL show only its header, and while it hides the playing scene, the header SHALL show that scene's level indicator. Every group SHALL start expanded. The menu SHALL grow and shrink with the same animation as a section change, and at once with Reduce Motion.

#### Scenario: Collapse a group
- **WHEN** the Scenes section is open and the user clicks the Nature header
- **THEN** the Nature scenes fold away under the header, the chevron turns, and the menu shrinks to fit

#### Scenario: Collapsed over the playing scene
- **WHEN** Forest plays and the user collapses the Nature group
- **THEN** the Nature header shows the level indicator, and VoiceOver reads "Nature, collapsed, Forest playing"

### Requirement: Collapsed groups per Purpose
Each Purpose SHALL keep its own set of collapsed groups. The sets SHALL stay after the app quits and opens again.

#### Scenario: Relax keeps its groups
- **WHEN** every group is expanded, the user picks Relax and collapses every group except Music, then picks Focus and later Relax again
- **THEN** Focus shows every group expanded, and Relax again shows only Music expanded, also after Tunerr quits and opens again

### Requirement: Groups with the keyboard
In the Scenes section a group's header SHALL be a row for the arrow keys, and the arrow keys SHALL skip the scenes of a collapsed group. When the list opens or the Purpose changes, the first scene row SHALL be selected. Left SHALL collapse the group of the selected row and select its header, Right SHALL expand the group of the selected header, and Return on a header SHALL collapse or expand its group.

#### Scenario: Collapse with the keyboard
- **WHEN** the Scenes section is open, the selection is on Forest under Nature and the user presses the left arrow
- **THEN** the Nature group collapses and the Nature header is selected, and the down arrow then selects the next group's header

### Requirement: Group headers in VoiceOver
VoiceOver SHALL read a group's header as its kind with "collapsed" or "expanded", and VO-Space SHALL collapse or expand it.

#### Scenario: Expand with VoiceOver
- **WHEN** the Urban group is collapsed and the user presses VO-Space on its header
- **THEN** the group expands and VoiceOver reads "Urban, expanded"

### Requirement: Hidden scenes line
Below the list, one line SHALL name the scenes that do not fit the Purpose. Pointing at the line SHALL show each scene's reason from its fit value, and VoiceOver SHALL read the names and the reasons. The menu SHALL NOT start a hidden scene.

#### Scenario: Hidden under Sleep
- **WHEN** the Purpose is Sleep and the user points at the hidden line
- **THEN** it names Cafe and Library among the hidden scenes and shows "Coughs and moving chairs can wake you" for Library

### Requirement: Purpose on the card
The card SHALL show the Purpose as a small label over the scene name, as on the iPhone, so it is always visible while a scene is open. A click on it SHALL open a menu with Relax, Focus and Sleep, with a check mark on the current Purpose. The Scenes section SHALL have no Purpose control of its own.

#### Scenario: Change the Purpose from the card
- **WHEN** Forest plays in Relax and the user clicks the Purpose on the card and picks Focus
- **THEN** the card's label reads Focus, the sky turns to the Focus sky and the list shows the scenes that fit Focus

### Requirement: Purpose in the menu
Picking a Purpose SHALL change the list, the sky and the playing scene's Purpose, with the limits from the purpose spec. A Purpose that the current scene does not fit SHALL be disabled while that scene plays or is paused, with its reason as help text. Picking Sleep SHALL start the timer as in the sleep-timer spec.

#### Scenario: Unfit Purpose disabled
- **WHEN** Library plays and the user clicks the Purpose on the card
- **THEN** Sleep is disabled in the Purpose menu and its help text reads "Coughs and moving chairs can wake you"

### Requirement: Tune section
The Tune section SHALL show the scene's user Dials and one row per Element with the same parts and behavior as the Element rows requirement of the scene-player spec. It SHALL NOT show its own overall volume, because the volume slider stays visible above it. The scene SHALL keep playing while the user tunes.

#### Scenario: Expand a row in the menu
- **WHEN** the Tune section is open in Forest and the user clicks the expand button on the Birds row
- **THEN** the row shows its other Controls in slot order and its variant toggles

### Requirement: Remix in the menu
The Remix button SHALL work as the Remix requirement of the scene-player spec. The menu SHALL show the Undo offer for 5 s, and Command-Z SHALL also undo while the offer shows. The offer SHALL fade in and out, and SHALL show and hide at once with Reduce Motion.

#### Scenario: Undo with the keyboard
- **WHEN** the user clicks Remix and presses Command-Z within 5 s
- **THEN** the Volumes and the Section from before come back

### Requirement: Sleep timer in the menu
The Sleep timer button SHALL open a menu with the choices of the Timer button requirement of the sleep-timer spec. While a timer runs, the button SHALL show the time left.

#### Scenario: Set a timer from the menu
- **WHEN** the user picks 30 minutes from the Sleep timer menu
- **THEN** the button and the menu bar icon show the time left

### Requirement: Sleep menu is dark
With the Purpose Sleep, the menu SHALL use the dark appearance whatever the system setting is. With other Purposes it SHALL follow the system setting.

#### Scenario: Sleep in light mode
- **WHEN** the Mac is in light mode and the user picks Sleep
- **THEN** the menu turns dark

### Requirement: Keyboard in the menu
While the menu is open, Space SHALL play or pause, 1, 2 and 3 SHALL pick Relax, Focus and Sleep, T SHALL toggle Tune, L SHALL toggle Scenes, R SHALL remix, Command-Comma SHALL open Settings, and Esc and Command-W SHALL close the menu. In the Scenes section, the arrow keys SHALL move through the rows, and Return SHALL start the selected scene, or, on a header, collapse or expand its group. Keys SHALL not act while a slider has focus, the volume slider included, except Esc and Command-W.

#### Scenario: Pick with the keyboard
- **WHEN** the Scenes section is open and the user presses the down arrow twice and Return
- **THEN** the third scene in the list starts

### Requirement: Accessible menu
Every control in the menu SHALL have a VoiceOver label that names its scene or Element and its purpose. When Reduce Motion is on, the art SHALL stay still and sections SHALL open and close without a height animation: with Reduce Motion, a section SHALL fade in over 0.16 s and close at once.

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the user clicks Tune
- **THEN** the window grows at once, the Tune section fades in over 0.16 s with no growing motion, and the card's art does not move

### Requirement: Fast to open
The menu SHALL show its card fully drawn in its first frame, with no empty or partly drawn art.

#### Scenario: Open after a long time closed
- **WHEN** a scene has played for an hour with the menu closed and the user opens the menu
- **THEN** the first frame of the menu already shows the complete card
