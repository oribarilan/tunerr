# Spec Delta

## MODIFIED Requirements

### Requirement: All scenes
The All scenes button SHALL open a grid of every scene with no Purpose filter. A filter SHALL offer All, Nature, Urban, Noise and Music. Scenes that fit no current Purpose SHALL be reachable here.

#### Scenario: Open All scenes
- **WHEN** the user taps All scenes
- **THEN** the grid shows every version 1 scene, Cafe and Library included

#### Scenario: Filter by kind
- **WHEN** the user picks the Urban filter
- **THEN** the grid shows Cafe, Library and Train ride only

#### Scenario: Filter by Music
- **WHEN** the user picks the Music filter
- **THEN** the grid shows the music scenes, Lo-fi among them
