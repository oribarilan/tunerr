# Spec Delta

## Purpose

Defines the Noise scene: white, pink and brown noise that the app synthesizes on the device, for listeners who want a steady masking sound.

## ADDED Requirements

### Requirement: Noise Elements
The Noise scene SHALL have three continuous Elements: White noise, Pink noise and Brown noise. The app SHALL synthesize them on the device. They SHALL have no recordings and no loop point.

#### Scenario: Long play
- **WHEN** the Noise scene plays for one hour
- **THEN** no repeat or loop point can be heard

### Requirement: Noise defaults
The Noise scene SHALL start with Brown noise at 60%, Pink noise at 25% and White noise at 0%. Each Element SHALL have only a Volume control.

#### Scenario: First play
- **WHEN** the user plays the Noise scene with no changes
- **THEN** only brown and pink noise are audible

### Requirement: One steady Section
The Noise scene SHALL have one Section, Steady, with no Dials. It SHALL fit Relax, Focus and Sleep. The small random level movement of every Element SHALL still apply.

#### Scenario: Remix in Noise
- **WHEN** the user taps Remix in the Noise scene
- **THEN** the scene stays in Steady and only the Element Volumes change
