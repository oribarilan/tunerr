# Tasks

Each task names how to verify it. Run the Core tests with `swift test --skip tenMinutes` in `Core/` unless the task says otherwise. Build the iPhone app and run the UI tests on the iPhone 18 Pro simulator with the commands in `AGENTS.md`.

## 1. Specs

- [x] 1.1 Write the scene-finder spec delta and record the decisions in design.md. Verify with `openspec validate keep-scene-across-purposes --strict`.

## 2. Core

- [x] 2.1 Add `ListenStream.swipePage(anchor:from:in:)`, as design.md decision 1 says. Verify with unit tests:
  - The anchor's page when the stream has it.
  - The same index when the stream does not have it.
  - The last page of a shorter stream.
  - A swipe back lands on the start, also after a full loop.
  - A page move in the other Purpose makes a new anchor (the Rain case).
  - Kind filters on both sides, with the bundled Scenes.
  - A stream with one page.
- [x] 2.2 Replace `ListenMotion.pageCounts` with `streams`, add `anchor` and set the neighbours' pages when a swipe starts, as design.md decisions 2 to 4 say. Verify with unit tests:
  - The neighbour's page is the mapped page as soon as a drag locks sideways, in both directions.
  - A drag that springs back keeps the current page and the anchor.
  - A flick and a Purpose word tap land on the mapped page.
  - A vertical move, Surprise me, `show(page:)` and `place(page:)` set the anchor. A swipe does not.
  - The first streams set the anchor to the first page.
  - A drag that catches the stream in flight and goes sideways lets the stream land on its page.

## 3. iPhone

- [x] 3.1 Give `ListenMotion` the Scene ids of each shown stream in `ListenView.countPages()`. Verify that the iPhone app builds.
- [x] 3.2 Add a UI test: from the Library page of Focus, swipe to Sleep, check the Scene name of the page at Library's index, swipe back and check Library. Verify with the Home and player UI tests on the iPhone 18 Pro simulator.
- [x] 3.3 Update the UI tests that expected the first page after a Purpose change: `KindRowUITests.testAKindInRelaxLeavesFocusOnAll` and `MixesUITests.testTappingRainStormWithSleepInHistoryStartsRainStormWithSleep`.

## 4. Checks

- [x] 4.1 Run the format and the lint, the 700-line check, the full `swift test`, both app builds and the Mac tests.

## 5. Review fixes

- [x] 5.1 Keep a touch that catches a swipe in flight sideways, and end the last of a spring back, as design.md decision 5 says. Verify with unit tests for a scroll that catches a flick and a scroll that catches the end of a spring back.
- [x] 5.2 Ignore Surprise me during a swipe. Verify with a unit test.
- [x] 5.3 Let a pull that a sideways drag catches finish, and map from where the stream rests. A pull to surprise sets the anchor to the first page. Verify with unit tests.
- [x] 5.4 Set the anchor at a kind tap. Verify with a unit test for a swipe that starts during the fade.
