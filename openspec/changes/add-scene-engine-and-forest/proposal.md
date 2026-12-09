# Proposal

## Why

The web prototypes showed that a tunable soundscape sounds natural when its sounds vary, react to each other and move through sections. The app does not exist yet. This change builds the scene engine on iPhone and proves it with one playable scene, Forest, before the other scenes and the playback features are added.

## What Changes

- Add an iPhone app project (SwiftUI, iOS 27) with the full-screen player, its land panel, Tune and Remix, playing the Forest scene. The player follows P5 Land panel in `showcases/tunerr-horizon-player.html`, which the owner chose on 2026-11-30.
- Add a scene engine built from these building blocks: Scene, Section, Dial, Reaction, Space, Element (with Sound, Timing, Placement, Movement and Controls) and Purpose.
- Element playback: beds loop with no audible seam, random events rotate through recording variants, events play in short runs from one place, distance makes a sound quieter, duller and more reverberant, and every element level always moves a little.
- Scene dynamics: Sections set Dial targets, Elements respond to Dials, Reactions let one event change another element, and one Space per Scene gives the shared reverb.
- Purpose: Relax, Focus and Sleep shape how the scene moves over a session. Their values come from `research/reports/Listening targets and tuning defaults.md`: Relax at about half size with a calm start, Focus with soft events and narrow pitch, Sleep at half size that settles over 20 minutes, drops sharp events, softens attacks and plays about 5 dB quieter. The Relax size and the Sleep event rate stay provisional until the owner's listening answers.
- Forest scene: wind (with gusts), stream, birds and woodpecker, with the sections calm, breezy, lively and hush. The woodpecker is marked sharp. The audio is the CC0 Freesound clips from the prototype.
- Add a CREDITS file that lists the source, author and license of each bundled audio file.

Out of scope for this change (the change `add-scene-finder-and-library` covers the first five):

- The Horizon Home, the Paper glow scene art and details, and the All scenes grid.
- Background playback, lock screen controls, the other-audio modes and the sleep timer.
- Saving Mixes. Settings reset when the app closes.
- The other eight recorded scenes and the Noise scene.
- The Settings screen and the in-app Credits page.
- Music scenes, the Clock and the grid Timing mode. The model must not prevent them later.
- A Mac app, an iPad layout and iCloud sync.

## Capabilities

### New Capabilities

- `element-playback`: how one Element sounds: its Sound and variants, its Timing (continuous and random), its Placement, its Movement and its Controls.
- `scene-dynamics`: the shared state of a Scene: Dials, Sections and how they change, Reactions between Elements, and the Space.
- `purpose`: how Relax, Focus and Sleep limit and shape the movement of a Scene over a session.
- `forest-scene`: the content and behavior of the Forest scene.
- `scene-player`: the screen that plays a Scene and shows its Controls.

### Modified Capabilities

None. The project has no specs yet.

## Impact

- New Xcode project and Swift source for the app, the engine and its tests.
- New audio assets in the app bundle (about 4 MB), copied as they are from `prototypes/forest/assets/`.
- New `CREDITS` file.
- No dependencies outside the iOS SDK.
