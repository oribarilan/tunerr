# Proposal

## Why

Jam, Lounge and Lo-fi play indoors, but their art shows rolling hills or a city line. Cafe and Library put a window frame over outdoor land. On 2026-12-05 the owner compared indoor versions on the Indoor Art page (`showcases/tunerr-indoor-art.html`). The owner picked one version for each of the five Scenes: Jam J1 (three risers), Lounge L1 (lounge room), Lo-fi F1 (bedroom desk), Library B1 (reading room) and Cafe C1 (cafe room). The answer is in `backlog.md`, "Owner's answer on the indoor scene art (2026-12-05)".

## What Changes

- The three land layers of the five Scenes become parts of a room. Each layer stays one ridge, as today.
- Jam: a back riser, a middle riser and the front stage edge. The drum kit moves to the middle riser. The saxophone moves to the front stage edge.
- Lounge: a sideboard with lamps, a long sofa with the vibraphone beside it, and a small stage for the guitar.
- Lo-fi: a bedroom wall with a wide window, a shelf, and the desk front with the turntable on it. Today's city line moves behind the wall and shows through the window.
- Library: a wall with a wide window, bookshelves, and a reading table with the open book and the book stack on it.
- Cafe: a wall with a wide window, a back shelf, and the counter with the cup and saucer and the espresso machine on it.
- In Lo-fi, Library and Cafe, the far layer is a wall that covers the top of the screen. Only its window shows the Purpose sky with the sun or moon on its usual arc.
- In Jam and Lounge, a back wall in flat, darker Purpose colours replaces the sky. A room light replaces the sun or moon: a spotlight with a faint cone down to the stage in Jam, a pendant lamp in Lounge.
- On the iPhone player and the Mac menu card, the panel of each of the five Scenes is its near layer. This is the stage edge, the small stage, the desk front, the table or the counter.
- Cafe and Library stop using today's window drawing. The window drawing code and the `window` key of the Scene files go away.
- The new art shows in every view that shows the art today. These views are Home, the Home dock, the All scenes thumbnails, the iPhone player, the Mac menu card and the lock screen image. The new art follows the Purpose, light and dark mode and Sleep. The room lights do not move, so Reduce Motion needs no new rule.

Out of scope for this change:

- Indoor art for other Scenes, such as Techno.
- The options that the owner did not pick (J2, J3, L2).
- A light that moves, flickers or follows the music.
- A new ink rule for the words on the walls. The owner checks the words on the device first (design decision 10).
- Any change to the sound.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `scene-art`: how Scene art looks and moves. The change `add-train-ride-motion` creates this capability. This change adds requirements for the indoor rooms, with names that differ from the train change's names.

## Impact

- Core `Common` art code (`Core/Sources/Common/Art/`): land layers that rise above the land box, a back wall, the spotlight with its cone, the pendant lamp, the city behind the wall, and the removal of the window drawing.
- Home art (`Core/Sources/Common/Home/ListenArt.swift`): the back wall and its light on each page. `ListenLand` takes the kind row's place, as `ListenSky` does. `iOS/Home/ListenView.swift` passes it.
- Player art (`Core/Sources/Common/Player/SceneArt.swift`, `PlayerArtViews.swift`) and the lock screen image (`PaperArtView`).
- `Resources/Scenes/jam.json`, `lounge.json`, `lofi.json`, `library.json` and `cafe.json`: new ridges, new art keys and new detail places. `library.json` and `cafe.json` lose their `window`.
- Tests in `Core/Tests/CommonTests/`.
- No change to the sound, the conductor or the Mac app target.
