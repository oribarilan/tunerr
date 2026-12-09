# Spec Delta

## ADDED Requirements

### Requirement: Scrolling land
A Scene's art MAY give each ridge and each detail a scroll speed. While the art moves, each part with a scroll speed SHALL move from right to left at its own speed and SHALL repeat without a seam. The sun or moon SHALL not move. The Train ride SHALL scroll its telegraph poles at 70, its near ridge at 24, its middle ridge at 9 and its far ridge at 2 iPhone points per second while it cruises at the default Speed dial. The owner chose these speeds on 2026-12-04.

#### Scenario: Cruising
- **WHEN** the Train ride plays in its Cruising section with the Speed dial at its default
- **THEN** the poles pass at 70 pt per second, the near ridge at 24, the middle ridge at 9 and the far ridge at 2

#### Scenario: No seam
- **WHEN** the land has scrolled for any length of time
- **THEN** no gap, step or break shows where one copy of a ridge or of the poles meets the next

#### Scenario: Mac card
- **WHEN** the Train ride plays in the Mac menu card
- **THEN** each ridge takes the same time to loop as on the iPhone, and the same number of poles pass each second

### Requirement: Land follows the train's speed
The scroll speed SHALL follow the playing section's speed and the Speed dial. The land SHALL ease to a stop in a section whose speed is 0 and SHALL pick up again when the next section has a speed above 0. A change of speed SHALL ease over time and SHALL not make the land jump.

#### Scenario: Station
- **WHEN** the Train ride moves from Slowing to At a station
- **THEN** the land slows and comes to a stop, and the train stays at its place

#### Scenario: Departing
- **WHEN** the Train ride moves from At a station to Departing
- **THEN** the land starts to move again, slower than when it cruises

#### Scenario: Speed dial
- **WHEN** the user turns the Speed dial up while the train cruises
- **THEN** the land passes faster

### Requirement: Parked train
The Train ride's train SHALL stay at its place. On each rail click it SHALL dip once, 0.6 pt down and back, with no tilt. Other Scenes SHALL keep their own jolt.

#### Scenario: Rail click
- **WHEN** a rail click plays in the Train ride
- **THEN** the train dips 0.6 pt and comes back, with no tilt, and does not move sideways

#### Scenario: Cafe cup
- **WHEN** an event jolts the cup in the Cafe
- **THEN** the cup moves as it does before this change

### Requirement: Still land
With Reduce Motion on, while the Scene is paused, and in still images of the art, the land SHALL stay at its rest place and the train SHALL stay at its place.

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and the Train ride plays
- **THEN** the land and the train do not move
