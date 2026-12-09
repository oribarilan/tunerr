# Spec Delta

## Purpose

Defines how the app keeps what the user tuned: automatic saving per scene, named Mixes, and the My mixes tab with the saved Mixes and the play history.

## ADDED Requirements

### Requirement: Automatic saving per scene
The app SHALL save the user's Control values, variant toggles, user Dial values and Purpose for each scene automatically. When the user opens the scene again, the app SHALL restore them.

#### Scenario: Reopen a scene
- **WHEN** the user lowers the birds in Forest, closes the app and opens Forest again
- **THEN** the birds are at the lowered setting

### Requirement: A Mix holds only changes
A saved state or a named Mix SHALL hold only the values that differ from the scene's defaults, plus the Purpose. A later change to a scene's defaults SHALL reach every value that the user did not change.

#### Scenario: Default changes in an update
- **WHEN** an app update makes the Forest stream quieter by default and the user never changed the stream
- **THEN** the user's Forest uses the new stream level

### Requirement: Named Mixes
The Save button in the player's control bar SHALL save the current state as a named Mix. The suggested name SHALL be the scene name plus a number (for example "Forest 2"), and the user SHALL be able to edit it.

#### Scenario: Save a Mix
- **WHEN** the user taps Save in Forest and accepts the name
- **THEN** a Mix named "Forest 2" appears on the Forest page on Home and under Saved in My mixes

### Requirement: My mixes
The My mixes tab SHALL show Saved, a list of every named Mix. In the list the user SHALL be able to play, rename and delete each Mix. Deleting SHALL ask for confirmation.

#### Scenario: Delete a Mix
- **WHEN** the user deletes "Forest 2" and confirms
- **THEN** the Mix is removed from My mixes and from the Forest page

### Requirement: History
The My mixes tab SHALL show History below Saved: the user's recent sessions, newest first. Each entry SHALL show the scene or Mix name, the Purpose, when it started and how long it played. Tapping an entry SHALL start that scene or Mix with that Purpose.

#### Scenario: Play from History
- **WHEN** History shows "Rain storm, Sleep, yesterday 23:04, 45 min" and the user taps it
- **THEN** Rain storm starts with Sleep
