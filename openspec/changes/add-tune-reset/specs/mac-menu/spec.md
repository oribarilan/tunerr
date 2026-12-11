# Spec Delta

## ADDED Requirements

### Requirement: Reset in the menu's Tune
The menu's Tune SHALL have a Reset button beside the Elements heading. It SHALL work as the Reset in Tune requirement of the scene-player spec. The menu SHALL show its Undo offer as it shows Remix's, and Command-Z SHALL also undo while the offer shows.

#### Scenario: Undo a Reset with the keyboard
- **WHEN** the user clicks Reset and presses Command-Z within 5 s
- **THEN** the values from before the Reset come back
