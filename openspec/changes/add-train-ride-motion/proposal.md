# Proposal

## Why

In the Train ride art, the train runs across a still land, so it reads as a toy crossing a picture and not as a ride. On 2026-12-04 the owner compared three versions on the Train Motion page (`showcases/tunerr-train-motion.html`) and chose option A: the train stays at its place and the land moves past it. The owner also chose the Medium speed, the Subtle jolt and a land that follows the train's speed in the sound, so it stops at a station. The answers are in `backlog.md`, "Owner's answer on the Train ride motion".

## What Changes

- The Train ride's train stays at its place. It no longer runs across the screen.
- The land scrolls from right to left behind and in front of the train, each layer at its own speed: the telegraph poles fastest, then the near ridge, then the middle ridge, and the far ridge slowest. The sun or moon does not move.
- The ridges and the poles repeat without a seam.
- The scroll speed follows the speed of the playing section (Cruising, Slowing, At a station, Departing) and the Speed dial in Tune. The land eases to a stop at a station and picks up when the train departs.
- On a rail click the train dips once, 0.6 pt down and back, with no tilt. Today's 1.5 pt bounce with a 2 degree tilt stays on the other Scenes that use it (Cafe, Library, Jam).
- The same motion shows on the iPhone player and on the Mac menu card. Home and the other still views draw the land at rest.
- With Reduce Motion, while the Scene is paused, and in still images, the land stays at its rest place and the train at its place.

Out of scope for this change:

- Scrolling land on other Scenes. The motion is general, but only the Train ride uses it.
- Any change to the Train ride's sound.
- A true depth order where the near ridge passes faster than the poles. The owner saw the calmer order and chose it.

## Capabilities

### New Capabilities

- `scene-art`: how Scene art moves. This change adds the scrolling land, the parked train and the dip. It does not restate the other art motions.

### Modified Capabilities

None.

## Impact

- Core `Common` art code (`Core/Sources/Common/Art/`): a scroll motion for land layers and details, ridges that repeat, a speed that follows the section, and a new `dip` event.
- `Resources/Scenes/train.json`: the train loses its run, the poles and the ridges get scroll speeds, the train's event becomes `dip`, and the ridges get ends that meet.
- Tests in `Core/Tests/CommonTests/`.
- No change to the sound, the conductor or the apps' own targets, unless the speed needs a new value in the player's snapshot.
