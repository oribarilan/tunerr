# Proposal

## Why

Today each Purpose keeps its own page on Home. A swipe from Relax on Rain to Focus shows whatever page Focus showed last, often Forest. The owner wants the swipe to keep the Scene: "I want to keep the scene (if possible) when I swipe left / right. If the scene is missing, we should map to the similar number on the new purpose, and when swiped back, should land on the scene we started."

## What Changes

- Home keeps one anchor Scene. The anchor is the last Scene that the user moved to with a vertical page move, or that Surprise me or a kind change landed on. At launch the anchor is the Scene that Home first shows.
- A sideways swipe, a flick or a tap on a Purpose word does not change the anchor.
- A swipe to a Purpose shows the anchor's page when that Purpose's shown stream has the anchor. If not, it shows the page at the same index as the current page, clamped to the new stream's last page.
- So a swipe back lands on the Scene the user started on, also after a full loop through the three Purposes.
- During a sideways drag, the neighbour's land, sun and captions already show the page that the swipe lands on.
- The index counts within each Purpose's shown stream, after its kind filter. Each Purpose keeps its own kind, as today.
- A kind change keeps its rule: the same Scene if the new stream has it, else the first page. It sets the anchor to the Scene it lands on.
- A drag that catches the stream in flight and then goes sideways lets the stream finish its move to the page it was going to. Today the stream stops between two pages.

Out of scope for this change:

- The player's Purpose menu. It changes the Purpose of the session, not Home's Purpose, as today.
- The Mac menu. Its Scene list has no pages.
- Keeping the anchor when the app quits.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `scene-finder`: new requirements for the anchor Scene and the page that a Purpose change lands on.

## Impact

- `Core/Sources/Common/Home/`: `ListenStream` gets the pure mapping. `ListenMotion` keeps the Scene ids of each shown stream in place of the page counts, keeps the anchor and sets the neighbours' pages when a swipe starts.
- `iOS/Home/ListenView.swift`: gives `ListenMotion` the Scene ids of each shown stream.
- `Core/Tests/CommonTests/` and `TunerrUITests/`: new tests.
- No new dependency. No change to the scene files, the Mac app or the player.
