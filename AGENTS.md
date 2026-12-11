# Tunerr

Tunerr is an ambient soundscape app for iPhone and Mac. On the Mac it is a menu bar app. The specs are in `openspec/`. The project context and the domain terms are in `openspec/config.yaml`.

## Layout

- `Core/` is a local Swift package. It holds all code that both apps use, in four targets:
  - `Conductor` holds the scene logic. It does not import AVFoundation.
  - `Renderer` plays the conductor's commands through AVAudioEngine.
  - `PlayerLayout` holds the player screen's logic and layout without UI: when the controls rest, when a drag opens or closes Tune, and where each control sits.
  - `Common` holds the scene loading, the player and the SwiftUI views. It is the library that the apps import.
- `iOS/` holds the iPhone app target `Tunerr`. It holds the app entry and the UIKit-only parts, such as the touch watcher.
- `macOS/` holds the Mac app targets `TunerrMac` and `TunerrMacAppStore`. It holds the app entry and the window. `TunerrMac` is the Developer ID build with the Sparkle updater. `TunerrMacAppStore` is the Mac App Store build. It is the same app without Sparkle. Its own files are in `macOS/AppStore/`.
- `Resources/` holds `Audio/` and `Scenes/`. Both apps bundle them as folder references.
- Put a view in the `Common` target when both apps show it. Use `#if os(iOS)` in `Core/` only for one SwiftUI call that is different on each platform. Put larger platform code in the app target.
- `TunerrUITests/` holds the UI tests of the iPhone app. They run on the simulator.
- `TunerrMacTests/` holds the tests of the Mac app. They run in the Mac app and open its real menu panel.
- `project.yml` makes the Xcode project with XcodeGen. Do not commit the generated `Tunerr.xcodeproj`.
- `tools/` holds tools that run outside the apps. `tools/music-render/` renders the voices of the music prototypes to the audio files in `Resources/Audio/`.
- `scripts/` holds the scripts for the recordings, the pre-publish scan, the credits, the links into `.private/`, the public cut, the Swift check and the CI jobs. Their tests are in `scripts/tests/`. To run the tests, run `python3 -I -m unittest discover scripts/tests`.
- `Config/` holds `Signing.xcconfig`, the signing defaults of both apps, and `release.env`, the values that the release scripts read. None of these values is a secret.
- `.github/workflows/ci.yml` holds the CI. Its jobs run `scripts/ci-build-test.sh` and `scripts/ci-public-scan.sh`. `.github/workflows/rule-guard.yml` runs `scripts/ci-rule-files.sh` from the base branch for each pull request.
- `.github/ISSUE_TEMPLATE/` holds the bug form and the idea form. `.github/readme/` holds the images that only the README shows.
- `README.md` is the product page for people: what Tunerr does, where to get it, feedback and the licenses. `CONTRIBUTING.md` holds the build for people, the private repository and the release overview. Do not put build commands in `README.md`. Tunerr takes no pull requests.
- `prototypes/music/` and `prototypes/techno/` hold the music prototypes that `tools/music-render/` reads. The other prototypes, `research/` and `showcases/` are in the private repository. See "Private repository".
- All prototypes and showcases are reference material. Do not copy their code into the app.

## Build and test

- In a new clone or worktree, fetch the recordings before the first build: `python3 -I scripts/fetch-recordings.py`. Without access to the private repository, skip this step. See "Private repository".
- To test the shared code, run `swift test` in `Core/`.
- For a quick run of these tests, run `swift test --skip tenMinutes` in `Core/`. This skips the three 10-minute noise renders (tag `long`). Before you push, run the full `swift test`. The full run includes these renders.
- To make the Xcode project, run `xcodegen generate`.
- To build the iPhone app, run `xcodebuild -scheme Tunerr -destination 'platform=iOS Simulator,name=iPhone 18 Pro' build`.
- To build the Mac app, run `xcodebuild -scheme TunerrMac -destination 'platform=macOS' build`.
- To build the Mac App Store app, run `xcodebuild -scheme TunerrMacAppStore -destination 'platform=macOS' build`. To check that an App Store build holds no Sparkle part, run `scripts/check-mac-appstore-app.sh <Tunerr.app>` on a signed build.
- To run the UI tests, run `xcodebuild test -scheme Tunerr -destination 'platform=iOS Simulator,name=iPhone 18 Pro'`.
- To run the Mac tests, run `xcodebuild test -scheme TunerrMac -destination 'platform=macOS'`. The display must be on and unlocked, because the tests show the menu panel.

## Versions

The iPhone app, the Mac app and the core each have their own version. Each version has the form MAJOR.MINOR.PATCH.

