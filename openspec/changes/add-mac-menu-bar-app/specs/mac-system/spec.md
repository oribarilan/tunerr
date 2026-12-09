# Spec Delta

## Purpose

Defines how the Mac app works with the rest of the Mac: Now Playing and the play/pause key, other apps' audio, sleep, output device changes, Open at login, the Settings window, Quit and what the app keeps between launches.

## ADDED Requirements

### Requirement: Now Playing on the Mac
Control Center's Now Playing SHALL show the scene's name, the Purpose and the scene's art, with play and pause only. The keyboard's play/pause key SHALL play and pause the scene while Tunerr is the Now Playing app. The app SHALL offer no skip or seek controls there.

#### Scenario: Pause with the play/pause key
- **WHEN** Forest plays and the user presses the play/pause key
- **THEN** Forest fades out and pauses, and the menu bar icon shows the paused state

### Requirement: Other apps' audio on the Mac
Settings SHALL offer two other-audio modes on the Mac: Duck under other audio, the default, and Play alongside. The Mac app SHALL NOT offer Pause other audio. In Duck under other audio, while any other app plays sound, the scene SHALL get 12 dB quieter over about 1 second, and SHALL come back to its own level over about 1 second after the other app stops. In Play alongside, the scene SHALL keep its own level.

#### Scenario: Music in another app
- **WHEN** Forest plays in Duck under other audio and the user starts music in another app
- **THEN** both play, and within about 2 seconds Forest gets quieter
- **WHEN** the user stops the music
- **THEN** within a few seconds Forest comes back to its own level

#### Scenario: Music in another app with Play alongside
- **WHEN** Forest plays in Play alongside and the user starts music in another app
- **THEN** both play, and Forest's level does not change

### Requirement: Other-audio choice on the Mac
The other-audio choice SHALL stay after the app quits and opens again. It SHALL apply to this Mac only and SHALL NOT sync to other devices, and Settings SHALL say so under the modes.

#### Scenario: Choice after a restart
- **WHEN** the user picks Play alongside, quits Tunerr and opens it again
- **THEN** Settings still shows Play alongside, with the line that the choice applies to this Mac only

### Requirement: Pause when the Mac sleeps
When the Mac goes to sleep, the scene SHALL pause, and the sleep timer SHALL pause with it. When the Mac wakes, the scene SHALL stay paused.

#### Scenario: Close the lid
- **WHEN** Rain storm plays with 20 minutes on the timer and the user closes the lid, then opens it
- **THEN** Rain storm is paused and the timer still shows 20 minutes

### Requirement: Output device changes
When the output device in use goes away, for example when the user unplugs headphones or AirPods disconnect, the scene SHALL pause. When the user picks another output device while the old one stays available, the scene SHALL continue on the new device.

#### Scenario: Unplug headphones
- **WHEN** Campfire plays on wired headphones and the user unplugs them
- **THEN** Campfire pauses and does not play from the speakers

#### Scenario: Switch output in Control Center
- **WHEN** Campfire plays on the built-in speakers and the user picks AirPods as the output
- **THEN** Campfire continues on the AirPods

### Requirement: Open at login
Settings SHALL offer Open at login, off by default. When it is on, Tunerr SHALL start at login with nothing playing and the menu closed.

#### Scenario: Log in
- **WHEN** Open at login is on and the user logs in
- **THEN** the Tunerr icon shows in the menu bar in the paused state and no sound plays

### Requirement: Settings window
Settings… in the menu bar icon's right-click menu and Command-Comma SHALL open a standard Settings window, with its panes in the toolbar and the open pane's name as its title, with three panes: General with Open at login and the other-audio mode, Credits with the same list and links as the Credits page of the app-settings spec, and About with the content of the About requirement of the app-settings spec and the line "Sounds from the Freesound community".

#### Scenario: Open Credits on the Mac
- **WHEN** the user opens Settings and picks Credits, then clicks a credit
- **THEN** the Freesound page of that sound opens in the browser

### Requirement: Quit
Quit Tunerr SHALL fade the scene out over about 1 second and then quit.

#### Scenario: Quit while playing
- **WHEN** Forest plays and the user picks Quit Tunerr from the menu bar icon's right-click menu
- **THEN** Forest fades out and the icon leaves the menu bar

### Requirement: Saving on the Mac
The Mac app SHALL save its own tuning per scene as the Automatic saving per scene requirement of the mixes spec describes, and SHALL keep the last scene and Purpose between launches. Nothing SHALL sync with the iPhone.

#### Scenario: Restart the app
- **WHEN** the user lowers the birds in Forest, quits Tunerr and opens it again
- **THEN** the menu card shows Forest, paused, and the birds are at the lowered setting
