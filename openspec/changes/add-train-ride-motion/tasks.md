# Tasks

Each task names how to verify it. Run the Core tests with `swift test --skip tenMinutes` in `Core/` unless the task says otherwise. Build both apps with the commands in `AGENTS.md`.

## 1. Specs

- [x] 1.1 Write the proposal, design and the scene-art spec delta. Verify with `openspec validate add-train-ride-motion --strict`.

## 2. Core: scroll and dip

- [x] 2.1 Decode the art's optional `scroll` array, the detail motion `scroll` with its `speed`, and the event `dip` (design decisions 1 and 5). Verify with unit tests in `SceneArtSettingsTests`: the Train ride decodes ridge speeds [2, 9, 24], the poles decode motion `scroll` with speed 70, the train decodes event `dip` and no motion, and a Scene with no `scroll` decodes none.
- [x] 2.2 Add the scroll factor of design decision 4 as a pure function and its easing toward a target with a 12 s time constant, with an offset that integrates the factor over time. Verify with unit tests: Cruising at user Speed 0.6 gives 1; At a station gives 0; Slowing gives 0.2 / 0.55; user Speed 0 and 1 give 0.4 and 1.4 times the section term; no section gives 1; the eased factor moves toward a new target and reaches it within 1% after 60 s; the offset after a change of target is continuous.
- [x] 2.3 Add the scroll offset of a ridge and of a detail for a frame (design decisions 2 and 3), taken modulo the period, and draw each scrolling layer and detail as enough copies to cover the frame. Verify with unit tests: on the iPhone a ridge at 24 pt/s has moved 24 pt after 1 s; on a frame twice as wide it has moved 48 pt; a detail at 70 pt/s with detail scale 1.8 has moved 126 pt; the offset stays inside one period after 10,000 s; with `moving` false every offset is 0.
- [x] 2.4 Add the `dip` event and remove the `run` motion (design decision 5). Verify with unit tests in `DetailAnimationTests`: the train's horizontal offset is 0 at every time; a dip peaks at 0.6 pt halfway through and has no rotation; with Sleep's reach it peaks at 0.3 pt; a Cafe jolt gives the same pose as before this change.

## 3. Train ride art

- [x] 3.1 Change `train.json` (design decisions 1, 3 and 5): add `scroll` [2, 9, 24] to the art, give the poles motion `scroll` and speed 70, remove the train's `run`, set its event to `dip`, and blend the last 16 pt of each ridge into its start with a cubic Hermite curve. Verify with a unit test that each scrolling ridge's first and last points have the same height (within 0.01 pt) and slopes within 0.05 of each other, and with a check of the art on the iPhone simulator.

## 4. Speed input and views

- [x] 4.1 Give the art views one narrow input for the playing section's speed and the Speed dial (design decision 4), from the player on the iPhone and from `ScenePlayback` on the Mac. Show the scroll on the iPhone player and on the Mac menu card; Home and the other still views draw the land at rest, at offset 0 (design decision 7). Verify with unit tests on the input (section change and dial change reach it) and by running both apps: on the iPhone simulator and in the Mac menu, the land moves while the Train ride plays and stops with Reduce Motion on.

## 5. Checks

- [x] 5.1 Run the full lint, the Core tests, both app builds, the iPhone UI tests and the Mac tests. Verify each passes, apart from the known flakes in `backlog.md`, which pass when run alone.
- [x] 5.2 Install the build on the iPhone and the Mac for the owner's check (design.md, "Owner check").
