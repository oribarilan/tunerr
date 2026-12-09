# Design

## Context

The art of a Scene is in the `art` object of its file in `Resources/Scenes/`. `PaperArtView` stacks the sky, three land layers (far, middle, near) and the details of each layer. Each ridge is a polyline that spans the 393 pt phone width; a wider frame, such as the Mac card, stretches it to the frame's width. Details move by the rules in `DetailAnimation.swift`, driven by a `TimelineView` while `DetailClock.animates` is true. `DetailClock.moving` is false with Reduce Motion and while the Scene is paused.

Today the Train ride's train has the motion `run` (it crosses in about 37 s of a 46 s period) and the event `jolt`. The telegraph poles are a still `cut` detail that repeats every 524 pt (four poles). Only the Train ride uses `run`. Cafe, Library and Jam also use `jolt`.

The owner's choices come from the Train Motion page. The page's code is the reference for the look and the motion: `showcases/tunerr-train-motion.html`.

## Goals / Non-Goals

Goals: the land scrolls past a parked train at the chosen speeds, with no seam; the speed follows the section and the Speed dial; the train dips gently; the motion is the same on the iPhone and the Mac card; Reduce Motion and pause give a still frame.

Non-Goals: scrolling land on other Scenes, changes to the sound, a true depth order.

## Decisions

### 1. Scroll speeds are art data

The art gets the speeds, not the code. Each ridge gets a scroll speed in iPhone points per second, in a new optional `scroll` array on the art object, one value per ridge: far 2, middle 9, near 24. A detail gets the new motion `scroll` and a `speed`; the poles get 70. These are the owner's Medium values. A Scene with no `scroll` keeps today's still land.

### 2. Speeds scale with the frame

A ridge scrolls at its speed times the frame's horizontal stretch (frame width / 393), so it takes the same time to loop on the iPhone and on the Mac card. A detail scrolls at its speed times the detail scale of the frame (1 on the iPhone, `MenuLayout.cardDetailScale` 1.8 on the card), so the same number of poles pass each second.

### 3. The land repeats

A scrolling ridge repeats every frame width. Its two ends must meet at the same height and slope. The ridges in `train.json` already end at the height they start at; change the last 16 pt of each ridge so it meets the start with the same slope (a cubic Hermite blend, as the Train Motion page does). Store the changed points in `train.json`, so the code draws the ridge as it is. A test checks that each scrolling ridge's first and last points have the same height. A scrolling detail repeats every width of its `box` times its scale, enough copies to cover the frame. The scroll offset is taken modulo the period, so it never grows without bound in the drawing.

### 4. The speed follows the section and the Speed dial

The scroll factor is `section speed / cruise speed × (0.4 + user Speed)`:

- `section speed` is the playing section's own value of the dial named in the art's `scroll` settings (`speed` for the Train ride): Cruising 0.55, Slowing 0.2, At a station 0, Departing 0.4. The live dial value of the conductor does not drop to 0 at a station (it is the user dial plus a section offset), so it is not used.
- `cruise speed` is 0.55, so Cruising at the default Speed dial gives the Medium speeds.
- `user Speed` is the Speed dial in Tune, 0 to 1, default 0.6. At 0.6 the term is 1; at 0 it is 0.4; at 1 it is 1.4.
- The factor eases toward its target with the conductor's time constant for dials, 12 s, so the land slows into a station and picks up when it departs.
- The scroll offset integrates the factor over time. It does not jump when the factor changes.
- With no playing section, such as Home art before the Scene plays, the factor is 1.

Where the art reads the section and the Speed dial (the player's snapshot, `PlayerModel` or `ScenePlayback`) is left to the implementer. Keep it to one narrow input that the art views take.

### 5. The train is parked, and dips

The train detail loses `run` and keeps its place (`x` 0.381679). Its event becomes the new event `dip`: one dip of 0.6 pt down and back over the event's length, `sin(u × π) × 0.6 × reach`, with no rotation. `jolt` stays as it is for the other Scenes. Remove the `run` motion and its code, since no Scene uses it after this change, and move its tests to the parked train.

### 6. Reduce Motion, pause and still images

When `DetailClock.moving` is false, every scroll offset is 0, so the frame matches today's still art apart from the train's place. Sleep keeps its existing pace (0.6) for the scroll.

### 7. Where the motion shows

Every view that animates the art today shows the scroll: the iPhone player and the Mac menu card. Home's art never moves, so Home stays still. Still views (Home, Now Playing, the All scenes thumbnails, the card's cached still image) draw offset 0.

## Risks / Trade-offs

- Drawing three land layers twice or more and redrawing them at 30 frames a second costs more than today's still land. Measure on the iPhone in a Release build before release, with the `apple-ios-smooth-ui` method. If it stutters, draw each layer once to an image and slide the image.
- The near ridge passing slower than the poles is not true depth. The owner saw it and chose it.

## Owner check

The owner chose option A, Medium speed, the Subtle jolt and a speed that follows the sound on 2026-12-04. After the build, install it on the iPhone and the Mac and ask the owner to watch a full section cycle, including a station.

## Implementation notes

- Task 2.1's tests read the real `train.json`, so 2.1 adds its `scroll` array, the poles' `scroll` motion and speed, and the train's `dip` event with no motion; task 3.1 adds only the ridge blend.
- The ridge blend uses 1 pt steps where the Train Motion page uses 2 pt, so the slope of the last segment is within 0.05 of the first segment's slope, as the 3.1 test requires. The curve is the same.
- The near ridge also scrolls in the player's panel, as the page's Mac card does, so the land under the play button moves while the button stays at its place.
- The speed input is `LandPace`, filled by `PlayerModel.landPace`. The iPhone player and the Mac card both draw from a `PlayerModel`, so one property feeds both. `LandPace` also carries Sleep, so Sleep's slower pace is part of the factor that the travel eases toward.
- `LandPace` finds the playing Section by the Section id that the player's snapshot carries, and reads its target for the dial `speed`. The art's `scroll` holds only the ridge speeds and names no dial, so `speed` is a named constant next to the cruise speed 0.55, which decision 4 gives.
- Home stays still. Home's art has never moved (`ListenLand` is always built with `moving` false), and decision 7 shows the scroll only where the art moves today. If Home moves later, its land scrolls at factor 1.
- When the player or the Mac card opens, the land starts at the pace of that moment and does not ease from 1, so a Scene opened at a station shows a still land at once.
- When the art starts to move again (play after pause, or Reduce Motion turning off), the travel restarts from 0 at the eased factor of that moment, so the land starts from its rest frame and does not jump.
