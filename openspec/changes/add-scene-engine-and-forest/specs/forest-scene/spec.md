# Spec Delta

## Purpose

Defines the Forest scene: its Elements, Dials, Sections, Reactions and audio, so that it sounds like one living forest and not a set of loops.

## ADDED Requirements

### Requirement: Forest Elements
The Forest SHALL have four Elements: Wind in trees (continuous, with gusts), Stream (continuous), Birds (random) and Woodpecker (random). Each SHALL have three recording variants from the prototype, all on by default.

#### Scenario: Open the Forest
- **WHEN** the user opens the Forest
- **THEN** the app lists Wind in trees, Stream, Birds and Woodpecker, each with variants A, B and C turned on

### Requirement: Forest default settings
The Forest SHALL start with these Controls: Wind Volume 55% and Gusts at the middle; Stream Volume 25%; Birds Volume 60%, a rate near 6 calls per minute and a distance near 10 m; Woodpecker Volume 50%, a rate near 1.4 per minute and a distance near 25 m. The stream SHALL start quieter than the wind, because a loud stream makes the forest sound like rain.

#### Scenario: First play
- **WHEN** the user plays the Forest with no changes
- **THEN** the wind is clearly louder than the stream

### Requirement: Wind gusts
The wind SHALL have a Gusts control from steady to gusty. At the middle setting, gusts SHALL come about every 15 to 25 seconds, rise in under 2.5 seconds and fade in under 4 seconds. Gust strength SHALL vary from gust to gust.

#### Scenario: Gusts set to steady
- **WHEN** the user moves Gusts fully to the left
- **THEN** the wind plays with no gusts

### Requirement: Forest Dials and Sections
The Forest SHALL have two Dials, Wind and Activity, and four Sections: calm (low Wind, medium Activity), breezy (high Wind, low Activity), lively (low Wind, high Activity) and hush (very low Wind, very low Activity). Hush SHALL be followed only by calm.

#### Scenario: Lively Section
- **WHEN** the Forest enters the lively Section
- **THEN** over several seconds the birds call more often and nearer, the woodpecker calls more often, and the wind gets softer

#### Scenario: Breezy Section
- **WHEN** the Forest enters the breezy Section
- **THEN** over several seconds the gusts get stronger and more frequent and the birds call less often

### Requirement: Birds and woodpecker sound like animals
The Forest SHALL make the birds and woodpecker change their call rate over time, with quiet and busy spells that each last 1 to 3 minutes, on top of the Activity Dial.

#### Scenario: Busy spell
- **WHEN** the birds are in a busy spell
- **THEN** they call more often than their Amount setting alone gives

### Requirement: A strong gust hushes the birds
When a strong gust starts, the birds SHALL stop calling until a few seconds after the gust has faded. After such a gust, the woodpecker SHALL often call once in the quiet, before the birds return.

#### Scenario: Strong gust
- **WHEN** a strong gust plays
- **THEN** no bird calls start during the gust, and the birds start again 1.5 to 4.5 seconds after it fades

### Requirement: Birds answer each other
After a bird finishes a run, a second bird of the same kind SHALL sometimes answer from the other side, after a short pause.

#### Scenario: An answer
- **WHEN** a bird on the left finishes a run and an answer is chosen
- **THEN** a bird of the same variant calls from the right within about 2 seconds

### Requirement: Forest audio and credits
The Forest SHALL use only the CC0 Freesound recordings that the prototype uses, as listed in `prototypes/forest/raw/meta.json`. The CREDITS file SHALL list each one with its Freesound URL, author and license.

#### Scenario: Credits complete
- **WHEN** a person reads CREDITS
- **THEN** every bundled Forest audio file has an entry with its URL, author and license

### Requirement: Forest sharp Element
The Forest file SHALL mark the Woodpecker as sharp and the Wind, Stream and Birds as not sharp. The mark is provisional until the owner answers the sharp questions of the listening round `prototypes/assessment/rounds/2026-11-29-tuning.json`.

#### Scenario: Woodpecker mark
- **WHEN** the engine loads the Forest
- **THEN** the Woodpecker is marked sharp and the Birds are not
