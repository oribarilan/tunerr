# Tasks

## 1. Reset

- [x] 1.1 Write the spec deltas. Verify with `openspec validate add-tune-reset --strict`.
- [x] 1.2 Add `resetToDefaults()`, `atDefaults` and the shared `UndoOffer` to `PlayerModel`, and the Undo API to `ScenePlayback`. Verify with `ScenePlaybackTests`: a Reset brings back the defaults and keeps the Purpose, Undo brings back the changes, and a Reset at the defaults offers no Undo.
- [x] 1.3 Add the Reset button to `TuneView` and `TuneSection`, and show the offer's message in both toasts. Verify with `PlayerUITests.testResetBringsBackTheDefaultsWithUndo` on the iPhone 18 Pro simulator and with builds of `TunerrMac` and `TunerrMacAppStore`.
- [ ] 1.4 Check Reset, its toast and Command-Z in the Mac menu by hand. (Waiting on the owner.)
