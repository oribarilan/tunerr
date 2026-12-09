# Tasks

## 0. Code layout

- [ ] 0.1 Split the app code into Common, iOS and macOS as design decision 11 describes, and verify that the engine and Common tests pass, the iOS UI tests pass, the lint shows no findings, and the Mac app builds, launches and plays the Forest (Waiting on the owner: launch the Mac app and play the Forest (tests, UI tests, lint and the Mac build pass).)
- [x] 0.2 Open the app on a plain list of the bundled scenes with a Settings button until the Listen tab exists, and remove the list in 4.1

## 1. Checks first

- [ ] 1.1 On a device, play audio with `.mixWithOthers` in the background, start a podcast, and record whether `silenceSecondaryAudioHintNotification` arrives; write the result into design.md decision 6 and verify that the chosen duck method lowers the level with the screen locked (Waiting on the owner: the podcast check on a device.)

## 2. Scene library

- [x] 2.1 Add `kind`, `fit` (from the scene-library spec, Cafe's Focus fit `false` until the owner confirms), `sharp` per event Element (the provisional list) and `art` (palette, ridges, window frame, details from `showcases/compose-scenes/<id>.js`) to every `Resources/Scenes/*.json`, and verify with a unit test that every bundled scene decodes its art with three land layers and that Cafe and Library have a window
- [x] 2.2 Bundle the eight new scene files and their `assets/` clips, and verify with a unit test that every bundled scene decodes, every source has a bundled clip and a credit, and every Purpose has a fit value
- [x] 2.3 Generate `CREDITS` and the Credits page data from every `raw/meta.json`, and verify that every CC-BY source appears with its author
- [ ] 2.4 Build the Noise scene: three `AVAudioSourceNode` generators, the defaults and the single Steady Section, and verify with an offline render that the spectrum slopes match white, pink and brown within 1 dB per octave and that the render block allocates nothing (Instruments, Allocations) (Waiting on the owner: the Instruments Allocations check of the render block (the slope test passes).)
- [ ] 2.5 Build the Paper glow art from each scene's `art` settings: the Purpose sky with the sun or moon, three land layers drawn once as shadowed images, the tiled grain, the window frame for Cafe and Library, Train ride's train on the middle land, and verify on the simulator for all ten scenes in every Purpose, with Reduce Motion on and off (Waiting on the owner: look at the art screenshots.)
- [x] 2.6 Add the scene details: shapes in their layers, steady details on a slow timeline, event details driven by the conductor's events, dimmer and calmer in Sleep, no thunder flash in Sleep, still with Reduce Motion, and verify the owl-call, thunder-at-night and Reduce Motion scenarios on the simulator
- [ ] 2.7 Apply each detail layout the owner finishes in `showcases/tunerr-compose.html` (Campfire and Rain on a tent are settled), and verify each scene page against the owner's pasted layout

## 3. Storage and Mixes

- [x] 3.1 Add the SwiftData models `SceneState`, `NamedMix` and `PlayRecord`, with changes stored as control path to value, and verify with a unit test that a changed default reaches an untouched value
- [x] 3.2 Save and restore each scene's state automatically, and verify the reopen-a-scene scenario on the simulator
- [x] 3.3 Add Save in the player's control bar with the "Forest 2" style name, and the My mixes tab with Saved (play, rename, delete with confirmation) and History (newest first, tap to play), and verify the save, delete and play-from-History scenarios on the simulator

## 4. Scene finder

- [x] 4.1 Build the Listen tab: one page per fitting scene in a vertical pager with layer depth, the caption with kind, name, description and Mix chips, the All scenes and Settings buttons, and the first-launch state, and verify the Sleep stream, page-down and first-open scenarios in UI tests
- [ ] 4.2 Add the sideways Purpose drag with the 8 pt direction lock, the sky blend, the sun or moon arc, the 30% release threshold, flicks, wrapping and the Purpose words, and verify the wrap, neighbour-word, half-drag, short-drag and readable-mid-swipe scenarios in UI tests (Waiting on the owner: look at the text halfway through a swipe from Focus to Sleep; the halo rule is checked by a unit test, and the wrap, neighbour-word, half-drag and short-drag UI tests pass.)
- [x] 4.3 Add Surprise me (preferring the scenes played least) and the pull past 96 pt, and the last pick after Surprise me, and verify Surprise me in a unit test with a seeded generator and a sample play history, and the last-pick scenario in a UI test
- [x] 4.4 Build the bottom row (the open row of B6 Collapsing dock): Surprise me, the last pick and the tabs in one glass row that is always open (owner, 2026-12-02); verify the open-on-a-later-page and open-after-a-Purpose-change scenarios in UI tests
- [x] 4.5 Build the player overlay with the shared transition and drag to close (130 pt or a flick), and verify the close-by-drag and springs-back scenarios on the simulator
- [x] 4.6 Build All scenes with the kind filter and the disabled unfit Purposes with reasons in the player, and verify the open, filter, Library and Cafe-and-Relax scenarios on the simulator
- [x] 4.7 Add Reduce Motion crossfades for Purpose and page changes, and verify the swipe-with-Reduce-Motion scenario on the simulator
- [x] 4.8 Remove the launch view, so that the app opens straight into Home: a plain launch colour (light near Relax, dark between dark Relax and Sleep) from `iOS/Assets.xcassets`, the catalog read before the first frame and the first Purpose set before it, and verify the First frame scenario with simulator recordings of cold launches in light and dark, first launch and Sleep (The owner approved the move of the credit line to About on 2026-12-03.)

## 5. Playback session

- [ ] 5.1 Add background playback and the play, pause and toggle remote commands with the scene name and art, and verify on a device that the lock screen shows them and AirPods pause the scene (Waiting on the owner: the lock screen and AirPods check on a device.)
- [ ] 5.2 Add the three other-audio modes with Pause other audio as the default (changed from Duck on 2026-12-02: the owner confirmed on a device that iOS shows lock screen controls only for a session without `.mixWithOthers`), and verify the podcast and pause-other-audio scenarios on a device (Waiting on the owner: the podcast and pause-other-audio checks on a device.)
- [ ] 5.3 Handle interruptions, and verify the phone call scenario on a device (Waiting on the owner: the phone call check on a device.)
- [ ] 5.4 Add the 4-second crossfade between scenes, and verify on the simulator that switching from Forest to Ocean beach leaves no silence (Waiting on the owner: listen on the simulator for a gap when Home switches from Forest to Ocean beach; the UI test of the switch from Home and the crossfade unit test pass.)

## 6. Sleep timer

- [x] 6.1 Add the Timer button with presets, custom time, Off and the countdown, the 45-minute Sleep default, and the memory of the Sleep choice, and verify the set-a-timer and first-Sleep-session scenarios
- [x] 6.2 Add the smooth 10-minute fade (second half for timers under 20 minutes) through the conductor and the pause behavior, and verify with fast-forward that the scene thins out with no step and stops, and that pausing keeps the time left

## 7. Settings

- [ ] 7.1 Build Settings with the other-audio mode, Sound setup, Credits, Show test panel and About with the not-a-medical-device line and the Freesound credit line, and verify all five app-settings scenarios on the simulator (The owner chose About for the credit line on 2026-12-03.)

## 8. Integration

- [ ] 8.1 Play each of the ten scenes for 5 minutes on a device with each allowed Purpose and fast-forward on, and verify that no errors are logged, memory stays below 200 MB, and Instruments shows no hitches on a Purpose swipe or a page change
- [ ] 8.2 Use the app every night for a week with the owner, and record any loop seam, crash or wrong fit in backlog.md
