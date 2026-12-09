# Spec Delta

## Purpose

Defines how the Mac app finds, shows and installs a new version from the public repository's GitHub releases, so that an update is quiet, never stops the sound without the user's choice, and installs only a signed build from the owner.

## ADDED Requirements

### Requirement: Update source
The Mac app SHALL read its update feed from the newest published GitHub release of https://github.com/oribarilan/tunerr, and SHALL download each update from the assets of its GitHub release. A draft release SHALL NOT reach the app.

#### Scenario: Draft release
- **WHEN** the owner drafts the release of Mac version 1.1.0 and does not publish it
- **THEN** a check for updates in Mac version 1.0.0 finds no update

#### Scenario: Published release
- **WHEN** the owner publishes the release of Mac version 1.1.0
- **THEN** the next check in Mac version 1.0.0 finds version 1.1.0

### Requirement: Signed updates only
The app SHALL install an update only when the update archive has a valid EdDSA signature from the owner's key. The app in the archive SHALL have a valid Developer ID signature and notarization. The app SHALL reject an update feed that has no valid signature.

#### Scenario: Changed archive
- **WHEN** a person replaces the disk image of a release with a different file
- **THEN** the app refuses the update and keeps the installed version

#### Scenario: Unsigned feed
- **WHEN** the feed has no valid signature
- **THEN** the app shows no update and keeps the installed version

### Requirement: No other network use
The Mac app SHALL use the network only to check for updates and to download them. The update check SHALL send no system profile and no data about the user.

#### Scenario: Update check content
- **WHEN** the app checks for updates
- **THEN** the request asks for the feed only and holds no system profile

### Requirement: Check for Updates menu item
The menu bar icon's right-click menu SHALL show "Check for Updates…" between About Tunerr and the separator above Quit Tunerr. The item SHALL start a check and SHALL show the result in the standard update window, also when no update is available. The item SHALL be disabled while a check runs.

#### Scenario: Check with no update
- **WHEN** the user picks Check for Updates… and the installed version is the newest
- **THEN** the update window states that Tunerr is up to date

#### Scenario: Order of the right-click menu
- **WHEN** the user right-clicks the menu bar icon
- **THEN** the menu shows Settings…, About Tunerr, Check for Updates…, a separator and Quit Tunerr, in this order

### Requirement: Automatic checks by default
The app SHALL check for updates automatically once a day, and SHALL NOT ask for permission first. A switch in Settings General SHALL turn automatic checks off.

#### Scenario: First launch
- **WHEN** the user opens Tunerr for the first time
- **THEN** no permission question about updates shows, and the app checks for updates once a day

### Requirement: Update options in Settings
Settings General SHALL show two toggles: "Check for updates automatically" and "Download and install updates automatically". It SHALL show a "Check Now" button with the date of the last check. The second toggle SHALL be disabled while the first is off. Automatic download SHALL be off by default.

#### Scenario: Turn off automatic checks
- **WHEN** the user turns off "Check for updates automatically"
- **THEN** "Download and install updates automatically" shows as disabled, and the app does no scheduled check

### Requirement: Gentle reminder
When a scheduled check finds an update, the app SHALL NOT show a window, a Dock icon or a notification. The app SHALL NOT take focus from another app. The right-click menu SHALL show "Update to Tunerr <version>…" in place of "Check for Updates…". The Tunerr menu SHALL show one line that names the new version, with an Update button.

#### Scenario: Update found while the user works
- **WHEN** a scheduled check finds Mac version 1.1.0 while the user types in another app
- **THEN** no window opens and the other app keeps focus
- **AND** the right-click menu shows "Update to Tunerr 1.1.0…"

#### Scenario: User opens the reminder
- **WHEN** the user clicks Update in the Tunerr menu
- **THEN** the standard update window shows version 1.1.0 with its release notes and an Install button

### Requirement: Reminder ends with the update session
The update line in the Tunerr menu and the changed right-click item SHALL go away at the end of the update session. The session ends when the user installs the update, skips the version or closes the update window.

#### Scenario: Skip this version
- **WHEN** the user picks Skip This Version in the update window for version 1.1.0
- **THEN** the right-click menu shows "Check for Updates…" again and the Tunerr menu shows no update line

### Requirement: Sound continues during an update
A check, a download and an update window SHALL NOT pause, stop or change the playing Scene. Only the relaunch of an installation SHALL stop the sound.

#### Scenario: Download while playing
- **WHEN** Forest plays and the app downloads an update
- **THEN** Forest keeps playing with no change

### Requirement: Fade before relaunch
When the user installs an update and a Scene plays, the app SHALL fade the Scene out over about 1 second. The app SHALL save the tuning before the relaunch. After the relaunch, the app SHALL play the same Scene again with the same Purpose and Mix.

#### Scenario: Install while playing
- **WHEN** Rain storm plays in Focus and the user picks Install and Relaunch
- **THEN** Rain storm fades out, the app relaunches, and Rain storm plays again in Focus

#### Scenario: Install while paused
- **WHEN** no Scene plays and the user picks Install and Relaunch
- **THEN** the app relaunches with the last Scene paused, as after a normal launch

### Requirement: Automatic installation at a quiet time
When automatic download and install is on, the app SHALL install a downloaded update when the user quits Tunerr. It SHALL also install it after 15 minutes with no Scene playing and the Tunerr menu closed. The app SHALL NOT install while a Scene plays or while the Tunerr menu is open.

#### Scenario: Quiet Mac
- **WHEN** an update is downloaded, no Scene plays and the menu stays closed for 15 minutes
- **THEN** the app installs the update and relaunches with the last Scene paused

#### Scenario: Sound playing
- **WHEN** an update is downloaded and Ocean beach plays for two hours
- **THEN** the app does not install the update during those two hours

### Requirement: No updates in unofficial builds
A Debug build, and a Release build without the owner's local signing file, SHALL NOT check for updates or install an update. Such a build SHALL NOT show the update menu item or the update options in Settings. A build from a clone SHALL NOT replace itself with the owner's release.

#### Scenario: Stranger's Debug build
- **WHEN** a person builds the Mac app from a clone in Debug and runs it for a week
- **THEN** the app makes no update check and the right-click menu shows no update item

#### Scenario: Stranger's Release build
- **WHEN** a person without the local signing file builds the Mac app in Release
- **THEN** the app has no updater

### Requirement: Updater only in the Mac app
The update framework SHALL be part of the Mac app target only. The core package and the iPhone app SHALL NOT link it.

#### Scenario: iPhone build
- **WHEN** a person builds the iPhone app
- **THEN** the iPhone app bundle holds no update framework

### Requirement: No updater in the Mac App Store build
The Mac App Store build SHALL NOT hold or link the update framework, and SHALL NOT check for updates. It SHALL NOT show the update menu item or the update options in Settings. The App Store updates it.

#### Scenario: App Store build
- **WHEN** a person runs Tunerr from the Mac App Store
- **THEN** the right-click menu shows no update item, Settings General shows no update options, and the app bundle holds no update framework
