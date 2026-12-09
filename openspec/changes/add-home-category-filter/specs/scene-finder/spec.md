# Spec Delta

## ADDED Requirements

### Requirement: Kind row
Home SHALL show a row of kind words under the Purpose words. The first word SHALL be All. After All, the row SHALL show each kind that has one or more Scenes in the full stream of the current Purpose. The order SHALL be Nature, Urban, Music, Noise. The row SHALL not show a kind that has no Scene in that stream. The word of the chosen kind SHALL stay lit. The owner chose this row on 2026-12-03 (variant A2 of `showcases/tunerr-category-nav.html`).

#### Scenario: Relax row
- **WHEN** Home shows Relax with the bundled Scenes
- **THEN** the row shows All, Nature, Urban, Music and Noise in this order, and All is lit

#### Scenario: Kind with no Scene in a Purpose
- **WHEN** no Urban Scene fits the current Purpose
- **THEN** the row of that Purpose shows no Urban word

### Requirement: Filter by kind
A tap on a kind word SHALL filter the stream of the current Purpose to the Scenes of that kind. A tap on All SHALL show the full stream. A filtered stream SHALL keep the order of the full stream. Each page caption SHALL count the pages of the filtered stream. A kind change SHALL not change the stream of another Purpose.

#### Scenario: Music in Relax
- **WHEN** Home shows Relax and the user taps Music
- **THEN** the stream has a page for each Music Scene that fits Relax and no other page, and Music is lit
- **AND** the first caption says "Music, scene 1 of N". N is the number of Music Scenes that fit Relax

#### Scenario: Back to All
- **WHEN** Relax shows Music and the user taps All
- **THEN** the stream has a page for every Scene that fits Relax

#### Scenario: Other Purpose unchanged
- **WHEN** the user taps Music in Relax and then swipes to Focus
- **THEN** Focus shows its full stream and All is lit in the Focus row

### Requirement: Page after a kind change
After a kind change, Home SHALL stay on the Scene that showed before the change if that Scene is in the new stream. If that Scene is not in the new stream, Home SHALL show the first page of the new stream.

#### Scenario: Scene stays
- **WHEN** Relax shows All on the Lo-fi page and the user taps Music
- **THEN** Home shows the Lo-fi page of the Music stream

#### Scenario: Scene leaves
- **WHEN** Relax shows All on the Forest page and the user taps Music
- **THEN** Home shows the first page of the Music stream

### Requirement: Kind per Purpose
Each Purpose SHALL keep its own chosen kind. The app SHALL keep each chosen kind when it quits and opens again. On first launch, every Purpose SHALL show All. The chosen kinds SHALL stay on the device and SHALL not sync to other devices.

#### Scenario: Two Purposes, two kinds
- **WHEN** the user taps Music in Focus, swipes to Sleep and taps Nature, then swipes back to Focus
- **THEN** Focus shows Music, and Sleep shows Nature when the user swipes to it again

#### Scenario: Kept after a relaunch
- **WHEN** the user taps Music in Focus, quits the app and opens it again on Focus
- **THEN** the Focus stream shows only Music Scenes and Music is lit

#### Scenario: First launch
- **WHEN** the user opens the app for the first time
- **THEN** the rows of Relax, Focus and Sleep show All lit

### Requirement: Fallback to All
When the saved kind of a Purpose has no Scene in the full stream of that Purpose, Home SHALL show All for that Purpose. This can occur after a Scene file changes.

#### Scenario: Saved kind has no Scene
- **WHEN** the saved kind of Sleep is Urban and no Urban Scene fits Sleep
- **THEN** Sleep shows its full stream, All is lit, and the row shows no Urban word

### Requirement: Last pick ignores the kind
The last pick SHALL not depend on the chosen kind. The bottom row SHALL show the last pick of the current Purpose when the kind of that Scene is not the chosen kind.

#### Scenario: Last pick outside the filter
- **WHEN** the last pick for Relax is Forest and Relax shows Music
- **THEN** the bottom row shows Forest as the last pick, and one tap starts it

### Requirement: Kind row during a swipe
During a sideways swipe, the kind row SHALL fade out and in with the captions. A sideways swipe that starts on the kind row SHALL change the Purpose and SHALL not change the kind.

#### Scenario: Row fades with the captions
- **WHEN** the user holds a drag halfway from Relax to Focus
- **THEN** the kind row and the captions have the same opacity

