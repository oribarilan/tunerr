# Design

## Context

The code is already in three modules (decision 11 of `add-scene-finder-and-library`): `Core/` for shared code, `iOS/` and `macOS/`. The Mac target builds and plays a scene, but it shows the iPhone player in a phone-sized window. The owner's usage model for the Mac is pick a scene, maybe tune it, and go back to work. The owner chose design D in `showcases/tunerr-mac.html` on 2026-11-30 and asked to keep scrolling over the horizon as a research item.

## Goals / Non-Goals

**Goals:**

- One click from the menu bar to sound when nothing plays.
- A small menu while a scene plays: the horizon and one row of controls.
- The same behavior as the iPhone for Purpose fit, Remix, the timer, Tune and saving, from the same code.

**Non-Goals:**

- A main window or any view meant to be watched.
- Feature parity with the iPhone app (Mixes, Surprise me, the sound profile).
- Sync with the iPhone.

## Decisions

### 1. An NSStatusItem with an NSPanel

Set `LSUIElement` in the Mac target's Info.plist through `project.yml`, so there is no Dock icon. The menu bar icon is an `NSStatusItem`. A click on it opens the Tunerr menu: a borderless `NSPanel` under the icon that hosts the SwiftUI menu views on the menu material. Draw the content to look like a menu: menu row height, menu fonts, a check mark column and the selection colour on hover. A right click or a Control-click on the icon opens a standard `NSMenu` with Settings… (⌘,), About Tunerr and Quit Tunerr (⌘Q).

A real menu (`NSMenu`, or `MenuBarExtra` in menu style) cannot hold sliders or sections that open and close, so it does not fit as the Tunerr menu. `NSStatusItem` with an `NSPopover` draws an arrow and looks like a popover, not a menu.

The first build used SwiftUI's `MenuBarExtra` in window style. The owner's first check (2026-12-03) asked for Settings and Quit on a right click on the icon. `MenuBarExtra` has no right click, so the menu moved to this decision's fallback, the `NSStatusItem` and `NSPanel`. The panel keeps every check of task 1.1:

- Height: the SwiftUI content reports its height, and the panel animates its frame to that height over the same 0.25 s as the section, with its top edge fixed under the menu bar. With Reduce Motion it changes at once.
- Close: a click in another app (a global mouse monitor), a click in one of Tunerr's own windows (the panel resigns key), Esc (the menu's key handler, and `cancelOperation` as a fallback) and a second click on the icon close it.
- Focus: the panel is a non-activating panel that can become key, so it takes the keyboard when it opens without making Tunerr the active app. The menu keys of task 6.1 act through the SwiftUI key handler, as before.
- The menu's open section lives in a `MenuModel` that the panel owns, so the panel sets the rule for a new open and measures the menu before it shows. `ScenePlayback` stays outside every view.
- With Sleep the panel takes the dark appearance.

A SwiftUI `Settings` scene opens only from a SwiftUI view (`SettingsLink` or the `openSettings` action), and the icon's menu is AppKit. So the Settings window is an AppKit window with an `NSTabViewController` in toolbar style, and the app starts from an `NSApplicationDelegate` instead of a SwiftUI `App`. The panes stay SwiftUI views. A main menu that the menu bar does not show keeps ⌘, ⌘Q and ⌘W working while Tunerr is active.

Task 1.1 result (2026-11-30, `MenuBarExtra`): the app built and launched with `LSUIElement`, showed one menu bar item and no window, and the item exposed its accessibility label. The three-height check did not run, because the Mac screen was locked. After the switch (2026-12-03) the panel is built and rendered off screen only; the owner checks the height animation, focus on open, Esc and click outside by hand.

### 2. The folding rules as plain Swift

Put the menu's state in the `PlayerLayout` target of `Core/`, which already holds the iPhone player's logic without UI. A `MenuState` holds the open section (`none`, `scenes` or `tune`) and changes only through named events: menu opened (with whether a scene plays), scene picked, Tune clicked, Scenes clicked. Unit tests cover every rule of the One section at a time, Open on the list when nothing plays and Pick a scene requirements. The views in `macOS/` only read the state and send the events.

The scene list's collapsed groups follow the same pattern (owner's request, 2026-12-03): `SceneGroupFolds` in Common keeps a set of collapsed kinds for each Purpose, stored in the user defaults as each Purpose's stored name with its kinds' names, and `SceneCatalog.rows(fitting:collapsed:)` gives the rows the arrow keys move through, headers included. Both are plain Swift with unit tests. A stored kind or Purpose that the app no longer knows is ignored.

### 3. What the Mac reuses and what it adds