- The iPhone app version is `MARKETING_VERSION` in the `Tunerr` target of `project.yml`. Its build number is `CURRENT_PROJECT_VERSION` in the same target.
- The Mac app version and build number are the same two settings in the `TunerrMac` target. The `TunerrMacAppStore` target takes both from `TunerrMac`. Do not set them in `TunerrMacAppStore`. One Mac version and build number ship on both channels, GitHub and the Mac App Store.
- The core version is `CoreVersion.current` in `Core/Sources/Common/CoreVersion.swift`. It is the version of the `Core/` package.
- When you prepare a release of one app, change the version of that app only. Increase its build number for each upload.
- When a release includes changes in `Core/`, also change the core version.
- Do not change a version for work that is not part of a release.
- Use these tag names when the owner asks for a tag: `ios/<version>`, `macos/<version>` and `core/<version>`.

## Format and lint

Format and lint all Swift code in `iOS/`, `macOS/`, `Core/`, `TunerrUITests/` and `TunerrMacTests/` with swift-format. The configuration is in `.swift-format`. Do not change it to make a finding go away.

- To format, run `swift format -i -r -p iOS macOS Core/Sources Core/Tests Core/Package.swift TunerrUITests TunerrMacTests`.
- To lint, run `swift format lint --strict -r -p iOS macOS Core/Sources Core/Tests Core/Package.swift TunerrUITests TunerrMacTests`. The lint must show no findings. Fix each finding that the formatter does not fix.

Keep each Swift file at 700 lines or less. Give each file and each type one responsibility. When a type gets too large, move its parts into extensions in separate files, as `SceneConductor` does (`SceneConductor+Sections.swift`, `SceneConductor+Reactions.swift`, `SceneConductor+Purpose.swift`).

The pre-push hook (`.githooks/pre-push`) runs `scripts/check-swift.sh` (the lint and the 700-line check, as in CI) and the pre-publish scan. After you clone the repository, turn on the hook with `git config core.hooksPath .githooks`. Do not push with `--no-verify`. If the hook stops a push, fix the problem and push again.

## Pre-publish scan

This repository is public. `scripts/check-public.sh` checks each pushed commit from git objects. It finds secrets, emails, the team id, home folder paths, temporary folder paths, recordings and paths that `scripts/public-paths.txt` does not allow.

- To check one file before you commit it, run `scripts/check-public.sh --path <file>`.
- Never write a scratchpad path, a home folder path or a screenshot path into a file. Report such paths in the session.
- To make a new top-level path public, add it to `scripts/public-paths.txt` on purpose. The scan fails on each tracked path that the list does not allow.
- Do not change `scripts/public-paths.txt`, `scripts/check-public.allow` or `.gitleaks.toml` to make a finding go away. Fix the finding.
- CI flags each change to the files that `scripts/ci-rule-files.sh` lists. These are the scan's rules and code, `scripts/check-swift.sh`, the CI scripts, `.githooks/` and `.github/`. For a pull request by anyone but the owner, the checks public-scan and rule-files fail.
- CI runs the scan checks that need no local data on each push and each pull request. Each week it also scans the full history.
- GitHub turns off a scheduled workflow after 60 days without activity in the repository. To turn the weekly scan on again, the owner opens the CI workflow in the Actions tab and selects "Enable workflow".
- CI uses gitleaks 8.30.1. Use the same version on this Mac, so that the local scan and CI find the same things.

## Private repository

The private repository `oribarilan/tunerr-private` holds these files:

- `Audio/`: the Freesound recordings of the nine recorded scenes, as the apps bundle them.
- `prototypes/`: the raw Freesound sources and all prototypes other than `prototypes/music/` and `prototypes/techno/`.
- `notes/`: the maintainer's notes, `research/` and `showcases/`.

The repository is private for these reasons:

- The recordings are the work of other people under CC0 and CC BY. The project does not publish them as source, also where the license allows it. `CREDITS` lists each recording with its author, its license and its source.
- The notes and the prototypes are not part of the product.

Without access to the private repository, a contributor sees this result:

- Both apps build. Each build shows one warning that names the fetch script.
- The apps hide the nine recorded scenes. The six music scenes and Noise work.
- A test of one recorded scene skips. Its note names the fetch script.
- A test over all scenes runs for the six music scenes and Noise only.
- The UI tests need the recordings. CI does not run them.

A maintainer with access fetches the recordings with `python3 -I scripts/fetch-recordings.py`:

- The script copies the recordings of the commit that `scripts/recordings.json` pins into `Resources/Audio/`. It compares the size and the SHA-256 of each file with the manifest, and copies only the files that are missing or different.
- To check the recordings with no network and no change, run `python3 -I scripts/fetch-recordings.py --check`.
- The script uses the checkout in `.private/` of the main checkout, or the folder in `TUNERR_PRIVATE_DIR` when it is set. When the checkout is missing, the script clones it.
- Without access, the script stops with exit code 3 and does not ask for a password.
- `Resources/Audio/` holds copies, not links, because the app bundle needs real files.

