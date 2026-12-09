# Spec Delta

## Purpose

Defines how playback behaves around the rest of the phone: in the background, on the lock screen and headphones, with other apps' audio, during interruptions, and when the user switches scenes.

## ADDED Requirements

### Requirement: Background playback
The scene SHALL keep playing when the screen locks or the user leaves the app.

#### Scenario: Lock the phone
- **WHEN** a scene plays and the user locks the phone
- **THEN** the scene keeps playing

### Requirement: Lock screen and headphone controls
In Pause other audio mode, the lock screen and Control Center SHALL show the scene's name and art with play and pause, and headphone play and pause SHALL work. In the two modes that mix with other audio, iOS shows none of these controls. The app SHALL offer no skip or seek controls there.

#### Scenario: Pause from AirPods
- **WHEN** a scene plays and the user presses pause on AirPods
- **THEN** the scene fades out and pauses

### Requirement: Other-audio modes
Settings SHALL offer three modes for audio from other apps: Pause other audio (the default), Duck under other audio, and Play alongside.

#### Scenario: Pause other audio
- **WHEN** the mode is Pause other audio and music plays in another app, and the user plays a scene
- **THEN** the other app's music stops

### Requirement: Other-audio mode for this iPhone only
The other-audio mode SHALL apply to this iPhone only and SHALL NOT sync to other devices.

#### Scenario: Change the mode
- **WHEN** the user changes the other-audio mode on this iPhone
- **THEN** the new mode applies on this iPhone, and no other device's mode changes

### Requirement: Other-audio note
Under the modes, Settings SHALL say that the mode is for this iPhone only, and that the lock screen, Control Center and AirPods control the scene only with Pause other audio, because iOS gives those controls only to an app that does not mix with other audio.

#### Scenario: Read the note
- **WHEN** the user opens Settings
- **THEN** the note under the modes says that the mode is for this iPhone only, and that the lock screen, Control Center and AirPods control the scene only with Pause other audio

### Requirement: Duck under other audio
In Duck mode, while another app plays audio, the scene SHALL get about 12 dB quieter, and it SHALL return to its level when the other audio stops.

#### Scenario: A podcast starts
- **WHEN** the mode is Duck and a scene plays, and the user starts a podcast in another app
- **THEN** the scene gets about 12 dB quieter and keeps playing, and it returns to its level when the podcast stops

### Requirement: Interruptions
When a call or an alarm interrupts playback, the scene SHALL pause. When the interruption ends and the system says playback may resume, the scene SHALL fade back in.

#### Scenario: Phone call
- **WHEN** a call comes in while a scene plays, and the call ends
- **THEN** the scene paused during the call and fades back in after it

### Requirement: Crossfade between scenes
When the user starts a scene while another plays, the old scene SHALL fade out and the new one SHALL fade in over about 4 seconds, with no silence between them.

#### Scenario: Switch from Forest to Ocean beach
- **WHEN** Forest plays and the user starts Ocean beach
- **THEN** Forest fades out while Ocean beach fades in, with no gap
