# Proposal

## Why

The app saves each Scene's tuning and brings it back, and Remix's Undo only goes one step back. So once a listener changes a Scene, nothing brings back its default levels. The owner asked for a way back on 2026-12-11 and picked the place of the button from a mock-up.

## What Changes

- Tune gets a Reset button. On the iPhone it sits beside Done. On the Mac it sits beside the Elements heading.
- Reset brings back the default value of each Control, recording toggle and user Dial of the open Scene. It keeps the Purpose, the overall volume and the Section.
- After a Reset the player offers Undo for 5 s, as after Remix, with the message "Back to defaults". On the Mac, Command-Z also undoes.
- Reset is disabled while every value is at its default.
- Remix and Reset share one Undo offer. A Reset during Remix's offer replaces it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `scene-player`: a new requirement for Reset in Tune.
- `mac-menu`: a new requirement for Reset in the menu's Tune.

## Impact

- `Core/Sources/Common/Player/`: `PlayerModel` gets `resetToDefaults()`, `atDefaults` and one `UndoOffer` for Remix and Reset. `TuneView` and `TuneSection` get the button. The toast shows the offer's message.
- `Core/Sources/Common/ScenePlayback.swift`: `canUndoRemix` and `undoRemix()` become `undoMessage`, `undoLabel` and `undo()`.
- `macOS/TunerrMenu.swift`: the Undo offer shows the offer's message.
- No change to the scene files or the saved data. A Reset saves an empty set of changes for the Scene.
