# Design

## Context

This change builds on `add-scene-engine-and-forest`: the conductor and renderer (first in the `TunerrEngine` package, now targets in `Core/`), Scenes as bundled JSON in the prototype format, and the full-screen player with its land panel, Tune and Remix. Apply it after that change is archived. The scene behavior to match is in `prototypes/scenes/*/scene.json` and the review hub pages built from them.

## Goals / Non-Goals

**Goals:**

- One tap from launch to sound for a returning user.
- Every new scene comes from its prototype file with no hand-copying.
- Behavior with other apps' audio and with interruptions that a user can trust at night.

**Non-Goals:**

- A scene editor or user-made scenes.
- Sync between devices. The storage choice must allow it later.
- Music scenes.

## Decisions

### 1. Scene files and the fit table

Bundle a copy of each `prototypes/scenes/<id>/scene.json`. Add four fields to each file: `kind` (`nature`, `urban` or `noise`), `fit` (for each Purpose: `true`, or a reason string when it does not fit), `sharp` on each event Element, and `art` (palette, the three land ridges, the window frame for window scenes, and the details with their shape, layer, place and size, ported from `showcases/compose-scenes/<id>.js`). The engine ignores fields it does not use. The fit values come from the scene-library spec. Cafe's Focus fit stays `false` until the owner confirms by ear that its murmur has no intelligible word. A unit test loads every bundled scene and checks that it decodes, that every source has a credit, and that every Purpose has a fit value.

Alternative: a separate fit table file. Rejected, because a scene and its fit belong together, and one file per scene keeps review simple.

### 2. Storage

Use SwiftData with three models: `SceneState` (the auto-saved changes per scene), `NamedMix` (a name, a scene id and changes) and `PlayRecord` (scene id, Purpose, kind, optional Mix id, start time). Last picks and "played least" come from queries over `PlayRecord`. Changes are stored as a dictionary of control path to value, so a default change in a later app version reaches every value the user did not touch.

Alternative: JSON files in Application Support. Simpler, but SwiftData gives queries and a path to CloudKit sync later.

### 3. Navigation

Home is a `TabView` with Listen and My mixes. Listen is one custom view, not a `NavigationStack`: a vertical pager per Purpose and a horizontal Purpose drag, both driven by springs that a drag can grab and that keep the release speed. The native spike in `prototypes/horizon-swiftui/` shows the approach: one model holds the Purpose offset, the page offset per Purpose and the pull offset, and every frame derives the sky, the sun or moon and the layer offsets from them. The 8 pt direction lock and the release thresholds come from that spike.

The player is an overlay on Home, not a `fullScreenCover`, because the shared transition and the drag-to-close follow the finger. Tune is a sheet with medium and large detents. All scenes and Settings are pushed screens. The places of Surprise me, the last pick and the tabs wait for the owner's bottom layout choice; build them as one view so the choice is a single change.

### 4. Scene art

Draw the Paper glow look in SwiftUI from each scene's `art` settings: the sky gradient and the sun or moon as plain views, the three land layers as shapes. The spike found that soft shadows under the layers caused most dropped frames on a sideways swipe, and the grain cost nothing measurable. So draw each shadowed layer once into an image and move the image, and tile one grain image made at launch.

Details are small shapes in their layer. Event details animate from the conductor's event commands for their Element, so a pop on screen matches a pop in the ear. Steady details use a slow `TimelineView`. When Reduce Motion is on, the timeline stops and event details stay still. For the lock screen, the app renders one frame of the art to an image for `MPNowPlayingInfoCenter`.

Alternative: image files. Rejected: they need licensing and add size.

### 5. Noise synthesis

One `AVAudioSourceNode` per noise color. White noise is uniform random samples. Pink noise uses a fixed bank of first-order filters on white noise. Brown noise integrates white noise with a small leak and a level correction. The render block allocates nothing and takes no locks. This is the one custom render block in the app, and it is small.

Alternative: a long recorded or pre-rendered noise loop. Rejected, because the spec requires no loop point.

### 6. Other-audio modes

- Pause other audio: category `.playback` with no options.
- Play alongside: `.playback` with `.mixWithOthers`.
- Duck under other audio: `.playback` with `.mixWithOthers`. Watch `AVAudioSession.silenceSecondaryAudioHintNotification` and lower the master level by 12 dB on `.begin`. Raise it again on `.end`.

The system may deliver that notification only while the app is in the foreground. Task 1.1 checks this on a device first. If it does not arrive in the background, read `secondaryAudioShouldBeSilencedHint` once per second while playing in the background, and duck on its changes.

Pause other audio is the default. iOS makes an app the Now Playing app, with the lock screen, Control Center and headphone controls, only while its session does not mix with other audio. The owner saw this on a device on 2026-12-02: with `.mixWithOthers` the app registered its commands and set its Now Playing info, and the lock screen showed nothing; with Pause other audio the controls showed. Duck and Play alongside therefore have no lock screen controls, and Settings says so.

### 7. Background playback and remote controls

Add `audio` to `UIBackgroundModes`. Register only the play, pause and toggle commands of `MPRemoteCommandCenter`, and disable skip and seek. Handle `AVAudioSession.interruptionNotification`: pause on `.began`, and on `.ended` fade back in only if the options include `.shouldResume`.

### 8. Crossfade between scenes

Each scene has its own renderer with its own AVAudioEngine, and two engines can play at once. A switch starts the new scene's engine silent and runs its first conductor tick, so its bed loops decode before any ramp. Then the new scene fades in while the old one fades out, both over 4 seconds, and the old scene stops and is released. This replaced the first plan of two scene graphs on one main mixer, because the renderer builds one graph per scene and two engines need no change to it. `PlayerModel.crossfade(to:)` is the call for Home and the Mac menu.

