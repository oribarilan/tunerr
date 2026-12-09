# Contributing to Tunerr

Thanks for looking. This guide covers how to build and test Tunerr, what you get without the private recordings, and how to propose a change.

## Build and test

The commands live in one place, the "Build and test" section of [AGENTS.md](AGENTS.md), so they stay current. In short: install XcodeGen, run `xcodegen generate`, build the `Tunerr` and `TunerrMac` schemes with `xcodebuild`, and run `swift test --skip tenMinutes` in `Core/`. You need macOS 27 and Xcode 27, because the core package targets macOS 27.

After you clone, turn on the git hooks once:

```sh
git config core.hooksPath .githooks
```

The pre-push hook runs the lint, the 700-line check and the pre-publish scan described below.

## The private repository

Tunerr has a private companion repository, `tunerr-private`. It holds:

- the Freesound recordings that the nine recorded scenes play (Forest, Rain storm, Rain on a tent, Night meadow, Campfire, Ocean beach, Cafe, Library and Train ride),
- the raw Freesound sources those clips were cut from,
- the prototypes other than the two music pages in `prototypes/music/` and `prototypes/techno/`,
- the maintainer's notes and research.

The recordings are other people's work, shared on Freesound under CC0 and CC BY. Even where the license would allow it, the project does not republish them as source. They ship inside the released apps, and [CREDITS](CREDITS) names every recording, its author and its license. The notes and the experiments are not part of the product, so they stay out of the public tree.

### Without access

Most contributors won't have access, and that's fine. Here is what you get:

- Both apps build. Each build prints one warning that the recordings are missing and names the fetch script.
- The apps hide the nine recorded scenes. The six music scenes (Lo-fi, Lounge, Techno, Jam, Kalimba and Drift) and Noise work normally.
- A core test that needs one recorded scene skips, and its note names the fetch script.
- A core test that loops over all scenes still runs, for the music scenes and Noise.
- The UI tests open recorded scenes, so they need the recordings. CI doesn't run them.

If your change touches a recorded scene, say so in the pull request, so a maintainer can run the parts you can't.

### With access

A maintainer with access fetches the recordings with:

```sh
python3 -I scripts/fetch-recordings.py
```

The script copies the recordings from the commit that `scripts/recordings.json` pins, and checks each file's size and SHA-256 against that manifest. It copies only files that are missing or different. `python3 -I scripts/fetch-recordings.py --check` runs the same comparison with no network and changes nothing. Without access, the script stops with exit code 3 and a short message. It never asks for a password.

### Secrets

No repository holds a secret, the private one included. The signing certificate, the update signing key and the notary credentials stay in the maintainer's keychain. The team id lives in a local file that git ignores.

## Signing and your own bundle id

Out of the box, both apps are signed to run on your own Mac or simulator, with no team. `Config/Signing.xcconfig` sets those defaults and the bundle id prefix `app.tunerr`. It also reads `Config/Signing.local.xcconfig` if that file exists. Git ignores it, so put your own settings there:

```
DEVELOPMENT_TEAM = <your team id>
TUNERR_BUNDLE_ID_PREFIX = com.example
```

With that file, both apps get the bundle id `com.example.Tunerr`, and an iPhone build for a device signs automatically with your team. Don't put a team id in any tracked file, and don't set signing or the bundle id in `project.yml`, because target settings there override the xcconfig.

## Lint and file size

All Swift code in `iOS/`, `macOS/`, `Core/`, `TunerrUITests/` and `TunerrMacTests/` goes through swift-format with the settings in `.swift-format`. The lint must show no findings. AGENTS.md has the format and lint commands. Fix what the formatter leaves by hand, and don't change `.swift-format` to make a finding go away.

Keep each Swift file at 700 lines or less, with one responsibility per file and per type. When a type grows too big, split it into extensions in separate files.

## The pre-publish scan

The repository is public, so `scripts/check-public.sh` checks each pushed commit for secrets, emails, home folder paths, recordings and paths outside `scripts/public-paths.txt`. The pre-push hook runs it, and CI runs it again on every push and pull request. To check a single file before you commit it:

```sh
scripts/check-public.sh --path README.md
```

When you push to your own fork, the hook skips the checks that need the maintainer's local files and tells you which ones it skipped. CI uses gitleaks 8.30.1, so if you run gitleaks yourself, use that version.

A pull request that changes the scan's rules or code, the git hooks, the workflows in `.github/` or the CI scripts fails the checks public-scan and rule-files, unless the maintainer opened it. `scripts/ci-rule-files.sh` has the full list. If your change needs one of those files, say so in the pull request.

CI also scans the whole history once a week. GitHub turns off a scheduled workflow after 60 days without activity in the repository. The maintainer turns it on again on the CI workflow's page in the Actions tab.

Please don't edit files in the GitHub web editor. A web edit skips the local hook.

## Propose a change

Tunerr plans its changes with [OpenSpec](https://github.com/Fission-AI/OpenSpec). The specs live in `openspec/`, and the project context and domain terms are in `openspec/config.yaml`. For anything bigger than a small fix, such as a new scene or a new setting, propose an OpenSpec change under `openspec/changes/<name>/` with a proposal, the spec changes, a design if it needs one, and tasks.

Before you open a pull request, run the lint and `swift test --skip tenMinutes` in `Core/`, and build both apps.

## Issues

Bugs and ideas live in GitHub issues. Give an issue a title someone can scan in one line, and a body of a few sentences on what's wrong or wanted and why. Coding agents that work on this repository draft side issues in their reports and create one only when the maintainer asks.

## Licenses

- Everything except the rendered music and the app icon: MIT, in [LICENSE](LICENSE).
- Rendered music in the six music folders of `Resources/Audio/`: CC0 1.0, in [AUDIO-LICENSE](AUDIO-LICENSE).
- Recordings: each keeps its own license, listed in [CREDITS](CREDITS).
- The name Tunerr and the app icon are not covered by either license. See [NOTICE](NOTICE).

A contribution is licensed like the folder it goes to: code and other files under MIT, rendered music audio under CC0 1.0.