#### Scenario: Swipe that starts on the row
- **WHEN** Relax shows All and the user swipes left from the word Music
- **THEN** Home shows Focus, and the kind of Relax is still All

### Requirement: Kind row hit areas
Each kind word SHALL have a hit area of 44 pt or more in width and in height. The hit areas of two kind words SHALL not overlap.

#### Scenario: Tap on All
- **WHEN** the user taps 20 pt above the middle of the word All
- **THEN** All is lit

### Requirement: Swipe hint above the Purpose words
The first-launch swipe hint SHALL show above the Purpose words, so that the kind row has the place under the words. The hint SHALL not overlap the Purpose words, the kind row or the top buttons.

#### Scenario: Hint and row on first launch
- **WHEN** the user opens the app for the first time
- **THEN** the swipe hint shows above the word Relax, and the kind row shows under it

### Requirement: Sun below the kind row
On Home, the sun or the moon and its bright inner glow SHALL stay below the kind row. This SHALL apply at rest and at every point of a sideways swipe. The sun or the moon SHALL keep its place on its arc when the arc is below the row.

#### Scenario: Focus sun
- **WHEN** Home shows Focus at rest
- **THEN** the sun shows below the kind row, in the middle of the screen width

#### Scenario: Relax sun
- **WHEN** Home shows Relax at rest
- **THEN** the sun shows at the same place as before this change

### Requirement: Kind row with VoiceOver
VoiceOver SHALL read each kind word as a button with the name of its kind. VoiceOver SHALL read the lit word as selected. After a kind change, VoiceOver SHALL say the kind, the number of Scenes in the new stream and the name of the Scene that shows. VoiceOver focus SHALL stay on the tapped word.

#### Scenario: Pick Music with VoiceOver
- **WHEN** VoiceOver is on, Relax shows All on the Forest page, and the user activates Music
- **THEN** VoiceOver says "Music", the number of Music Scenes that fit Relax and the name of the first Music Scene, and reads Music as selected

### Requirement: Kind change motion
A kind change SHALL fade the pages and the captions out and the new stream in, with no slide. The lit mark SHALL move to the new word with no slide. With Reduce Motion on, a kind change SHALL use the same fade.

#### Scenario: Kind change with Reduce Motion
- **WHEN** Reduce Motion is on and the user taps Music in Relax
- **THEN** the Music stream fades in, and no page, caption or lit mark slides

### Requirement: Kinds from the scene files
The kinds in the row and their order SHALL come from the shared scene kinds and the bundled scene files. The iPhone app and the Mac app SHALL not keep their own list of Scenes or kinds.

#### Scenario: New Scene file
- **WHEN** a new Scene file of kind Music that fits Sleep is bundled
- **THEN** the Sleep row and the Sleep Music stream include it, with no change to the app code

## MODIFIED Requirements

### Requirement: Scene stream
The Listen tab SHALL show one full-screen page per scene that fits the current Purpose and has the Purpose's chosen kind, in a vertical stream. With the kind All, the stream SHALL have a page for every scene that fits the Purpose. A vertical swipe SHALL move to the next or the previous page. Each page SHALL show the scene's art and a caption with the scene's kind as a label, its name, its one-line description and the user's named Mixes for that scene.

#### Scenario: Sleep stream
- **WHEN** Home shows Sleep with the kind All
- **THEN** the stream has a page for every scene that fits Sleep and no page for Cafe or Library

#### Scenario: Page down
- **WHEN** the user swipes up on the Forest page
- **THEN** the next scene's page moves into place and its caption shows its kind, name and description

### Requirement: Surprise me
As soon as a Purpose is shown, Home SHALL offer Surprise me. It SHALL start at once a scene from the Purpose's stream, filtered by the Purpose's chosen kind, and SHALL prefer scenes that the user has played least. A pull down at the top of the stream past 96 pt SHALL also run Surprise me.

#### Scenario: Surprise under Sleep
- **WHEN** Home shows Sleep and the user taps Surprise me
- **THEN** a scene that fits Sleep starts, and it is one of the scenes the user has played least

#### Scenario: Pull to surprise
- **WHEN** the user is on the first page and pulls down 120 pt and lets go
- **THEN** Surprise me runs

#### Scenario: Surprise inside the kind
- **WHEN** Relax shows Music and the user taps Surprise me
- **THEN** a Music scene that fits Relax starts