Reuse from the `Common` target: the scene catalog and fit values, `ScenePlayer` and the player model, the scene art, the Tune rows, Remix, the sleep timer, `CreditsView`, `AboutView` and the storage for automatic saving. The iPhone `SettingsView` has iOS-only rows (test panel, Sound setup), and its other-audio mode offers Pause other audio, which the Mac cannot do. So the Mac gets its own small Settings window in `macOS/` (decision 1) that puts `CreditsView` and `AboutView` next to a General pane. The General pane shows the other-audio mode with the Mac's two choices from `PlaybackSettings`.

Add in `macOS/`: the app entry, the status item with its right-click menu, the menu panel, the Settings window, the menu views, the key handling and the system hooks of decision 6.

Where a Common view needs a smaller size on the Mac (the Tune rows, the art), pass the size as a parameter. Do not branch on the platform inside the view.

### 4. The horizon card

Use the Common scene art at 300 × 150 pt (option B below) with the near crest under the play button, the same rule as the iPhone player (the art adapts to the controls). The menu opens often, so the card must be ready in its first frame: keep the drawn layers of the current scene and Purpose cached while the app runs, and rebuild them only when the scene or Purpose changes. Task 4.1 measures the time from the click to the first full frame.

The card's top-left label is the Purpose menu, in small capitals over the Scene name, as the iPhone's Purpose label (owner's first check, 2026-12-03: the Purpose was hard to find in the Scenes section). It replaced the kind, which the Scenes list still shows as its group headings. A click opens Relax, Focus and Sleep; a Purpose that the open Scene does not fit is disabled with its reason as help. While no Scene is open there is no card, so the control row shows the same Purpose menu.

Under the card a full-width volume slider sets the open Scene's overall volume, as the Sound slider in Control Center (owner's request, 2026-12-03). Tune no longer has its own overall volume row: the slider stays visible right above Tune, and two controls for one value next to each other would only compete.

The art's quality (owner's first check, 2026-12-03: "very bad quality"). Off-screen renders at 2x show the cause: the card draws the phone's whole land box (382 pt) in the lower half of the card, so everything shrinks to 0.147 of its phone size. The details are about 9 pt tall (Forest's pines) or 3 pt (the birds), the ridges' 1.2 pt light edge becomes 0.18 pt and disappears, the paper shadows become half a point, and the ridges are stretched 5.3 times across. The land band from the far ridge to the near crest is only about 22 pt of the 112 pt card. The play button at the right also covers the details that stand near x 0.85, such as Forest's pines and Cafe's espresso machine. A render straight at the card's pixel size gives the same image, so the still image has no raster made before the scale-down. The moving art probably adds aliasing on screen, because its flattened layers (`drawingGroup`) are rasterized at the phone-size layout (about 2087 pt wide) and then scaled down about seven times; this is inferred and cannot be checked off screen. Each option below removes most of that scale-down. The owner picked option B on 2026-12-03:

- A, a taller card: 168 pt instead of 112 pt, with the same rule. Everything is 1.5 times larger and the land band is about 33 pt.
- B, a taller card with larger details: 150 pt, with the details 1.8 times larger than the rule gives.
- C, larger details only: the 112 pt card, with the details 2.5 times larger. The land and the ridges stay as now.

Option B as built: `MenuLayout.cardHeight` is 150 pt and the near crest 125 pt from the top, so the land box fills the lower 75 pt and the art shrinks to 0.196 of its phone size. The play button keeps its centre 7 pt above the crest. `MenuLayout.cardDetailScale` (1.8) makes the card's details larger about their anchors; the iPhone player and Home keep their sizes, because only the card's copy of the art changes. The card also turns off the flattening of each land layer and detail (`drawingGroup`, through the `artFlattens` environment value) and composites them as groups instead (`compositingGroup`), so their shadows still fall from the whole shape. A `drawingGroup` draws into an image of the view's own size, which in the card is the phone-size layout, and the image then shrinks about five times on screen; a compositing group is drawn in screen space. Off screen the two give the same pixels (every channel within 1 of 255 for Forest, Ocean beach and Cafe in every Purpose and look), so the look did not change. That the moving art is now as sharp as the still image on screen follows from how the two modifiers draw; it cannot be seen off screen, so the owner checks it.

### 5. Scene symbols

Add a `symbol` field to each `Resources/Scenes/<id>.json`, next to `kind` and `fit`. The names below exist on macOS 27; this was checked with `NSImage(systemSymbolName:)` on 2026-11-30.

| Scene | Symbol |
| --- | --- |
| Forest | `tree` |
| Rain storm | `cloud.bolt.rain` |
| Rain on a tent | `tent` |
| Night meadow | `moon.stars` |
| Campfire | `flame` |
| Ocean beach | `water.waves` |
| Cafe | `cup.and.saucer` |
| Library | `books.vertical` |
| Train ride | `train.side.front.car` |
| Noise | `waveform` |

