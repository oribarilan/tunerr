# Proposal

## Why

The Mac app shares the iPhone code, but today it only shows the iPhone player in a phone-sized window. The owner said on 2026-11-30 that people on a Mac only pick a scene and at most tune the mix. They do not open a large window or watch the art to relax. So the Mac app lives in the menu bar and has no main window. The owner said on 2026-11-30 that the Mac app ships with version 1.

The owner chose the menu on 2026-11-30, as design D in `showcases/tunerr-mac.html`. It starts from a native-looking menu, with one change: it folds. When nothing plays, it opens on the scene list. When a scene plays, it shows only that scene's horizon and a row of controls, and Tune and the list open in place. The list rows use a plain SF Symbol, grouped by kind.

## What Changes

- Turn the Mac app into a menu bar app with no Dock icon and no main window. The menu bar icon shows whether a scene plays and how much timer time is left.
- Add the Tunerr menu: a small window under the icon that looks like a menu. It holds the playing scene's horizon card with play on its crest, the Purpose on the card, a volume slider under the card, one row of controls (Remix, Sleep timer, Tune, Scenes), and two sections that open in place, one at a time: Scenes and Tune.
- Open the menu on the Scenes section when nothing plays, and fold the section away once the user picks a scene.
- Open a standard menu with Settings…, About Tunerr and Quit Tunerr on a right click on the menu bar icon.
- Group the scene list by kind (Nature, Urban, Noise), with an SF Symbol per scene from a new `symbol` field in each scene file.
- Reuse the iPhone behavior for Purpose fit, Remix with Undo, the sleep timer, the Tune rows, the crossfade between scenes and automatic saving per scene.
- Add Mac system behavior: Now Playing and the play/pause key, pause when the Mac sleeps or the headphones go away, and Open at login.
- Add a standard Settings window with General, Credits and About.
- Add keyboard control while the menu is open.
- Add a research item: scroll over the horizon to change the scene (up and down) and the Purpose (sideways), as on the iPhone. Prove it with a proof of concept before it becomes a requirement.

Out of scope for this change:

- Scrolling over the horizon as a shipped feature. This change only researches it (tasks section 7).
- A main window, a full-screen or desktop picture mode, widgets and Shortcuts actions.
- Named Mixes, the Save button, My mixes, History and Surprise me on the Mac.
- The setup sheet and Sound setup from `add-sound-profile` on the Mac. The Mac uses the scene defaults.
- The test panel on the Mac.
- Pause other audio on the Mac. macOS gives apps no shared audio session to pause other apps' audio. The Mac offers Duck under other audio and Play alongside.
- A global keyboard shortcut. The play/pause key already works through Now Playing.
- iCloud sync between the Mac and the iPhone.

## Capabilities

### New Capabilities

- `mac-menu`: the menu bar icon, the Tunerr menu and its horizon card, control row, Scenes and Tune sections, the folding rules, the scene list, keyboard control and accessibility.
- `mac-system`: Now Playing and the play/pause key, other apps' audio, Mac sleep, output device changes, Open at login, the Settings window, Quit and saving on the Mac.

### Modified Capabilities

None. The capabilities of the earlier changes are not archived yet. This change refers to them where the Mac reuses their behavior.

## Impact

- The `macOS/` target gets an `NSStatusItem` with a menu panel and a right-click menu, the menu views, the menu bar icon, the Settings window and the Mac system hooks. Its phone-sized window goes away.
- The `PlayerLayout` target of `Core/` gets the menu's folding rules as plain Swift with unit tests.
- The `Common` target gets a `symbol` field on scenes and small changes so that the Mac can reuse the scene art, the Tune rows, Credits and About.
- `Resources/Scenes/*.json` gets one `symbol` field per scene.
- `project.yml` sets `LSUIElement` for the Mac target.
- Depends on `add-scene-engine-and-forest` and `add-scene-finder-and-library`. Apply it after both are archived.
