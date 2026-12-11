# Spec Delta

## ADDED Requirements

### Requirement: Reset in Tune
Tune SHALL have a Reset button beside Done. Reset SHALL bring back the default value of each Control, recording toggle and user Dial of the open Scene, and SHALL keep the Purpose, the overall volume and the Section. The player SHALL then offer Undo for 5 s with the message "Back to defaults", in the same toast as Remix's Undo. Undo SHALL bring back the values from before the Reset. Reset SHALL be disabled while every value is at its default. The owner chose this on 2026-12-11.

#### Scenario: Reset and undo
- **WHEN** the user has changed the Birds Volume of the Forest and taps Reset, then Undo within 5 s
- **THEN** the Volumes go back to the Forest's defaults, and Undo brings back the changed Birds Volume

#### Scenario: Nothing to reset
- **WHEN** every value of the open Scene is at its default
- **THEN** Reset is disabled
