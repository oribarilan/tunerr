# Spec Delta

## Purpose

Defines the shared state of a Scene that all its Elements react to: Dials, Sections and how they follow each other, Reactions between Elements, and the shared Space.

## ADDED Requirements

### Requirement: A Scene has Dials
A Scene SHALL have one or more named Dials, each a value from 0 to 1, that describe its current state (for example Wind and Activity in the Forest). Dial values SHALL change smoothly, never in one step.

#### Scenario: Smooth change
- **WHEN** a Dial target changes from 0.2 to 0.8
- **THEN** the Dial value moves toward 0.8 over several seconds

### Requirement: Elements respond to Dials
Each Element SHALL declare how its level, event rate, spacing inside a run, distance and modulation respond to the Scene's Dials. A Section SHALL NOT hold values for individual Elements.

#### Scenario: Activity goes up
- **WHEN** the Forest's Activity Dial rises
- **THEN** the birds call more often and sound nearer, as the birds Element declares

#### Scenario: Run spacing follows a Dial
- **WHEN** an Element declares that its run spacing grows as a speed Dial falls, and the Dial falls from 0.6 to 0.1
- **THEN** the gap between the events inside each run gets longer

#### Scenario: Adding an Element
- **WHEN** a new Element is added to a Scene
- **THEN** no Section of that Scene needs a change for the new Element to follow the Sections

### Requirement: Sections set Dial targets and follow each other
A Scene SHALL have named Sections. Each Section SHALL set a target for each Dial and SHALL list which Sections can follow it. When a Section ends, the next one SHALL be picked at random from that list, after the Purpose has removed the Sections it does not allow.

#### Scenario: Section ends
- **WHEN** the Forest's "lively" Section ends
- **THEN** the next Section is one of those that "lively" lists and the Purpose allows

### Requirement: Section length
A Section SHALL last a random time between 1 and 2.5 minutes. The engine SHALL offer a fast-forward setting for testing that shortens Sections to 10 to 20 seconds and speeds up Dial changes.

#### Scenario: Normal length
- **WHEN** a Section starts with fast-forward off
- **THEN** it lasts between 60 and 150 seconds

### Requirement: The user's settings stay the center
Dials and Sections SHALL move an Element around the user's Control settings, not replace them.

#### Scenario: User sets the birds quiet
- **WHEN** the user sets the birds' Volume low and a lively Section starts
- **THEN** the birds get louder than the user's setting but stay near it

### Requirement: Reactions link events
A Scene SHALL be able to define Reactions. A Reaction SHALL watch for an event of one Element, or of one variant of that Element, and SHALL change the same Element or another Element for a limited time. The Purpose SHALL be able to make Reactions rarer.

#### Scenario: Reaction limited to one variant
- **WHEN** a Reaction watches only the grinder variant of the espresso machine and the steam variant plays
- **THEN** the Reaction does not fire

#### Scenario: Reaction ends
- **WHEN** a Reaction has changed an Element and its time has passed
- **THEN** the Element returns to its normal behavior

### Requirement: One Space per Scene
Each Scene SHALL have one Space: a shared reverb that every Element sends to, by an amount that its distance sets. In this version the user SHALL NOT see or change the Space.

#### Scenario: Two Elements at the same distance
- **WHEN** a bird and the woodpecker play at the same distance
- **THEN** both get the same amount of the same reverb

### Requirement: The Scene reports what it is doing
While a Scene plays, the engine SHALL report the current Section and SHALL report each Section change and each Reaction as a short line in plain words (for example "A strong gust: the birds go quiet"). The scene-player spec defines where the app shows them.

#### Scenario: A Reaction happens
- **WHEN** a strong gust makes the birds go quiet
- **THEN** the engine reports a line that says so
