# Spec Delta

## Purpose

Defines how one Element of a Scene sounds: where its audio comes from, when it plays, where it sits, how it varies on its own, and which Controls the user gets for it.

## ADDED Requirements

### Requirement: Element has a Sound with variants
Each Element SHALL have a Sound made of one or more recordings, called variants. The user SHALL be able to turn each variant on or off. At least one variant SHALL stay on.

#### Scenario: Turning off the last variant
- **WHEN** one variant of an Element is on and the user tries to turn it off
- **THEN** the variant stays on

#### Scenario: Only enabled variants play
- **WHEN** the user turns off variant B of the birds
- **THEN** no bird call from variant B plays until the user turns it on again

### Requirement: Continuous Timing loops with no audible seam
An Element with continuous Timing SHALL play its recording as an endless loop. The loop point SHALL have no gap, click or sudden change in level.

#### Scenario: Loop point
- **WHEN** a continuous Element plays past the end of its recording
- **THEN** playback continues from the start with no gap or click

#### Scenario: Different start points
- **WHEN** a Scene starts
- **THEN** each continuous Element starts at a random point in its recording

### Requirement: Continuous Elements rotate between variants
When more than one variant of a continuous Element is on, the Element SHALL crossfade to a different enabled variant at random intervals between 2 and 4 minutes. Each crossfade SHALL take about 20 seconds.

#### Scenario: Rotation
- **WHEN** wind variants A and C are on and variant A has played for 4 minutes
- **THEN** the wind has crossfaded to variant C

### Requirement: Random Timing plays events in runs
An Element with random Timing SHALL play single events at random times. The Amount control SHALL set the average event rate. After an event, the next event SHALL sometimes come soon from the same source (a run) and otherwise after a random pause.

#### Scenario: Average rate
- **WHEN** the Amount is set to a rate of 6 events per minute and the Scene plays for 10 minutes with no Section or Purpose effect
- **THEN** between 30 and 90 events play

#### Scenario: A run keeps one source
- **WHEN** an event starts a run
- **THEN** every event in that run uses the same variant, side and distance

### Requirement: Events vary in pitch and level
Each event SHALL play with a small random change of pitch and level (within ±1.5 dB). The pitch change SHALL stay within ±3%, unless the Element's scene file sets its own range, which SHALL be at most ±6%.

#### Scenario: Two events from the same clip
- **WHEN** the same clip plays twice
- **THEN** the two plays can differ in pitch and level within those limits

### Requirement: Placement sets side and distance
Each event SHALL have a side (left to right) and a distance. A farther sound SHALL be quieter, have less treble and have more reverb from the Scene's Space. Each new run SHALL get a new random side and a distance spread around the Element's Distance control.

#### Scenario: Moving an Element farther away
- **WHEN** the user moves the birds' Distance control to the right
- **THEN** new bird calls play quieter, duller and with more reverb

### Requirement: Every Element level always moves a little
Each Element's level SHALL drift slowly at random, at all times and for all Purposes. With Relax it SHALL stay within about ±2.5 dB, and with Focus and Sleep within about ±1.5 dB. Each move to a new target SHALL take 4 seconds or more.

#### Scenario: Static settings
- **WHEN** the user changes nothing for one minute with Relax
- **THEN** the level of each Element still varies within about ±2.5 dB, and no move takes less than 4 seconds

#### Scenario: Smaller drift for Sleep
- **WHEN** the user changes nothing for one minute with Sleep
- **THEN** the level of each Element varies within about ±1.5 dB

### Requirement: Elements can have slow modulation
An Element SHALL be able to have slow modulation of its level and tone, such as wind gusts. A gust SHALL rise, hold and fall, and SHALL sound brighter at its peak than in a lull.

#### Scenario: A gust
- **WHEN** a gust plays on the wind
- **THEN** the wind gets louder and brighter for a few seconds and then returns to its lull level

### Requirement: Controls use fixed slots
Each Element SHALL show its Controls in this order: Volume, Amount, Distance, then any controls only that Element has. An Element SHALL show only the slots that apply to it. Each slot SHALL use the Element's own label. Moving any slider to the left SHALL always mean less or nearer.

#### Scenario: Labels
- **WHEN** the user opens the controls of the birds
- **THEN** the Amount slot reads in the birds' own words, such as "How often"

#### Scenario: Volume at zero
- **WHEN** the user sets an Element's Volume to zero
- **THEN** the Element is silent and plays no new events
