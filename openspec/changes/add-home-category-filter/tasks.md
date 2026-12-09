# Tasks

Each task names how to verify it. Run the Core tests with `swift test --skip tenMinutes` in `Core/` unless the task says otherwise. Build the iPhone app and run the UI tests on the iPhone 18 Pro simulator with the commands in `AGENTS.md`.

## 1. Specs

- [x] 1.1 Write the scene-finder spec delta and record the decisions in design.md. Verify with `openspec validate add-home-category-filter --strict`.

## 2. Core: stream filter and kind memory

- [x] 2.1 Add `kinds(for:in:)`, `scenes(for:kind:in:)`, `shownKind(_:for:in:)` and `page(of:in:)` to `ListenStream`, as design.md decision 1 says. Verify with unit tests in `ListenStreamTests`:
  - The kinds of each Purpose come from the bundled Scenes, in `SceneKind.allCases` order.
  - A catalog with no Urban Scene that fits Sleep gives no Urban kind for Sleep.
  - A filtered stream has only its kind, in the order of the full stream.
  - A nil kind gives the full stream.
  - A saved kind with no Scene gives nil.
  - `page(of:in:)` gives the index of the Scene, or 0.
- [x] 2.2 Add `HomeKinds` in `Core/Sources/Common/Home/` with the keys and rules of design.md decision 3. In a debug build, make `-emptyStore` remove the three keys. Verify with unit tests on their own `UserDefaults` suite:
  - Every Purpose reads All on first use.
  - A kind set for Focus reads back from a new `HomeKinds`.
  - A kind set for Focus does not change Relax or Sleep.
  - All removes the key.
  - An unknown stored value reads as All.
- [x] 2.3 Add `HomeKinds.announcement(kind:count:scene:)` with the text of design.md decision 7. Verify with unit tests for "Music, 5 scenes. Jam.", "All, 13 scenes. Forest." and "Noise, 1 scene. Noise."
- [x] 2.4 Add a seeded unit test to `SurpriseTests`. Verify that `PlayHistory.surprise(from:)` on the Music stream of Relax picks only Music Scenes, and that it prefers the Scenes with the fewest plays.

## 3. Core: layout and motion

- [x] 3.1 Add the row constants of design.md decision 4 to `ListenLayout`. Add `kindRowOpacity(swipe:entering:)`, and make `captionOpacity` use it. Verify with unit tests that the row and the current caption have the same opacity from swipe 0 to 1 in steps of 0.1. Test with and without Reduce Motion.
- [x] 3.2 Add `ListenLayout.sunCentre(onArc:kindRowY:)`. Give `ListenSky` and `PaperSky` an optional highest point for the middle of the sun. Pass no highest point from the player and the lock screen. Verify with unit tests on screens of 390 × 844 (inset 47), 393 × 852 (inset 59), 402 × 874 (inset 62) and 440 × 956 (inset 62):
  - At the rest angle of each Purpose, the middle of the sun is 63 pt or more below the middle of the row.
  - At each 0.05 step of each swipe, the same is true.
  - The Relax and Sleep suns keep their rest places.
  - The Focus sun stays in the middle of the screen width.
- [x] 3.3 Add `ListenMotion.place(page:)`. Add a flag that is true while a drag has an axis lock. Verify with unit tests:
  - `place(page:)` sets the page with no frames.
  - `place(page:)` clamps the page to the page count.
  - The flag is true after the drag moves 8 pt, and false after the drag ends.

## 4. iPhone: the kind row

- [x] 4.1 Add `iOS/Home/KindRow.swift` with the words, the lit pill, the hit areas and the identifiers of design.md decision 5. Add the VoiceOver labels, hints and container label of decision 7. Put the row in `ListenView` above the Purpose words in z-order, and give it `kindRowOpacity`. Verify:
  - A UI test shows that Relax has the words of `ListenStream.kinds(for: .relax, in:)` in order, and that `kind.all` is selected.
  - The same UI test shows that each word is 44 pt or more in width and in height.
  - The Mac app builds.
- [x] 4.2 Add the kind change of design.md decision 6: save the kind, count the pages again, place the page, fade, and post the announcement. Ignore a tap while a drag has an axis lock, while the swipe is not at rest, or while Surprise me runs. Verify with UI tests for these scenarios: Music in Relax, Back to All, Other Purpose unchanged, Scene stays and Scene leaves. Get the expected streams from `ListenStream.scenes(for:kind:in:)`.
- [x] 4.3 Create `HomeKinds` in `HomeView`. At launch, give each Purpose its shown kind. Verify with UI tests for these scenarios: Two Purposes, two kinds, Kept after a relaunch and First launch. In Kept after a relaunch, do not use `-emptyStore` for the second launch.
- [x] 4.4 Give the filtered stream to Surprise me. Keep the last pick on the full stream. Verify with UI tests for the scenarios Surprise inside the kind and Last pick outside the filter. Then run `SurpriseUITests`.
- [x] 4.5 Add a UI test for the scenario Swipe that starts on the row. Verify that a slow drag to the left from `kind.music` shows Focus, and that a swipe back shows Relax with `kind.all` selected. Then run `PurposeSwipeUITests`.
- [x] 4.6 Move the swipe hint above the Purpose words. Move the pull indicator down. Use the constants of design.md decision 4. Verify that `HomeUITests` and the pull test in `SurpriseUITests` pass.
- [x] 4.7 Add a UI test that launches with `-reduceMotion YES` and taps Music in Relax. Verify that the Music stream shows, and that the frame of the first caption does not move between two reads 0.1 s apart. Then run `ReduceMotionUITests`.

## 5. Screenshots

- [x] 5.1 Add `testHomeKindRow` to `ScreenshotUITests` with these states:
  - First launch on Relax, with the hint.
  - Focus at rest, and Sleep at rest.
  - Relax with Music lit.
  - A drag held halfway from Relax to Focus.

  Take the screenshots in light mode and in dark mode with `SCREENSHOT_SUFFIX`. Use the iPhone 18 Pro and the narrowest iPhone simulator in `xcrun simctl list devicetypes`. Verify in each screenshot:
  - No text crosses the sun disc or its bright glow.
  - The hint does not touch the top buttons.
  - The row text is easy to read.

## 6. Final verification

- [x] 6.1 Run the format command and the lint command of `AGENTS.md`. Verify that the lint shows no findings and that each Swift file has 700 lines or less.
- [x] 6.2 Run the full `swift test` in `Core/`, both app builds and all UI tests. Verify that all pass.
- [x] 6.3 Update the "Category navigation on Home" item in `backlog.md`. Write that the owner chose A2 on 2026-12-03 and that this change holds the work. Verify with `openspec validate add-home-category-filter --strict`.

## 7. Owner check

- [x] 7.1 Owner check on the iPhone, in light mode and in dark mode (the owner, 2026-12-03: "Category row, launch and all feel very good"):
  - Use the row in each Purpose.
  - Quit the app and open it again.
  - Use Surprise me with a kind.
  - Look at the Focus sun below the row.

  Record the answer of the owner in design.md.
