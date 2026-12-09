# Tasks

## 1. Align the earlier changes

- [x] 1.1 Add to `openspec/config.yaml`: profile answers stay on the device in every version and never sync, send or go into iCloud backup; no text claims to diagnose, treat or relieve a condition; code, comments and docs are named after sound behavior and answers, not conditions. Verify with `openspec validate --strict` on every change
- [x] 1.2 In the scene-finder spec, add the setup sheet before the first scene start of each Purpose, make hidden scenes leave the Home stream, Surprise me and the last pick, and add Steady first ordering; verify with `openspec validate add-scene-finder-and-library --strict`
- [x] 1.3 In the app-settings spec, add Sound setup to the Settings screen and the "not a medical device" line to About; verify with `openspec validate add-scene-finder-and-library --strict`
- [x] 1.4 In the sleep-timer spec, add the 60-minute start with Longer Sleep timer and the timer start with Baby room; verify with `openspec validate add-scene-finder-and-library --strict`

## 2. Scene marks

- [ ] 2.1 Add `steady` to every `prototypes/scenes/<id>/scene.json` (the `sharp` marks come from `add-scene-finder-and-library` task 2.1), confirm both marks against the owner's answers to the listening round `prototypes/assessment/rounds/2026-11-29-tuning.json`, and verify that `engine/tools/build.py` still builds every page and `smoke.py` reports no errors
- [ ] 2.2 Decode `steady` and `sharp` in the engine, and verify with a unit test that every bundled scene has both marks

## 3. Profile model

- [ ] 3.1 Add the answer store as a separate local SwiftData configuration with no CloudKit, in a file excluded from backup, and verify with a unit test that the file has `isExcludedFromBackup` set
- [ ] 3.2 Write the function from answers and hand overrides to switch states, and verify with unit tests for every row of the questions requirement, for follow-up removal, and for a hand override that survives a later answer
- [ ] 3.3 Add the profile layer in the engine with the order of precedence, and verify with unit tests that Softer sound limits Dial targets to 25%, that sharp Elements do not play, and that a user change in Tune wins

## 4. Sheet and recap

- [ ] 4.1 Build the setup sheet with its rows, follow-ups, Skip, Done and the storage line, and verify the first Sleep pick, shared question, skipped question and second Sleep pick scenarios in UI tests
- [ ] 4.2 Build the recap card with Undo per line, and verify the undo scenario in a UI test
- [ ] 4.3 Build the offer cards, and verify that each offer shows once and that no offer changes sound before the user accepts

## 5. Settings, cautions and re-checks

- [ ] 5.1 Build the Sound setup page with answers, switches and Clear my answers with confirmation, and verify the answer-later and clear scenarios in UI tests
- [ ] 5.2 Add the three cautions and the About line, and verify that each caution shows once
- [ ] 5.3 Add the re-check cards with their intervals, and verify with an injected clock that each card shows once at the right time

## 6. Checks

- [ ] 6.1 Search every string catalog, the store text, code identifiers and docs for condition names, "mask" and "tinnitus", and verify that none appear outside `research/`
- [ ] 6.2 Run the app with networking blocked, answer every sheet, and verify that every switch applies and no request is made
- [ ] 6.3 Give the TestFlight build to at least three testers, ask each to describe what the sheet changed and whether any question felt intrusive, and record the answers in backlog.md
