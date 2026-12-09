# Proposal

## Why

The owner heard all 15 prototype scenes and approved them. Version 1 now holds the nine recorded scenes and Noise, so the app needs a way to find a scene quickly, keep what the user tuned, and play through the night. The first change (`add-scene-engine-and-forest`) builds the engine and the player with one scene. This change turns that into the version 1 app. Apply it after the first change is archived.

## What Changes

- Add the Horizon Home, which the owner chose on 2026-11-29: one full-screen page per scene in a vertical stream, a sideways swipe anywhere to change the Purpose, a sky that shows the Purpose, Surprise me as soon as a Purpose shows, the last pick below it, and Listen and My mixes tabs. The kind is a label on each page and a filter in All scenes; there is no kind step.
- Hide every scene that does not fit a Purpose, from a fit table per scene and Purpose taken from `research/reports/Listening targets and tuning defaults.md`. The player shows an unfit Purpose as disabled, with a short reason.
- Mark the sharp Elements of each scene, so Sleep and the profile can act on them. The list is provisional until the owner's listening answers.
- Add eight recorded scenes from the prototypes (Rain storm, Rain on a tent, Night meadow, Campfire, Ocean beach, Cafe, Library, Train ride) and the Noise scene (white, pink and brown noise, synthesized on the device).
- Add the Paper glow art for every scene page and the player: a Purpose sky with a glowing sun or moon, three paper-cut land layers with depth, and one or two scene details that move with the real sound events. Cafe and Library are seen through a window; Train ride shows the train from outside.
- Save the user's settings automatically per scene, add named Mixes, and add the My mixes tab with Saved and History.
- Add the sleep timer with presets and a smooth 10-minute fade at the end. Sleep starts with a 45-minute timer.
- Play in the background, with play and pause on the lock screen and on headphones.
- Add the other-audio setting: duck under other audio (default), pause other audio, or play alongside.
- Crossfade when the user switches scenes while one plays.
- Add a Settings screen with the other-audio setting, Sound setup, the Credits page, the test panel switch and About.

Out of scope for this change:

- Music scenes, the Clock and the grid Timing mode.
- A skip control on the lock screen or headphones. Only play and pause.
- An intro or onboarding screens. The per-Purpose setup sheet belongs to `add-sound-profile`.
- Final detail layouts for most scenes. They stay provisional until the owner finishes them in the layout tool.
- The Mac app's own screens. This change splits the code into Common, iOS and macOS so that the Mac app can share it, and a Mac target that builds and plays a scene. The Mac screens come in a later change.
- An iPad layout and iCloud sync.

## Capabilities

### New Capabilities

- `scene-library`: the version 1 scenes, their kinds, their Paper glow art and details, their fit per Purpose, their sharp Elements and their credits.
- `noise-scene`: the content and behavior of the synthesized Noise scene.
- `scene-finder`: the Horizon Home: the scene stream, the Purpose swipe, Surprise me, the last pick, the tabs, the player transition and the All scenes grid.
- `mixes`: automatic saving per scene, named Mixes and the My mixes tab with Saved and History.
- `sleep-timer`: the timer button, its presets, the Sleep default and the fade at the end.
- `playback-session`: background playback, lock screen and headphone controls, the other-audio modes, interruptions and the crossfade between scenes.
- `app-settings`: the Settings screen, the Credits page, the test panel switch and About.

### Modified Capabilities

None. The capabilities of the first change are not archived yet, so this change only adds to them through its own capabilities.

## Impact

- The app code moves into three modules: the local package `Core/` for the code both platforms use, the iPhone app target in `iOS/` and the Mac app target in `macOS/`. The bundled audio and scene files move to `Resources/`, which both apps bundle.
- New Swift code in `Core/` (the `Common` target, and the `Conductor` and `Renderer` targets for the Noise generator and the scene crossfade) and in the iOS target.
- About 45 MB of audio assets, copied from `prototypes/scenes/*/assets/`.
- Local storage for the auto-saved settings, the named Mixes, the play history and the last picks.
- Scene art and detail definitions ported from `showcases/compose-scenes/*.js` into the bundled scene files.
- The background audio mode in the app's Info.plist.
- CREDITS gets an entry for every new audio file.
