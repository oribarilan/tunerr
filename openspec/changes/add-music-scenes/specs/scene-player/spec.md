# Spec Delta

## MODIFIED Requirements

### Requirement: Tune on the panel
The Tune button SHALL pull the panel higher while the Scene keeps playing, to show the overall volume, a Dials group when the Scene has user Dials, and one row per Element. The Dials group SHALL show each user Dial's name, its slider and its value in words, because the panel hides the user Dials while Tune is open. Dragging the panel's top edge up SHALL open Tune and dragging it down SHALL close it. A drag past 130 pt or a fast flick SHALL complete the move; a shorter drag SHALL spring back.

#### Scenario: Tune while playing
- **WHEN** the Scene plays and the user opens Tune
- **THEN** the sound continues without a break and the sky, the name and the Section stay visible above the panel

#### Scenario: Close Tune by drag
- **WHEN** Tune is open and the user drags the panel's top edge down 200 pt
- **THEN** the panel sinks back and the Dials and the control bar show again

#### Scenario: Dials in Tune
- **WHEN** the user opens Tune in Lo-fi
- **THEN** Tune shows a Dials group with the Tempo slider and its value, such as "80 BPM", above the Element rows

### Requirement: Element rows
Each Element row SHALL show the Element's name, its Volume slider and an activity dot that lights up when the Element plays an event or a gust. A tap on the row's expand button SHALL show its other Controls in slot order and its variant toggles. A composed Element SHALL show no variant toggles, because its composer picks the recording of each note; a composed Element with no other Controls SHALL have no expand button.

#### Scenario: Expand a row
- **WHEN** the user taps the expand button on the Birds row
- **THEN** the row shows the Amount and Distance controls and the variant toggles A, B and C

#### Scenario: Composed row
- **WHEN** the user opens Tune in Lo-fi and taps the expand button on the Keys row
- **THEN** the row shows its Amount and Distance controls, Comping and Space, and no variant toggles

### Requirement: Remix
Remix SHALL give each Element a new random Volume inside the current Purpose's limits and SHALL start a new Section that the Purpose allows. In a music scene, only the composed Elements SHALL get a new Volume, and each composed Element that has an Amount SHALL also get a new random Amount inside the same limits. The player SHALL then offer Undo for 5 s, which restores the Volumes, the Amounts and the Section from before. The limits are provisional until the owner tunes them by ear.

#### Scenario: Remix and undo
- **WHEN** the Forest plays in Focus and the user taps Remix, then Undo within 5 s
- **THEN** the Volumes and the Section change inside the Focus limits, and Undo brings back the ones from before

#### Scenario: Remix in a music scene
- **WHEN** Lo-fi plays in Relax and the user taps Remix, then Undo within 5 s
- **THEN** the composed layers get new Volumes and Amounts inside the Relax limits, the vinyl hiss and rumble keep their Volumes, and Undo brings back the Volumes, the Amounts and the Section from before
