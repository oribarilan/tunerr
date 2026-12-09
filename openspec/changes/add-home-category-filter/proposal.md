# Proposal

## Why

With the six music scenes, the Relax stream has 13 pages and the first music scene is far down the stream. The owner wants to reach one kind of scene (Nature, Urban, Music or Noise) without paging through the others, and expects people to want one kind per Purpose, for example Focus with music and Sleep with nature (`backlog.md`, "Category navigation on Home").

On 2026-12-03 the owner approved variant A2 of `showcases/tunerr-category-nav.html`: a quiet row of kinds under the Purpose words that filters the Purpose's stream.

## What Changes

- Add a row of kinds under the Purpose words on Home: All, then each kind that has a Scene in the Purpose's stream, in the order of Core's `SceneKind` (Nature, Urban, Music, Noise).
- One tap on a kind filters the current Purpose's stream to that kind. The chosen word stays lit. All shows the full stream.
- Each Purpose keeps its own kind. The choice is kept when the app quits and opens again. On first launch every Purpose shows All.
- Surprise me picks only from the filtered stream.
- When the saved kind has no Scene in the Purpose's stream, Home shows All for that Purpose.
- After a kind change, the page stays on the same Scene if it is still in the stream. If not, it goes to the stream's first page.
- The row fades with the captions during a sideways swipe. A sideways swipe that starts on the row changes the Purpose.
- The first-launch swipe hint moves above the Purpose words, and the sun or moon on Home stays below the row. In Focus this puts the sun a little lower than today.
- Core derives the kinds and their order from `SceneKind` and the scene catalog, so the iPhone and the Mac see the same Scenes and kinds.

Out of scope for this change:

- The Mac menu. Its Scenes list keeps its kind groups and gets no filter.
- All scenes. Its own kind filter does not change.
- A kind mark on the row while it shows All (the mockup's "faint mark" idea). The owner can ask for it later.
- More than one kind at a time, and filters other than kind.
- Sync of the chosen kinds to other devices.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `scene-finder`: Home's stream shows only the Purpose's chosen kind, Surprise me picks inside that kind, and new requirements cover the kind row, its memory per Purpose, the fallback to All, the page after a kind change, the row during a swipe, its layout, VoiceOver and Reduce Motion.

## Impact

- `Core/Sources/Common/Home/`: `ListenStream` gets the kinds of a stream and a filtered stream. A new store keeps the kind of each Purpose. `ListenLayout` gets the row constants and the sun limit, and the Home sky keeps the sun or moon below the row.
- `iOS/Home/`: a new row view, and changes to `ListenView`, `PurposeWords` (the hint) and `HomeView`.
- `TunerrUITests/`: new UI tests for the row, and screenshots of Home with the row in light and dark mode.
- No new dependency. No change to the scene files, the Mac app or the player.
