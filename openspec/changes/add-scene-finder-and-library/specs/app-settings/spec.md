# Spec Delta

## Purpose

Defines the Settings screen: the other-audio mode, Sound setup, the Credits page, the test panel switch and About.

## ADDED Requirements

### Requirement: Settings screen
The Settings button on Home SHALL open a screen with the other-audio mode, Sound setup, Credits, a Show test panel switch and About. Sound setup SHALL open the Sound setup page of the profile capability.

#### Scenario: Open Settings
- **WHEN** the user taps Settings on Home
- **THEN** the screen shows the other-audio mode, Sound setup, Credits, Show test panel and About

### Requirement: Credits page
The Credits page SHALL list every bundled audio file by scene, with its title, author, license and a link to its Freesound page.

#### Scenario: Open a credit
- **WHEN** the user taps a credit
- **THEN** the Freesound page of that sound opens in the browser

### Requirement: Credit in About
About SHALL end with one line that credits the sound makers: "Sounds from the Freesound community". The full list SHALL stay on the Credits page. The launch screen SHALL show no text, as the Launch into Home requirement of the scene-finder spec describes. The owner chose About for the credit line on 2026-12-03.

#### Scenario: Credit line in About
- **WHEN** the user opens About
- **THEN** the last line is "Sounds from the Freesound community"

### Requirement: Show test panel
The Show test panel switch SHALL be off by default. When it is on, the player SHALL show a small button that opens the test panel, in addition to the long press on the scene name.

#### Scenario: Turn on the test panel
- **WHEN** the user turns on Show test panel and opens a scene
- **THEN** the player shows the test panel button

### Requirement: About
About SHALL show the app version and build, the core version, the Mozilla Public License 2.0 of the code, a link to the source repository and the line "Tunerr plays sounds for relaxing, focusing and sleeping. It is not a medical device and does not diagnose or treat any condition."

#### Scenario: Open About
- **WHEN** the user opens About
- **THEN** it shows the app version, the core version, the license, the repository link and the not-a-medical-device line
