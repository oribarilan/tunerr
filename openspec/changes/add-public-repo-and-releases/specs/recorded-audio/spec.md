# Spec Delta

## Purpose

Defines where the Freesound recordings of the recorded scenes live and how a builder with access copies them into the app's resources before a build. Also defines what the apps show when the recordings are missing.

## ADDED Requirements

### Requirement: Recordings in the private repository
The recordings of the nine recorded scenes (forest, rain, tent, night, campfire, ocean, cafe, library, train) SHALL live in the private repository `tunerr-private` in plain git. It SHALL hold each scene's audio folder as the app bundles it, with its `manifest.json`, and each scene's Freesound source list.

#### Scenario: Layout of the private repository
- **WHEN** a builder with access clones the private repository
- **THEN** the clone holds `Audio/<scene>/` with the clips and `manifest.json` for each of the nine scenes, and `prototypes/scenes/<scene>/raw/meta.json` for each scene

### Requirement: Recordings manifest
The public repository SHALL hold a recordings manifest. The manifest SHALL name the private repository and the commit to fetch. It SHALL give the path, the size in bytes and the SHA-256 hash of each recorded file.

#### Scenario: Manifest entry
- **WHEN** a person reads the entry for `Audio/forest/714265.mp3` in the manifest
- **THEN** the entry gives the file's size in bytes and its SHA-256 hash

### Requirement: Git ignores the recordings
The public repository's `.gitignore` SHALL ignore the folders of the nine recorded scenes in `Resources/Audio/` and the local checkout of the private repository. It SHALL NOT ignore the six music folders.

#### Scenario: Fetched files stay untracked
- **WHEN** the builder fetches the recordings and runs `git status`
- **THEN** git shows no file of a recorded scene and no file of the private checkout

### Requirement: Fetch the recordings
A fetch script SHALL copy the recordings from the manifest's commit of the private repository into `Resources/Audio/<scene>/`, and SHALL NOT change the working tree of the private checkout. The script SHALL check each file against the size and the hash in the manifest. It SHALL replace a file that does not agree, and SHALL remove a file in a recorded folder that the manifest does not name.

#### Scenario: First fetch
- **WHEN** a builder with access runs the fetch script in a fresh clone
- **THEN** the nine recorded folders hold exactly the files that the manifest names, each with the manifest's size and hash

#### Scenario: Damaged file
- **WHEN** one clip is shorter than its manifest size and the builder runs the fetch script
- **THEN** the script replaces the clip and reports the replaced file

### Requirement: Fetch is idempotent
A second run of the fetch script with no change SHALL change no file and SHALL report that all recordings agree with the manifest.

#### Scenario: Second run
- **WHEN** the builder runs the fetch script two times
- **THEN** the second run copies no file and reports that all recordings agree with the manifest

### Requirement: Check mode
The fetch script SHALL have a check mode that reads no network and changes no file. The check mode SHALL exit with a failure when a recorded file is missing or is not in the manifest. It SHALL also fail when the size or the hash of a file is different.

#### Scenario: Release check
- **WHEN** a release script runs the fetch script in check mode and one clip is missing
- **THEN** the check names the missing clip and exits with a failure

### Requirement: Clear error without access
When the builder cannot read the private repository, the fetch script SHALL stop with an exit code that differs from other failures. It SHALL NOT wait for a password prompt. Its message SHALL state that the recordings are private, that the apps still build without them, and that the nine recorded scenes are then hidden.

#### Scenario: Stranger runs the fetch script
- **WHEN** a person without access and without stored git credentials runs the fetch script
- **THEN** the script stops with the no-access exit code and the message about the hidden scenes
- **AND** the script changes no file in `Resources/Audio/`

### Requirement: Hide scenes without their recordings
A recorded scene is a scene whose kind is not music or noise. The apps SHALL hide each recorded scene whose audio folder is missing from the app bundle. A hidden scene SHALL NOT show on Home, in All scenes, in the Mac menu, in a restored Mix or among the saved Mixes. The music scenes and Noise SHALL show as usual.

#### Scenario: App built without the recordings
- **WHEN** a person builds the iPhone app without the recordings and opens it
- **THEN** Home and All scenes show the six music scenes and Noise, and show no recorded scene

#### Scenario: Last scene is hidden
- **WHEN** the last scene was Forest and the app launches without the Forest folder
- **THEN** the app opens with no scene, as on a first launch

### Requirement: Build warning without the recordings
A normal build without all recordings SHALL show one build warning that names the fetch script and states that the recorded scenes are hidden. It SHALL NOT fail for this reason. An archive build without all recordings SHALL fail with the same message.

#### Scenario: Xcode build without the recordings
- **WHEN** a person builds the Mac app without the recordings
- **THEN** the build succeeds and shows one warning that names the fetch script

#### Scenario: Archive without the recordings
- **WHEN** a person archives the iPhone app without the recordings
- **THEN** the archive fails and names the fetch script

### Requirement: One private checkout for all worktrees
The scripts SHALL find the private checkout and the local settings files in the main checkout, also when they run in a linked worktree. A worktree SHALL NOT need its own clone of the private repository.

#### Scenario: Fetch in a worktree
- **WHEN** the owner runs the fetch script in a linked worktree
- **THEN** the script reads the recordings from the main checkout's private checkout and copies them into the worktree's `Resources/Audio/`

### Requirement: Releases bundle all audio
A release build of either app SHALL hold every recorded file and every music file. A release script SHALL stop before the archive when the fetch script's check mode fails.

#### Scenario: Release without the recordings
- **WHEN** the owner runs the Mac release script and the recordings are missing
- **THEN** the script stops before the archive and names the fetch script

### Requirement: Credits from the private checkout
The credits script SHALL read the Freesound source lists from the local checkout of the private repository and SHALL write `CREDITS` and `Resources/credits.json` in the public repository. It SHALL skip the music scenes and Noise, and SHALL refuse to write when the fetch script's check mode fails.

#### Scenario: Credits after a new clip
- **WHEN** the owner adds a clip to the private repository and runs the credits script
- **THEN** `CREDITS` and `Resources/credits.json` list the clip under its recording