A unit test in `Core/` checks that every scene has a symbol and, on macOS, that the system knows the name.

### 6. Audio and system behavior on the Mac

- `AVAudioSession` does not exist on macOS, so there is no shared session, no ducking hint and no interruption. Common's session code stays behind `#if os(iOS)`. Tunerr cannot pause other apps' audio on the Mac, so the Mac offers two other-audio modes: Duck under other audio (the default, chosen by the owner) and Play alongside.
- Ducking on the Mac: while a scene plays, the renderer reads Core Audio's process list (`kAudioHardwarePropertyProcessObjectList`) once per second and checks `kAudioProcessPropertyIsRunningOutput` of each process other than Tunerr's own pid. A change goes into the same `.otherAudioHint(silenceSecondary:)` path as the iPhone's session hint, so the duck is the same 12 dB over 1 second. The watch stops when the scene pauses or stops, and a scene that starts reads the list at once. Checked on 2026-12-02 in the sandboxed app: the list and the property read with no errors, and an `afplay` process showed while it played and went away after. Core Audio's property listeners are not used: a listener on the process list fires when a process comes or goes, but a listener on `kAudioProcessPropertyIsRunningOutput` never fired when a process that stayed open started or stopped its output. Any process that keeps its output running while silent makes the scene duck, for example the iOS Simulator (its MediaRemoteUI process kept output running the whole time), and a player can keep its output running for 1 to 2 seconds after it stops.
- Now Playing uses `MPNowPlayingInfoCenter` and `MPRemoteCommandCenter`, as on the iPhone. On macOS the app must also set `playbackState` on the info center; task 1.2 confirms this with the play/pause key. The MediaPlayer header in the macOS 27 SDK settles the first half: `playbackState` "must be set every time the app begins or halts playback, otherwise remote control functionality may not work as expected". Common's `NowPlaying` already sets it on each play and pause and on release. The key check with Control Center is still open (2026-11-30, screen locked).
- Sleep: observe `NSWorkspace.willSleepNotification` and pause. Do not resume on wake.
- Output device: on `AVAudioEngineConfigurationChange`, check whether the device that was in use still exists. If it is gone, pause. If it still exists, the user picked another output, so restart the engine and continue.
- Open at login: `SMAppService.mainApp`, registered only when the user turns the switch on.

### 7. Keyboard

Handle keys with SwiftUI key handlers on the menu content, so they act only while the menu window is key. Do not add a global hot key. Plain keys (Space, 1, 2, 3, T, L, R) are safe, because the menu has no text field.

### 8. Research: scroll over the horizon

The owner wants to try scrolling over the horizon card, with the same directions as the iPhone Home: up and down changes the scene in the current list order, and sideways changes the Purpose. It is a research item, not a requirement, until a proof of concept shows that it works.

The proof of concept uses an `NSEvent` local monitor for `.scrollWheel` events over the card. The events give the gesture phase and the momentum phase, and `hasPreciseScrollingDeltas` tells a trackpad from a wheel mouse. It tests these rules:

- One step per gesture. Momentum after the fingers lift does not add steps, and a wheel mouse needs a short quiet time between steps.
- The card slides at once and the neighbour scene peeks in, but the sound changes only when the scroll settles (start with 0.5 s).
- A direction lock: a gesture that starts up or down ignores sideways movement (start with the iPhone's 8 pt).
- The first and last scene bounce instead of wrapping.

It passes when, with a trackpad, a Magic Mouse and a wheel mouse, 50 deliberate gestures each give no skipped scene and no unwanted Purpose change, and the owner likes how it feels. The results go into this section. If the owner accepts it, a requirement with the measured numbers goes into the mac-menu spec before this change is archived. If not, the menu ships without it.

## Risks / Trade-offs

- [The `NSPanel` may resize roughly or behave unlike a menu] → The owner checks the four behaviours of decision 1 by hand (task 1.1).
- [Switching scenes while one plays takes two clicks] → Accepted by the owner's choice; the scroll research may remove it.
- [Cafe fits no Purpose until the owner confirms its murmur by ear, and the menu has no All scenes, so the Mac cannot play Cafe] → It is one fit value. The owner's listening check decides it, as on the iPhone.
- [Disabling an unfit Purpose stops the user from browsing that Purpose's list while such a scene plays] → It only affects Cafe, Library under Sleep and Train ride under Relax. Revisit if the owner finds it annoying.
- [The card's art costs time on every open] → Cache the drawn layers (decision 4) and measure in task 4.1.

## Migration Plan

The phone-sized window in `macOS/TunerrApp.swift` goes away. There is no stored Mac data to migrate.

## Open Questions

- The result of the scroll research (decision 8).
- Whether the menu bar should show the timer in whole minutes (this spec) or minutes and seconds (the mockup). Minutes change less often in the corner of the screen.