### 9. Sleep timer

The timer runs on the audio clock, so pausing stops it. The app model holds the timer choice and the Sleep default (`SleepTimer`, with the saved Sleep choice in `PlaybackSettings`). The scene player runs the timer on its tick, because the tick already reads the audio clock and drives the conductor. In the last 10 minutes, or over the second half of a timer shorter than 20 minutes, the timer sends the conductor a fade value from 0 to 1 that rises in a straight line. The conductor applies it like the Sleep settle: lower levels (40 dB at the end), fewer events (none at the end) and weaker swells. At 1 the player pauses, and the fade holds until the scene plays again. If the user turns the timer off during the fade, the scene comes back over 5 seconds, as the settle does when Sleep ends.

### 10. Audio assets

Copy `prototypes/scenes/*/assets/*.mp3` into the app bundle unchanged, about 45 MB. Generate `CREDITS` and the Credits page data from every `raw/meta.json`. Do not commit the full-length previews in `raw/*.mp3`.

### 11. Three modules: Core, iOS and macOS

The owner said on 2026-11-30 that a Mac app will follow. So the app code lives in three modules from now on:

- `Core/` is a local Swift package with every part that works on both platforms. Its `Conductor`, `Renderer` and `PlayerLayout` targets are the engine and the player layout from `add-scene-engine-and-forest`. Its `Common` target, the library the apps import, holds loading scenes, the player loop and its model, storage, the settings model, the credits data and the SwiftUI views that both apps show. `swift test` in `Core/` covers its logic without a simulator.
- `iOS/` is the iPhone app target: the app entry, the Info.plist keys, the background audio mode, the launch screen and UIKit-only parts such as the touch watcher.
- `macOS/` is the Mac app target: the app entry and the window. Until the Mac screens are designed, it opens the shared screens in a phone-sized window.
- `Resources/` holds `Audio/` and `Scenes/`. Both apps bundle it as folder references, so the code finds the files in the main bundle on both platforms.

A view goes in Common when both apps show it. Use `#if os(iOS)` in Common only where one SwiftUI call differs and both branches stay short. Anything larger goes into the platform target behind a small protocol or a view parameter.

Alternative: one multiplatform app target with platform folders. Rejected, because a separate Common module makes the boundary visible and lets `swift test` cover the shared logic.

Alternative: keep the engine as its own package, `TunerrEngine/`, next to a `Common/` package. This was the first layout. The owner chose one `Core/` package on 2026-11-30, because the two always ship together under one version and only the target boundaries matter. The conductor stays its own target, so it still cannot import AVFoundation.

Until the Listen tab exists (task 4.1), the app opens on a plain list of the bundled scenes with a Settings button, so the owner can try every scene on a phone. Task 4.1 removes it.

### 12. Versions

The owner said on 2026-11-30 that the iPhone app, the Mac app and the shared core each have their own version. So there are three version numbers, each MAJOR.MINOR.PATCH and each starting at 1.0.0:

- The iPhone app: `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in the `Tunerr` target of `project.yml`.
- The Mac app: the same two settings in the `TunerrMac` target.
- The core: `CoreVersion.current` in the `Common` target of `Core/`. It covers the whole `Core/` package.

An app release changes only that app's version and build. A release that changes `Core/` also changes the core version. About shows the app version, its build and the core version, so a bug report names all three. Tags, when the owner asks for them, are `ios/<version>`, `macos/<version>` and `core/<version>`.

Alternative: one version for everything. Rejected, because the Mac app and the iPhone app ship on their own schedules.

### 13. Purpose in the player

The Purpose shows as a small label above the Scene name, and a tap on it opens the Purpose menu; the bar no longer has a Purpose button (owner request, 2026-12-02).

### 14. The playing scene on Home

After the player closes, the dock shows the scene that the session holds in the last pick's place, with a level icon and a play/pause button; the owner chose this on 2026-12-02. The scene's page shows "Playing" or "Paused" instead of "Tap to play", and a tap on it opens the player again with no restart, as the dock does.

The owner chose an always-open dock on 2026-12-02, because a dock that opened and shrunk with each swipe was confusing.

## Risks / Trade-offs

- [The silence-secondary-audio hint may not reach a background app] → Check it on a device first (task 1.1). Fall back to polling the hint property, as in decision 6.
- [Some prototype clips have known flaws: thunder tails cut early, owl phrases split into pieces, single-clip foghorn and bell sounds] → Ship them as they are. The backlog has an item to re-cut them with better per-source settings.
- [Two scene graphs at once during a crossfade double the memory for a few seconds] → Decode only the variants that play first, as the first change's design does.
- [Until the owner confirms Cafe's murmur by ear, Cafe fits no Purpose and shows only in All scenes] → It is one field. Ask the owner to listen before release.
- [Paper-cut shadows can drop frames on a swipe] → Draw each shadowed layer once as an image, as the spike did, and measure on a device in task 8.1.
- [Event details depend on conductor events reaching the main actor in time] → Send them with the existing 10 Hz state snapshot plus a small event list, and animate from the event time, not the arrival time.

## Migration Plan

None. Version 1 is not released yet, and there is no stored data to migrate.

## Open Questions

- The final detail layout for each scene, from the owner's answers in the layout tool.
- Whether ducking by 12 dB is the right amount. Decide by ear with a podcast.