No repository holds a secret, and the private repository is no exception. The Developer ID certificate, the Sparkle private key and the notary credentials stay in the owner's login keychain. The team id stays in `Config/Signing.local.xcconfig`, which git ignores.

## Main checkout and worktrees

- The main checkout is the first entry of `git worktree list --porcelain`. These ignored files exist only in the main checkout: `.private/`, `Config/Signing.local.xcconfig` and `Config/private-patterns.local`.
- In a linked worktree, the scripts read these files from the main checkout. Do not copy them into a worktree.
- The recordings are ignored files too. A new worktree does not have them. Run the fetch script in the worktree before you build or test.
- A linked worktree has no local signing file, because `Config/Signing.xcconfig` includes the local file only from its own folder. There, the Mac app and the iPhone simulator build sign to run locally. An iPhone build for a device needs `DEVELOPMENT_TEAM`, so it fails in a linked worktree. Run the release scripts only in the main checkout.
- In the owner's main checkout, `scripts/link-private.sh` makes relative links into `.private/`: `research`, `showcases`, `prototypes/README.md` and each private prototype folder. git ignores the links. The script never replaces a real file or folder.
- An edit through a link changes the private checkout. Commit and push it from `.private/`. Push only after the owner approves that push. The pre-push hook prints a reminder when `.private/` has uncommitted or unpushed changes.

## Signing

- `Config/Signing.xcconfig` sets the signing defaults of both apps: local signing, no team, and the bundle id prefix `TUNERR_BUNDLE_ID_PREFIX = app.tunerr`.
- An iPhone build for a device cannot sign to run locally. It signs automatically with `Apple Development` and needs `DEVELOPMENT_TEAM` from the local file.
- It includes `Config/Signing.local.xcconfig` when that file exists. git ignores the file. The owner's file holds the team id and the Release signing lines of the Mac app. A contributor's file can set `DEVELOPMENT_TEAM` and another `TUNERR_BUNDLE_ID_PREFIX`.
- Do not set `DEVELOPMENT_TEAM`, `PRODUCT_BUNDLE_IDENTIFIER` or a `CODE_SIGN_*` setting other than `CODE_SIGN_ENTITLEMENTS` in the app targets of `project.yml`. A target setting overrides the xcconfig. The two Mac targets set `CODE_SIGN_ENTITLEMENTS` only.
- `macOS/AppStore/Signing.xcconfig` is the config file of `TunerrMacAppStore`. It includes `Config/Signing.xcconfig` and replaces the Mac Release lines of the local file: no `TUNERR_UPDATES`, and automatic signing.
- Never write the team id in a tracked file.

## GitHub and releases

- Do not edit files in the GitHub web editor. A web edit skips the local hook.
- GitHub releases exist only for the Mac app. The Mac app reads its update feed from the newest release, so a release of anything else breaks the Mac updates.
- Release each app only with its release script: `scripts/release-mac.sh` for the Mac app on GitHub, `scripts/release-mac-appstore.sh` for the Mac app on the Mac App Store, and `scripts/release-ios.sh` for the iPhone app (added by a later change). Each step that sends data to GitHub or Apple needs its approval flag. Give a flag only after the owner approves that step in the session.
- `scripts/submit-appstore.py` submits an uploaded build for App Store review through the App Store Connect API. `scripts/release-mac-appstore.sh --approve submit` runs it. It reads the key id and the issuer id from `Config/appstore-api.local` in the main checkout, which git ignores. The `.p8` key stays in `$HOME/.appstoreconnect/private_keys/`. Never put the key, its contents or a token in the repository, in a GitHub secret or in a log.

## Side items

A side item is a problem or an idea outside your task.

- File a side item as a GitHub issue on `oribarilan/tunerr`. Do not write it into a backlog file.
- Create an issue only when the owner asks for it. Otherwise, write the issue text in your report.
- Write the title as one line in plain words, for example "Thunder tails end too early in Rain storm".
- Write the body in a few sentences: what is wrong or wanted, and why.
- Do not use internal ledger words, personal details or the team id in an issue.
- Use only these labels:
  - `bug`: something works wrong.
  - `scene`: the sounds, art or behavior of a scene.
  - `mac`: the Mac app only.
  - `ios`: the iPhone app only.
  - `audio`: the engine, mixing, loops or levels.
  - `tooling`: scripts, build, release and CI.
  - `test-flake`: a test that fails without a code change.
