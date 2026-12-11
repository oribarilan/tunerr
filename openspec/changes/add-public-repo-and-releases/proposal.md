# Proposal

## Why

The owner decided on 2026-12-03 to publish Tunerr: "Tuner will be a public repo that contains both the Mac source code, the core common source code, and the iOS source code, and the releases for the Mac app, and the publishing also for the iOS." Mac users get updates from the public repo's GitHub releases with "a very smooth update experience, just like there is in TinyCast". The iPhone app goes to TestFlight and the App Store.

On 2026-12-05 the owner asked to publish the Mac app on the Mac App Store too, next to the GitHub release. Apple does not accept apps that update themselves in the Mac App Store, so that build has no Sparkle.

One part of the tree cannot go public as it is: "the audio is not ours to publish as a source, so we need to handle the audio properly." The 128 Freesound recordings (113 CC0, 15 CC BY 3.0 or 4.0) are in the current history. The current history also holds local paths with the owner's user name and the private notes. So the public history gets one new commit from the current tree, and the recordings move to a second, private repo.

## What Changes

- Make a public repo with a fresh history from the current tree. The public repo is https://github.com/oribarilan/tunerr, which the owner made with one "Initial commit". The cut adds one commit on top of it, with no force push. It holds `Core/`, `iOS/`, `macOS/`, `TunerrUITests/`, `Resources/` without the recordings, `tools/`, `scripts/`, `openspec/`, `AGENTS.md`, and the two music prototype folders that `tools/music-render` reads. `research/` and `showcases/` go to the private repo. The open items of `backlog.md` become GitHub issues on the public repo, after the owner approves the draft, and `backlog.md` leaves the tree. The current private history stays untouched.
- Fill the private repo https://github.com/oribarilan/tunerr-private with the recorded audio of the nine scenes, the untracked prototypes with their raw Freesound downloads (source files only), and the private notes (`research/`, `showcases/`) under `notes/`. In the owner's public clone, a checkout of it in `.private/` and links keep the old paths working.
- Add a fetch script that copies the recordings into `Resources/Audio/` before a build and checks each file against a manifest with sizes and SHA-256 hashes. The recorded folders are ignored by git in the public repo.
- Let both apps build and run without the recordings. The nine recorded scenes are hidden in that case. A released build always holds all recordings.
- Add a pre-publish scan for secrets and personal data that checks each pushed commit from git objects, runs in the pre-push hook and in CI, and is backed by GitHub secret scanning and a required CI check. No push happens before the audio split and the scan pass and the owner approves.
- Add licensing files: the Mozilla Public License 2.0 for the code (MIT until 2026-12-11), CC0 1.0 for the rendered music in `AUDIO-LICENSE`, and the existing CREDITS for the recordings. Neither license covers the name Tunerr or the app icon, whose file is public.
- Add Sparkle 2 to the Mac app target only: "Check for Updates…" in the menu bar icon's right-click menu, update options in Settings General, gentle reminders that never steal focus or stop the sound, and a signed appcast from the public repo's GitHub releases.
- Add a Mac release script: version bump per AGENTS.md, archive, Developer ID export, notarization and stapling, a disk image, a verify step that proves the app can update, the Sparkle signature, the appcast, and a draft GitHub release. Each outward step stops for the owner's explicit approval.
- Add a Mac App Store build: a second Mac target, `TunerrMacAppStore`, that is the same app without Sparkle, with the review keys and a privacy manifest. Add a Mac App Store release script that archives it, checks that it holds no Sparkle part, and uploads it to App Store Connect only with its approval flag. One Mac version and build number ship on both channels.
- Add an iPhone release script: version bump, archive, export and upload to App Store Connect, with the same stop before the upload.
- Add a GitHub Actions workflow that lints, tests, builds the Mac app with the updater compiled in, and runs the scan, without the recordings and without secrets.
- List the owner's one-time account steps as one task, in a form that the `wizard` skill can turn into a guided script.

Out of scope for this change:

- Delta updates, beta channels, phased rollout and critical updates in Sparkle.
- A website, a landing page or a support page for Tunerr.
- Automated TestFlight group management, App Store screenshots, the App Store description and App Review answers. The owner does these in App Store Connect.
- Hosting the recordings anywhere public, and downloading audio at runtime. The project rule "Ship all audio in the app bundle" stays.
- Rewriting the current private history. It stays as it is.
- Implementation of anything in this change. This change only plans.

## Capabilities

### New Capabilities

- `source-repository`: what the public repo holds, its licenses, the fresh history, the pre-publish scan, and how a clone without the recordings builds and tests.
- `recorded-audio`: the recorded audio in the private repo, the manifest, the fetch script, and what the apps show when the recordings are missing.
- `mac-updates`: the in-app updater of the Mac app: update checks, the update menu item, the Settings options, gentle reminders, installation, and update security.
- `app-releases`: the release scripts for the Mac app and the iPhone app, their approval stops, versions, build numbers and tags.

### Modified Capabilities

None. The capabilities of the earlier changes are not archived yet. This change refers to them where it adds to their behavior, for example the right-click menu and the Settings window of `add-mac-menu-bar-app`.

## Impact

- `project.yml`: the Sparkle package (exact version 2.10.1) for the `TunerrMac` target only, a Mac entitlements file, the Sparkle Info.plist keys, the hardened runtime in Release, an optional local signing file that holds the team id outside git, and the iOS export-compliance key.
- `macOS/`: an updater controller, the update menu item, the update rows in Settings General, the gentle reminder, and the Sparkle license in Credits.
- `Core/Sources/Common`: the scene catalog hides a recorded scene whose audio folder is missing.
- `Core/Tests`: tests that read the recordings skip with a clear note when the recordings are missing.
- `project.yml`: the `TunerrMacAppStore` target and scheme, which share the Mac settings and version of `TunerrMac` and link no Sparkle.
- `macOS/AppStore/`: the App Store entitlements, the App Store signing config file, and the generated, ignored `Info.plist` of the App Store target. `macOS/PrivacyInfo.xcprivacy` goes into both Mac builds.
- `scripts/`: `public-paths.txt`, `check-public.sh`, `fetch-recordings.py`, `recordings.json`, `link-private.sh`, `make-public-tree.sh`, `release-mac.sh`, `release-mac-appstore.sh`, `check-mac-appstore-app.sh`, `release-lib.sh` (shared by the two Mac release scripts), `release-ios.sh`, and a fixed `credits.py`.
- `.gitignore`, `.githooks/pre-push`, `AGENTS.md` with a section about the private repo, a new `CONTRIBUTING.md` with the same section and the contributor basics, a new `README.md`, `LICENSE`, `AUDIO-LICENSE`, and `.github/workflows/`.
- New outside systems: the public GitHub repo (made by the owner on 2026-12-03), the private repo `tunerr-private` (made by the owner on 2026-12-03), a Developer ID Application certificate, a notary keychain profile, a Sparkle EdDSA key in the owner's login keychain, and the App Store Connect app record with an iOS and a macOS platform (one bundle id, so one record for both apps).
- Depends on `add-mac-menu-bar-app` for the right-click menu and the Settings window (branch `mac`). Apply the Mac updater tasks after that branch merges into `v1`.
