# Contributing

Tunerr is made by one person. Here's how to help in a way that fits.

## Report a bug

[Open a bug report](../../issues/new?template=bug.yml). Say what you did, what you expected, and what happened instead. Include whether it's the Mac or the iPhone app, your Mac or iPhone model, your macOS or iOS version, and the Tunerr version from About in Settings. The Scene's name and a screenshot or screen recording help a lot.

## Suggest an idea

[Open an idea](../../issues/new?template=idea.yml). Start with the problem you have, not only the feature you'd like. Tunerr aims to stay small and calm, so the best ideas make it easier to use or add as little as possible. Some good ideas won't fit, and that's okay.

## Pull requests

Tunerr doesn't take pull requests. Writing every line myself keeps the app small and consistent, and keeps review from eating the time I have for it. You're welcome to fork it under the [licenses](#licenses), with your own name and icon.

## Build your own copy

You need a Mac with macOS 27, Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen). The Xcode project is generated from `project.yml` and isn't checked in.

```sh
brew install xcodegen
xcodegen generate
open Tunerr.xcodeproj
```

Run the `TunerrMac` scheme for the Mac app and `Tunerr` for the iPhone app. Out of the box, both are signed to run only on your own Mac or simulator. To run on your own iPhone, create `Config/Signing.local.xcconfig`, which git ignores, with your team and your own bundle id prefix:

```
DEVELOPMENT_TEAM = <your team id>
TUNERR_BUNDLE_ID_PREFIX = com.example
```

Both apps then get the bundle id `com.example.Tunerr`. Don't set signing or the bundle id in `project.yml`, because target settings there override the xcconfig.

Run the core tests (the scene logic, the audio engine and the player layout) on your Mac:

```sh
cd Core
swift test --skip tenMinutes
```

`--skip tenMinutes` leaves out three renders of ten minutes of noise each. The full `swift test` includes them.

[AGENTS.md](AGENTS.md) lists every command, including the UI tests and the Mac tests.

### Why some Scenes are missing

Nine Scenes play field recordings from [Freesound](https://freesound.org): Forest, Rain storm, Rain on a tent, Night meadow, Campfire, Ocean beach, Cafe, Library and Train ride. Other people made those recordings and shared them under CC0 and CC BY. Even where the license would allow it, Tunerr doesn't republish them as source. The released apps include them, and [CREDITS](CREDITS) names every recording, its author and its license.

They live in a private companion repository, `tunerr-private`, together with the raw Freesound sources, the prototypes other than `prototypes/music/` and `prototypes/techno/`, and my notes. The notes and the experiments aren't part of the product, so they stay out of the public tree.

Without the recordings, your copy still works:

- Both apps build. Each build prints one warning that the recordings are missing and names the fetch script.
- The apps hide the nine recorded Scenes. The six music Scenes (Lo-fi, Lounge, Techno, Jam, Kalimba and Drift) and Noise work as usual.
- A core test that needs one recorded Scene skips with a note. A test that loops over all Scenes runs for the music Scenes and Noise.
- The UI tests open recorded Scenes, so they need the recordings. CI doesn't run them.

With access, fetch the recordings once in each clone:

```sh
python3 -I scripts/fetch-recordings.py
```

It copies the recordings from the commit that `scripts/recordings.json` pins, and checks each file's size and SHA-256 against it. `--check` compares without the network and changes nothing. Without access, it stops with exit code 3 and never asks for a password.

No repository holds a secret, the private one included. The signing certificate, the update signing key and the notary credentials stay in my keychain, and the team id lives in the local signing file.

### Code style

The code is formatted and linted with swift-format, which comes with Xcode. Its settings are in `.swift-format`: the defaults, with 4-space indents and 120-character lines.

```sh
swift format -i -r -p iOS macOS Core/Sources Core/Tests Core/Package.swift TunerrUITests TunerrMacTests
swift format lint --strict -r -p iOS macOS Core/Sources Core/Tests Core/Package.swift TunerrUITests TunerrMacTests
```

The lint must show no findings. Fix what the formatter leaves by hand rather than changing `.swift-format`.

Keep each Swift file at 700 lines or less, and give each file and each type one job. When a type grows, split it into extensions in their own files, the way `SceneConductor` is split in `Core/Sources/Conductor/`.

A pre-push hook runs the lint, the 700-line check and the pre-publish scan. Turn it on once after cloning:

```sh
git config core.hooksPath .githooks
```

### The pre-publish scan

The repository is public, so `scripts/check-public.sh` checks each pushed commit for secrets, emails, home folder paths, recordings and paths that `scripts/public-paths.txt` doesn't allow. The hook runs it, and CI runs it again on every push and once a week on the whole history. To check one file before you commit it:

```sh
scripts/check-public.sh --path README.md
```

In a fork, the hook skips the checks that need my local files and says which ones it skipped.

## Releasing

Only the Mac app has releases so far. Each channel has its own script, and each step that sends something to Apple or GitHub runs only with its own `--approve` flag. Without the flag, the script prints the command and stops.

- `scripts/release-mac.sh <version>` builds, signs, notarizes and staples the Mac app, tags `macos/<version>`, and creates a draft GitHub release with the disk image and the update feed that Sparkle reads. The flags are `--approve notarize`, `--approve tag` and `--approve release`.
- `scripts/release-mac-appstore.sh <version>` archives the same version without Sparkle, uploads it to App Store Connect and submits it for review, with `--approve provisioning`, `--approve upload` and `--approve submit`. The submit step uses the App Store Connect API through `scripts/submit-appstore.py`, with the owner's API key. `Config/appstore-api.local` in the main checkout names the key id and the issuer id, and git ignores it. The owner releases the approved version by hand.

Both read the release notes from `ReleaseNotes/macos/<version>.md`, and both take `--core-version <x.y.z>` when the release changes `Core/`. [AGENTS.md](AGENTS.md) explains how the three versions (iPhone, Mac and core) move.

GitHub releases exist only for the Mac app, because the Mac app reads its update feed from the newest release.

## How the project is laid out

- `macOS/` is the Mac menu bar app, `iOS/` the iPhone app, and `TunerrMacTests/` and `TunerrUITests/` their tests.
- `Core/` is a Swift package with the code both apps share: `Conductor` (the scene logic), `Renderer` (the audio engine), `PlayerLayout` (the player screen's logic) and `Common` (scene loading, the player and the shared views). Most of the tests are here.
- `Resources/` holds the Scenes and their audio.
- `openspec/` holds a spec for every behavior and the history of each change. `openspec/config.yaml` defines the words the app uses, such as Scene and Purpose.
- `AGENTS.md` lists the rules the code follows, written for coding agents and useful for people too.
- `docs/` is the website, a single page that GitHub Pages serves from main.
- `tools/music-render/` renders the music Scenes from `prototypes/music/` and `prototypes/techno/`.
- `scripts/` holds the release, recordings, credits and scan scripts, with their tests in `scripts/tests/`.

## Licenses

- The code and everything else in the repository, except the rendered music and the app icon: the Mozilla Public License 2.0, in [LICENSE](LICENSE).
- The rendered music in the six music folders of `Resources/Audio/`: CC0 1.0, in [AUDIO-LICENSE](AUDIO-LICENSE).
- The recordings: each keeps its own license, listed in [CREDITS](CREDITS).
- Sparkle, in the Mac app from GitHub: its own license, in [THIRD-PARTY-NOTICES](THIRD-PARTY-NOTICES).
- The name Tunerr and the app icon are covered by none of these. See [NOTICE](NOTICE).
