# Design

## Owner answers

The owner answered on 2026-12-03. All questions are answered.

1. **Code license: MPL 2.0.** The first choice, on 2026-12-03, was MIT. On 2026-12-11 the owner changed it to the Mozilla Public License 2.0, so that changes to Tunerr's own files stay open, while a fork can still ship on the App Store. The other choices were Apache 2.0 (permissive, with a patent grant and NOTICE rules) and GPL 3.0 (copyleft, a poor fit for App Store forks). The owner wrote every line, so the change needs no one else's consent. Copies taken under MIT before the change stay under MIT.
2. **Audio license: CC0 1.0** for the rendered music in the six music folders. The Freesound recordings keep their own licenses (CC0 and CC BY) and stay credited in CREDITS and on the Credits screen. No license grants the name "Tunerr".
3. **Public commit identity: the owner's personal git identity.** Scripts read `user.name` and `user.email` from the local git config at run time. No file holds the email.
4. **Repos.** Both exist. The public repo is https://github.com/oribarilan/tunerr (default branch `main`, one commit "Initial commit" with only `README.md`). The private repo is https://github.com/oribarilan/tunerr-private. It replaces the name `tunerr-recordings` that this change proposed first.
5. **Update checks: on by default, with no first-run prompt.** Settings General has a switch that turns them off. Automatic download and install stays off by default.
6. **What goes public: code and specs.** `openspec/`, `AGENTS.md`, `scripts/`, `tools/`, the two synthesized music prototype folders, the rendered music, the app icon file, `CREDITS` and `Resources/credits.json` go public. `research/` and `showcases/` go to `tunerr-private` under `notes/`. The open items of `backlog.md` become GitHub issues in the public repo (answer 11), and `backlog.md` leaves the tree.
7. **Starting point: `v1` after `mac` and `home-category` merge.** Branches that do not merge before the cut do not carry over.
8. **Private assets.** The recorded audio of the nine scenes, the raw Freesound downloads, the nature prototypes (`prototypes/scenes`, `prototypes/forest`) and the other prototypes (`horizon-swiftui`, `mac-scroll`, `mac-scroll-earlier`, `engine`, `hub`, `assessment`) go to `tunerr-private` in plain git, as source files only, with no build folders.
9. **App icon: the file is public, its license is reserved like the name.** `NOTICE` states that the code license covers neither the name Tunerr nor the app icon.
10. **Secrets: in no repo, the private one included.** The Developer ID certificate, the Sparkle EdDSA private key and the notary credentials stay in the login keychain. The team id stays in a local settings file that git ignores.
11. **Backlog as public issues.** The owner said: "Backlog items should live as public repo gh issues, concise and humanized content and titles". See decision 23.
12. **The private repo in the public docs.** The owner said: "The private repo and its reasoning should live in the public repo inside agents.md and contributing.md". See decision 22.
13. **Mac App Store too (2026-12-05).** The owner asked to publish the Mac app on the Mac App Store next to the GitHub release. See decision 25.

Packaging (zip or disk image) is decided below: a disk image.

## Context

See proposal.md for why. The facts that shape the design:

- The local repo has no remote. All 213 commits carry one author email, the owner's. Two plan files hold home folder paths (`openspec/changes/add-music-scenes/plan-lounge-jam.md` and `plan-techno.md`). `showcases/compose-scenes/README.md` holds one too, but `showcases/` stays private. No committed file holds a team id or a key today.
- The public repo https://github.com/oribarilan/tunerr exists with one commit, "Initial commit", that holds only a `README.md`. The private repo https://github.com/oribarilan/tunerr-private exists and is empty.
- `Resources/Audio/` holds 15 folders. Nine are recorded scenes with 408 clips cut from 128 Freesound recordings, about 36 MB in all, each folder with a `manifest.json` (417 files). Six are rendered music (lofi, lounge, techno, jam, kalimba, drift), about 27 MB, made by `tools/music-render` from `prototypes/music/` and `prototypes/techno/`.
- Nothing under `prototypes/` is tracked, so it exists only on this Mac. It holds about 500 MB of source files: the scene prototypes with their raw Freesound downloads and cut clips (`scenes/`, about 250 MB), the Horizon prototype with screen recordings up to 35 MB each (`horizon-swiftui/`, about 240 MB), smaller prototypes, and the music pages, which synthesize every sound in the browser. `mac-scroll/.build` adds 126 MB of build products.
- `scripts/credits.py` writes `CREDITS` and `Resources/credits.json` from `prototypes/scenes/<scene>/raw/meta.json`. It fails today: its `SCENES` list has no music scenes, and `main()` stops on any `Resources/Audio/` folder that is not in that list, so the six music folders stop it.
- `tools/music-render/render.mjs` (lines 51 to 57) finds the main checkout as the first entry of `git worktree list --porcelain`, because ignored and untracked files exist only there. Agents here work in linked worktrees.
- Many core tests read `Resources/Audio/<recorded scene>/` (ForestTests, most of CommonTests, parts of ConductorTests and RendererTests). Some loop over all bundled scenes.
- `Core/Package.swift` sets `.macOS("27.0")`, so the core tests run only on macOS 27.
- `project.yml` signs the Mac app to run locally (`CODE_SIGN_IDENTITY: "-"`), turns on the app sandbox, and sets no team. Its comment at the iPhone target (lines 35 to 37) warns that XcodeGen writes literal versions into an `info:` file unless they name the build settings. The iPhone and Mac apps share the bundle id `app.tunerr.Tunerr`. The iPhone app has no privacy manifest and no `ITSAppUsesNonExemptEncryption` key.
- On branch `mac`, `macOS/StatusItem.swift` opens an `NSMenu` on a right click with Settings…, About Tunerr and Quit Tunerr from `MainMenu.commands`. `macOS/SettingsWindow.swift` has a General pane with Open at login and the other-audio mode. `macOS/` is the source folder of the `TunerrMac` target, so every file in it is built or bundled.
- AGENTS.md sets one version per app and one for the core, the tags `ios/<version>`, `macos/<version>` and `core/<version>`, and a pre-push hook for lint and file length. `core.hooksPath` is a setting of each clone, so a hook runs only where someone turned it on.

## Goals / Non-Goals

**Goals:**
- Nothing private in the public repo: no recording, no personal email in a file, no home path, no team id in the repo, no key, and none of the private notes. Two things do go public by design. The owner chose to sign public commits with the personal git identity, so the email shows in commit metadata. And every Developer ID signed app and disk image carries the team id and the certificate name in its signature, and for an individual account that name is the owner's legal name. That is how Developer ID works and cannot be avoided for a notarized app.
- A stranger's clone builds, lints and tests with no access and no secrets.
- A Mac update feels like nothing happened: no focus stealing, no sound cut without the user's choice, and the same Scene plays after the relaunch.
- The owner releases each app with one script, every outward step waits for the owner, and no release ships an app that cannot update.

**Non-Goals:**
- A general plugin or channel system for updates.
- Moving the current history to the public repo.
- Automating App Store Connect metadata.

## Decisions

### 1. What goes public: one allow list

`scripts/public-paths.txt` is the one list of what may be public, as path patterns: `Core/`, `iOS/`, `macOS/`, `TunerrUITests/`, `Resources/Scenes/`, `Resources/AppIcon.icon/`, `Resources/credits.json`, the six music folders, `tools/`, `scripts/`, `openspec/`, `Config/Signing.xcconfig`, `Config/release.env`, `ReleaseNotes/`, `prototypes/music/`, `prototypes/techno/`, `.github/`, `.githooks/`, and the root files (`AGENTS.md`, `CONTRIBUTING.md`, `README.md`, `LICENSE`, `AUDIO-LICENSE`, `NOTICE`, `THIRD-PARTY-NOTICES`, `CREDITS`, `project.yml`, `.gitignore`, `.gitleaks.toml`, `.swift-format`). An allow list fails closed: a new top-level folder stays out until someone adds it on purpose.

`make-public-tree.sh` copies only what the list allows, and `check-public.sh` fails on any tracked path outside it. `.gitignore` is not generated from the list, because it also has to name local files (the recordings, `.private/`, the links, `Config/*.local*`). Instead the scan checks that every link name that `link-private.sh` makes and every recorded folder is ignored. The review asked for one list shared by all three. Two of the three share it, and the third is checked against it.

The two music prototype folders are small (about 240 KB), hold only synthesized sound code, and are what `tools/music-render` needs to rebuild the CC0 music. `CREDITS` and `Resources/credits.json` stay public: they hold no audio, and the CC BY recordings need the attribution wherever the app ships. Some public specs, for example `openspec/config.yaml`, name files in `research/` and `prototypes/` by path. Those paths work in the owner's clone through the links of decision 3, and stay plain references for everyone else.

### 2. The cut: which commit, and how

The cut is made from one exact commit. Sections 3 to 7 of tasks.md land on a branch `public-prep` from `v1` (after `mac` and `home-category` merge into `v1`). When section 7's checks pass in that branch, the owner approves a merge of `public-prep` into `v1` (task 7.5). The cut commit is `v1` right after that merge, and task 7.5 records its SHA. So the cut has the new `.gitignore`, `scripts/public-paths.txt`, `check-public.sh`, `LICENSE`, `README.md`, `CONTRIBUTING.md` and the path fixes.

`scripts/make-public-tree.sh <sha> <folder>` clones https://github.com/oribarilan/tunerr into a new folder (a read, not a push). It removes every file of the clone's work tree, unpacks `git archive <sha>` limited to the allow list, and copies the two prototype folders in. The project's `README.md` replaces the initial one in the same commit. It sets `core.hooksPath` to `.githooks` in the new clone and checks it. It copies `Config/Signing.local.xcconfig` and `Config/private-patterns.local` from the old main checkout into the new clone, where the cut's `.gitignore` ignores them, and stops when either is missing, so the scan of the cut checks the team id and the private strings. Then it makes one commit on top of "Initial commit" with the local git identity, and runs `check-public.sh --commits origin/main..main`. The push in task 8.2 is a plain fast-forward of `main`. For a dry run before the owner has the local files, `--skip-local-checks` copies neither file and runs the scan as a push to a fork, which skips the checks that need gitleaks or the local files and names them. The cut that is pushed never uses it.

The alternative was an orphan branch in the current repo, pushed to the public remote. One `git push --all` or a wrong refspec would then publish every old branch with the recordings in it. A separate clone that never shares objects or remotes with the old repo removes that failure. The old repo keeps all its commits and branches and gets no new remote.

After the cut, work continues in a clone of the public repo, which also gets `core.hooksPath` set and checked (task 8.4). The old repo stays on disk as a frozen archive.

### 3. The private repo `tunerr-private`

Layout:

```
tunerr-private/
  README.md            what this is, and that each recording keeps its own license
  .gitignore           .build/, DerivedData/, build/, .swiftpm/, xcuserdata/, node_modules/, .DS_Store
  Audio/<scene>/       the clips and manifest.json, as the app bundles them (nine recorded scenes, about 36 MB)
  prototypes/          README.md, scenes/, forest/, horizon-swiftui/, mac-scroll/, mac-scroll-earlier/,
                       engine/, hub/, assessment/ (source files and raw Freesound downloads, no build folders)
  notes/               research/, showcases/, backlog-issues.md (the issue draft), create-issues.sh,
                       public-cut-review.md (the read-through of task 7.3)
```

`prototypes/music/` and `prototypes/techno/` are not in it: they are public. An `.xcodeproj` that XcodeGen generates counts as a build product and stays out. The Freesound source lists stay in `prototypes/scenes/<scene>/raw/meta.json`, so `credits.py` keeps its paths.

Plain git, no Git LFS. The whole tree is about 500 MB, and the largest file is a 35 MB screen recording, under GitHub's 50 MB warning and 100 MB limit. LFS would add a tool and a storage quota for one person's archive. The CC0 and CC BY licenses would allow public hosting of the recordings too. Keeping them private is the owner's choice. The checkout gets a pre-commit hook that runs gitleaks on the staged changes, so no secret lands in the private repo either.

**One checkout, in the main checkout.** A full checkout of `tunerr-private` on `main` lives in `.private/` of the owner's main public clone, which `.gitignore` lists. Linked worktrees do not get their own: every script finds the main checkout as `render.mjs` does (the first entry of `git worktree list --porcelain`) and uses its `.private/` and its `Config/*.local*` files.

**Links keep the old paths.** `scripts/link-private.sh` (owner only) makes relative symbolic links in the main checkout:

- `research` and `showcases` point to `.private/notes/...`.
- `prototypes/README.md` and each private prototype folder point to `.private/prototypes/...`, next to the tracked `prototypes/music/` and `prototypes/techno/`.

Relative links keep working if the clone moves. The script is idempotent and never replaces a real file or folder. `.gitignore` lists the link names without a trailing slash (`/research`, `/showcases`, `/prototypes/*` with `!/prototypes/music` and `!/prototypes/techno`), because git sees a link as a file, not a folder.

So an edit to a research note or a prototype goes straight into the private working tree. The owner commits and pushes `tunerr-private` from `.private/`, with the usual approval for each push. The public pre-push hook prints a reminder, and does not block, when `.private/` has uncommitted or unpushed changes. The recorded audio flows the other way, through the manifest (decision 4): `Resources/Audio/` holds copies, never links, because the app bundle needs real files.

### 4. Manifest and fetch script

`scripts/recordings.json` names the private repo (https://github.com/oribarilan/tunerr-private), the commit to fetch, and every file with its path, size and SHA-256. Pinning a commit makes a build reproducible.

`scripts/fetch-recordings.py` uses only the Python standard library and runs with `python3 -I`. It:

1. Uses `TUNERR_PRIVATE_DIR` when set, or else `.private/` of the main checkout. It clones `tunerr-private` there when the folder is missing.
2. Fetches the pinned commit when the checkout lacks it (a fetch by SHA, with a full fetch as fallback), and reads `Audio/` from that commit's objects with `git archive`, so the working tree in `.private/` never moves.
3. Compares each manifest entry's size and hash with the file in this checkout's `Resources/Audio/`, copies only files that are missing or differ, and then, after the copies succeeded, removes files in a recorded folder that the manifest does not name. A failed fetch changes no file. Before anything else, it checks that each manifest path is `Audio/<recorded scene>/<file name>`, so no entry reaches outside a recorded folder.
4. Prints what it copied, replaced and removed, or "All recordings agree with the manifest".

Every git call runs with `GIT_TERMINAL_PROMPT=0`, an empty `GIT_ASKPASS`, `GIT_SSH_COMMAND="ssh -o BatchMode=yes"` and `GCM_INTERACTIVE=never`, so git never waits for a password, a passphrase or a credential window. Xcode's system git config sets `credential.helper=osxkeychain`, and HTTPS without stored credentials either prompts or fails with "terminal prompts disabled". Exit code 3 covers "Repository not found", "Permission denied (publickey)", "Authentication failed", "could not read Username" and "terminal prompts disabled". Code 0 is success and 1 any other failure. The message for 3 says the recordings are private, the apps build without them, and the nine recorded scenes are then hidden.

`--check` reads no network and changes no file. `--update-manifest` (owner only) rewrites the manifest from the checkout's `HEAD`, and refuses when `Audio/` in the checkout has uncommitted changes. The release scripts check that the pinned commit is on `origin/main` of `tunerr-private`.

### 5. Without the recordings, hide the scenes

Hiding wins over a "recordings missing" state:

- No shipped build lacks the recordings: the release scripts check them, and an archive build without them fails (below). A missing-state UI would be code no user ever sees.
- The apps already hide scenes (unfit Purpose), so Home, All scenes and the Mac menu handle a shorter list today.
- The builder without recordings learns why from the build warning, the fetch script message and the README.

`SceneCatalog.bundled` drops a recorded scene when its `Audio/<id>/manifest.json` is missing. Noise and the music scenes are not affected. A restored Mix of a hidden scene is ignored, and the app opens as on a first launch. My mixes does not list a saved Mix of a hidden scene.

**One definition of a recorded scene: its kind.** A recorded scene is a Scene whose kind is not music or noise. The kind is in every Scene file, and the apps bundle those files, the tests read them, and the scripts read them, so every part can use the same rule. The manifest folders were the other choice, but the apps do not bundle `scripts/recordings.json`, and the manifest only lists files. Swift has the rule once, in `SceneKind.isRecorded`, which `SceneCatalog` and the test support use. The scripts have it once, in `scripts/recorded_scenes.py`, which `check-public.py`, `fetch-recordings.py` and `credits.py` use. The scan fails when the manifest's folders are not exactly the recorded scenes, and its `.gitignore` check takes the recorded folders from the same rule. A new kind counts as recorded until someone adds it to the list of kinds that are ours, so a mistake keeps audio private.

A pre-build script phase in both app targets checks the nine folders, with `basedOnDependencyAnalysis: false` so it runs on every build. In a normal build it prints one `warning:` line that names the fetch script. When `ACTION` is `install` (an archive), it prints an `error:` line and fails, so no archive, by any path, lacks the recordings. It runs without user script sandboxing, because a declared but missing input file would turn into a build error.

### 6. Tests without the recordings

A shared `recordingsPresent` check in one small library target, `TestSupport` in `Core/Tests/TestSupport/`, which the four affected test targets depend on. It also holds the trait `.needsRecordings` and the list of recorded scenes from `SceneKind.isRecorded`. A test of one recorded scene gets `.enabled(if: recordingsPresent, "Run python3 -I scripts/fetch-recordings.py to fetch the recordings")`. A test that loops over all bundled scenes takes its arguments from a helper that drops only the recorded scenes when the recordings are missing, so the music scenes and Noise still run in CI. The UI tests open recorded scenes and need the recordings. They stay an owner-only run, and CI does not run them.

### 7. Signing data outside git

Both app targets get `configFiles` pointing to a committed `Config/Signing.xcconfig`. It sets the local defaults (`CODE_SIGN_IDENTITY = -`, `CODE_SIGN_STYLE = Manual`, `TUNERR_BUNDLE_ID_PREFIX = app.tunerr`) and ends with `#include? "Signing.local.xcconfig"`. It also sets `PRODUCT_BUNDLE_IDENTIFIER = $(TUNERR_BUNDLE_ID_PREFIX).Tunerr` for both apps, so a contributor can set their own prefix in their local file. The `CODE_SIGN_*` and `PRODUCT_BUNDLE_IDENTIFIER` values move out of the target settings, because target settings override an xcconfig.

The owner's local file sets `DEVELOPMENT_TEAM`. Its Mac release lines carry the condition `[config=Release][sdk=macosx*]`, so they never reach the iPhone archive:

```
CODE_SIGN_STYLE[config=Release][sdk=macosx*] = Manual
CODE_SIGN_IDENTITY[config=Release][sdk=macosx*] = Developer ID Application
ENABLE_HARDENED_RUNTIME[config=Release][sdk=macosx*] = YES
SWIFT_ACTIVE_COMPILATION_CONDITIONS[config=Release][sdk=macosx*] = $(inherited) TUNERR_UPDATES
```

So only the owner's Release build has the updater and the hardened runtime (decision 11). The hardened runtime sits in the local file, not in `project.yml`, because a stranger's locally signed Release build with library validation may fail to load Sparkle (basic setup page). The iPhone app signs automatically on a device: an iPhone app on a device cannot be signed to run locally, so the committed file sets `CODE_SIGN_STYLE[sdk=iphoneos*] = Automatic` and `CODE_SIGN_IDENTITY[sdk=iphoneos*] = Apple Development`, and the `DEVELOPMENT_TEAM` of the local file completes it. The simulator build keeps the local signature. `project.yml` has no `bundleIdPrefix` option, and XcodeGen writes no preset signing identity for a target whose config file sets one, so no target setting hides the config file. The `#include?` path is relative to `Config/`, so a linked worktree has no local file and signs locally. That is why the release scripts run only in the main checkout.

`Config/release.env` (committed) holds the values that are not secret: the repo slugs `oribarilan/tunerr` and `oribarilan/tunerr-private`, and the notary keychain profile name `tunerr-notary`.

Secrets in no repo, the private one included: the Developer ID certificate, the Sparkle private key and the notary credentials stay in the login keychain, and the team id stays in the local file.

### 8. Pre-publish scan

`scripts/check-public.sh` has four modes:

- `--push <remote> <url>`: the pre-push hook. It reads the pushed refs from stdin, and for each takes `git rev-list <local sha> --not --remotes=<remote>`, so it checks exactly the commits the remote does not have yet. Ignored files in the working tree play no part.
- `--commits <range>`: the same checks on a range, for the cut (`origin/main..main`). It fails closed like a push to `oribarilan/tunerr`: missing gitleaks or a missing local file is an error.
- `--ci <range>`: only the checks that need no local data, on the range CI gives it: a pull request's own commits (`base..head`), or the pushed commits (`before..after`). `--ci --all` scans the whole history, which a weekly scheduled run and a manual run do.
- `--path <file>`: one file in the working tree, for drafts such as the issue draft and new docs.

For each commit it reads the files that the commit adds or changes (`git diff-tree -r --root -c`; for a merge, what differs from every parent) from git objects, so a file that one commit adds and a later one removes is still caught, and a finding is named once, at the commit that brought it in. It also reads each commit's message, and the message of each pushed annotated tag. UTF-16 text with a byte order mark is decoded. Other content with a NUL byte is binary: its bytes are read as Latin-1, and as UTF-16LE and UTF-16BE from an even and an odd offset (UTF-16 without a byte order mark, as in a binary plist), and checked for the literal strings of check 2 and this account's paths, but not for the general patterns, which random bytes would match. A commit message or tag message is checked for the paths, the team id and the private strings, but not for the email, because sign-off lines carry it as public metadata. Each changed file name is checked with the same patterns as its content. The checks:

1. gitleaks on the commit range (`gitleaks git` with `--log-opts`), with `.gitleaks.toml` allowing the `SUPublicEDKey` line, which is a public key. It runs with `--ignore-gitleaks-allow`, so an inline `gitleaks:allow` comment cannot silence a finding.
2. The team id from the local signing file, the email from `git config user.email`, and extra strings from `Config/private-patterns.local`. In `--ci` mode, every author and committer email in the history instead, minus GitHub noreply addresses. Those emails are public in metadata already, but none belongs in a file. This reads the owner's email from the owner's own commits without storing it anywhere.
3. Personal paths, with patterns built at run time: `/Users/$(id -un)/`, `$HOME`, `/home/$(id -un)/`, the flattened form `-Users-$(id -un)-` that agent tools use in folder names, and in every mode the general forms of a home folder (also flattened, `-Users-<name>-`), the agent temporary folders (`/private/tmp/claude-` or `/tmp/claude-` followed by a digit), `/var/folders/` followed by a real segment, and `~/` followed by a letter or by a dot and a letter. Each pattern needs a real path segment, so a placeholder such as `<name>` in angle brackets is not a finding. `scripts/check-public.allow` lists exceptions by commit and path (`<sha> <path>`), never by text, so an allowed line cannot hide a new finding in another file or a later commit. An entry `<sha> commit-message` exempts the path findings of that one commit's message, so a merge message that GitHub wrote cannot block CI forever. An entry exempts only path findings, never an email, the team id, a private string, a secret or a file check.
4. File checks: `*.p8`, `*.p12`, `*.cer`, `*.mobileprovision`, `*.provisionprofile`, `*.keychain*` and `.env*`; any path outside `scripts/public-paths.txt`; any file in a recorded folder; any blob whose SHA-256 is in `scripts/recordings.json`, under any name; any `mp3`, `wav`, `aif`, `aiff`, `flac`, `ogg`, `caf`, `m4a`, `aac`, `mp4` or `opus` outside the music folders; any archive (`zip`, `tar`, `gz`, `tgz`, `bz2`, `xz`, `7z`, `rar`, `dmg`) that `scripts/public-paths.txt` does not name as a file; any tracked symbolic link (mode 120000).
5. The `.gitignore` of each pushed tip: it must ignore every recorded folder, `.private/`, the local files and every link name, and it must not ignore a sample of realistic file names in each public folder, the music file types `caf` and `m4a` included.

For `--commits` and for a push whose URL is `oribarilan/tunerr` (in any letter case), missing gitleaks, a missing local signing file or a missing pattern file is an error, not a skip. For other remotes (a contributor's fork), the checks that need local data are skipped and named. The scan does not block on commit identity, so the owner can push contributors' merged commits. It only warns when a new commit's committer email differs from `user.email`, which catches a worktree with the wrong config.

The pre-push hook runs the scan after the lint. A read-through of the public text files (`openspec/`, `AGENTS.md`, `CONTRIBUTING.md`, the READMEs, the music prototypes) for personal facts comes on top, because no pattern finds a sentence about the owner's life. Its notes go to `notes/public-cut-review.md` in the private repo, not into a public file.

### 9. Making the scan hard to skip

A hook is a per-clone setting, and GitHub web edits, pull request merges and `--no-verify` skip it. So the scan runs in four places:

- `make-public-tree.sh` and the task that creates the working public clone set `core.hooksPath` to `.githooks` and check it.
- The release scripts refuse to run when `core.hooksPath` is not `.githooks`.
- CI runs `check-public.sh --ci` on every push and pull request, and on the whole history once a week. It flags any change to the files that can open the scan or a check: `scripts/public-paths.txt`, `scripts/check-public.allow`, `.gitleaks.toml`, `scripts/check-public.sh`, `scripts/check-public.py`, `scripts/recorded_scenes.py`, `scripts/recordings.json`, `scripts/check-swift.sh`, `scripts/ci-*.sh`, `.githooks/` and `.github/`. One list in `scripts/ci-rule-files.sh` holds them. The job fails for a pull request from anyone but the owner, and writes a warning on pushes. A pull request runs its own copy of `ci.yml` and of the scripts, so that copy cannot guard itself. A second workflow, `rule-guard.yml`, runs on `pull_request_target`: GitHub takes it from the base branch, it checks out only the base branch and no pull request code, it reads the changed file names with `gh api repos/{repo}/pulls/{n}/files --paginate` (old names of renamed files included) under `permissions: contents: read, pull-requests: read`, and its check `rule-files` fails for a non-owner author when a name is on the list. The whole scan does not move to `pull_request_target`, because that event runs with the base repository's token, and the scan would have to read the pull request's code.
- `AGENTS.md` forbids edits in the GitHub web editor, because they skip the local hook, and with the owner's bypass also the required check.
- GitHub secret scanning with push protection, and a ruleset on `main` that requires the CI checks before a pull request merges and blocks force pushes. These are settings changes on GitHub, so they are owner tasks with an explicit OK (task 8.3). The owner keeps a bypass for direct pushes, which the local hook covers.

### 10. Licensing

`LICENSE` holds the exact text of the Mozilla Public License 2.0, so GitHub detects it as MPL-2.0 (decision 1). Until 2026-12-11 it held the standard MIT text with "Copyright (c) 2026 the Tunerr authors". It covers everything in the repository except the rendered music, which `AUDIO-LICENSE` covers, and the app icon. A short `NOTICE` file states that the name Tunerr and the app icon (`Resources/AppIcon.icon`) are licensed under neither the MPL 2.0 nor CC0, and that the repository owner, GitHub user oribarilan, holds them. The reservation is in `NOTICE` and not in `LICENSE`, because an extra paragraph in `LICENSE` stops GitHub from detecting the license. The icon file is public so that a clone builds. The README and `CONTRIBUTING.md` link `NOTICE`. `AUDIO-LICENSE` names the six music folders and CC0 1.0, and points to `CREDITS` for the recordings. `THIRD-PARTY-NOTICES` holds Sparkle's full `LICENSE` file, including the notices of the code that Sparkle bundles. The Mac Credits pane shows the same text under a Software heading.

### 11. Sparkle in the Mac target

Sparkle comes in through Swift Package Manager, pinned to exactly 2.10.1 (released 2026-10-25, the newest stable release on 2026-12-03; 2.11.0 is a beta). It goes on the `TunerrMac` target only.

The app creates `SPUStandardUpdaterController` in code, only under the `TUNERR_UPDATES` condition. The owner's local signing file turns that condition on for Release (decision 7). So a Debug build, and a stranger's Release build with local signing, have no updater, no menu item and no Settings rows, and never replace themselves with the owner's release. CI turns the condition on from the command line for a compile check (decision 20).

The SU keys go into an XcodeGen `info:` file for the Mac target, `macOS/Info.plist`, generated and ignored by git like `iOS/Info.plist`. As the comment in `project.yml` warns, it names `CFBundleShortVersionString: $(MARKETING_VERSION)` and `CFBundleVersion: $(CURRENT_PROJECT_VERSION)`, so the versions never freeze. Keys (from the customization and sandboxing pages):

| Key | Value | Why |
|---|---|---|
| `SUFeedURL` | `https://github.com/oribarilan/tunerr/releases/latest/download/appcast.xml` | decision 13 |
| `SUPublicEDKey` | the public key from `generate_keys` | verifies archives and the feed |
| `SUEnableInstallerLauncherService` | YES | required for sandboxed apps |
| `SUEnableDownloaderService` | YES | decision 12 |
| `SUEnableAutomaticChecks` | YES | owner answer 5: checks on, no first-run prompt |
| `SUAutomaticallyUpdate` | NO | the user opts in |
| `SUVerifyUpdateBeforeExtraction` | YES | checks the archive before it is unpacked |
| `SURequireSignedFeed` | YES | the feed and its notes are signed too |

`SUEnableSystemProfiling` stays at its default, NO.

Entitlements (`macOS/TunerrMac.entitlements`): `com.apple.security.app-sandbox`, and the temporary exception `com.apple.security.temporary-exception.mach-lookup.global-name` with `$(PRODUCT_BUNDLE_IDENTIFIER)-spks` and `$(PRODUCT_BUNDLE_IDENTIFIER)-spki`, as the sandboxing page requires. No `com.apple.security.network.client`. The hardened runtime comes from the owner's local signing file (decision 7).

The plain logic of the updater lives in Core, in `Common/Updates/`, with no Sparkle import: the quiet-time rule (decision 15), the resume mark (decision 16) and the update notice state (decision 14). `swift test` and CI test them. The alternative was a new `TunerrMacTests` target, which would need `xcodebuild test` on a macOS runner and a host app. The Mac target keeps only the thin Sparkle delegates that call these types.

### 12. Downloader service, not the network entitlement

Sparkle offers two ways for a sandboxed app to download: the outgoing network entitlement for the whole app, or Sparkle's Downloader XPC service. The sandboxing page lists the service's drawbacks, which all concern HTML release notes in the old WebKit view. Sparkle shows plain-text and Markdown notes as attributed text instead (`standardUserDriverWillShowReleaseNotesText` in `SPUStandardUserDriverDelegate.h` is "only applicable to plain-text and markdown release notes"). Tunerr's notes are Markdown, so the drawbacks do not apply.

With the service, the Tunerr process itself has no network access, a claim anyone can check in the entitlements. If the service fails in testing (task 9.3), the fallback is the network entitlement with the same Markdown notes.

### 13. The feed lives in the newest GitHub release

`SUFeedURL` points to `releases/latest/download/appcast.xml`. GitHub redirects that address to the asset of the newest published, non-pre-release release. Each Mac release carries its own `appcast.xml` with one item, its own version.

Why this over a committed `appcast.xml` on `main`: the feed goes live only when the owner marks the release as latest, and there is no extra commit for each release.

Without delta updates, Sparkle needs only the newest item. The release script runs `generate_appcast` on a folder with only the new disk image and `Tunerr-<version>.md`, with `--download-url-prefix https://github.com/oribarilan/tunerr/releases/download/macos/<version>/`, `--embed-release-notes`, `--maximum-deltas 0` and `--link` to the repo page. The tool signs the feed with the keychain key, because `SURequireSignedFeed` is on.

This relies on one rule: GitHub releases exist only for the Mac app. AGENTS.md gets that rule, and the release script stops when the newest release is not a `macos/*` tag. When no release exists yet, the check passes.

### 14. Gentle reminders for a menu bar app

The user driver delegate sets `supportsGentleScheduledUpdateReminders` to true. `standardUserDriverShouldHandleShowingScheduledUpdate(_:andInImmediateFocus:)` returns false every time, also in immediate focus: Tunerr often starts at login, and an update window at login is the interruption the owner wants gone. User-started checks still go to Sparkle's standard window.

`standardUserDriverWillHandleShowingUpdate` sets the update notice with the version. The right-click menu then shows "Update to Tunerr <version>…" in place of "Check for Updates…", and the Tunerr menu shows one line with the version and an Update button. Both call `checkForUpdates`. `standardUserDriverDidReceiveUserAttentionForUpdate` and `standardUserDriverWillFinishUpdateSession` clear the notice.

Sparkle's background-app example adds a Dock badge and a notification. Tunerr skips both: it owns a menu the user opens anyway, and a notification would need a permission prompt. The owner reviews the line's place and look in task 9.6.

### 15. Install at a quiet time

With automatic download and install on, Sparkle calls `updater(_:willInstallUpdateOnQuit:immediateInstallationBlock:)`. Tunerr returns true, keeps the block, and calls it when no Scene has played and the Tunerr menu has stayed closed for 15 minutes. Sparkle also installs on quit. A menu bar app may run for weeks without a quit, so without this an update would wait for the impatient interval (one week) and then show a window.

### 16. Fade, relaunch and resume

`updater(_:shouldPostponeRelaunchForUpdate:untilInvokingBlock:)` returns true when a Scene plays. Tunerr fades it out over about 1 second, saves the tuning, writes a "resume after update" mark with a time stamp, and calls the block. On launch, a mark younger than 2 minutes makes the app play the last Scene with its Purpose and Mix, and the app deletes the mark. Without a mark, launch opens the last Scene paused.

### 17. Package as a disk image

A disk image over a zip:

- Sparkle's basic setup page recommends a notarized, Developer ID signed disk image with an `/Applications` link for website downloads.
- A disk image can be stapled. A zip cannot (Apple's notarization workflow page).
- With `SUVerifyUpdateBeforeExtraction` on, an EdDSA key change is possible only through a Developer ID signed disk image (customization page). That is the way back from a lost or wrong key.

Steps: zip the exported app with `ditto -c -k --keepParent` and submit it, staple the app, make the disk image with `hdiutil create` from a folder with the app and an `Applications` link, sign it with `codesign --timestamp` and the Developer ID Application identity, submit it, and staple it. Two notary submissions, so the app inside carries its own ticket. Checks: `stapler validate` on both, `spctl -a -vv` on the app, and `spctl -a -t open --context context:primary-signature -v` on the disk image.

### 18. The Mac release script

`scripts/release-mac.sh <version> [--core-version <x.y.z>]` is a Bash script with steps that resume. It runs only in the main checkout (not a linked worktree) and only with `core.hooksPath` set. It keeps state in `build/release/macos-<version>-<build>/`, with the SHA of the release commit. Each later step stops when `HEAD` differs from that SHA.

1. **prepare**: checks the version format, sets `MARKETING_VERSION` and adds 1 to `CURRENT_PROJECT_VERSION` in the `TunerrMac` target. When `Core/Sources` or `Core/Package.swift` changed since the newest `core/*` tag, or no `core/*` tag exists (the first release), it needs `--core-version` and writes it to `CoreVersion.current`. It regenerates the project and prints the commit command. It never commits.
2. **build**: needs a clean tree and `ReleaseNotes/macos/<version>.md` (the one place that checks the notes; the folder is outside `macOS/`, so the notes are never bundled). It runs `fetch-recordings.py --check`, checks the pinned recordings commit is on `origin/main` of `tunerr-private`, runs the lint and the full `swift test`, then `xcodebuild archive -scheme TunerrMac -configuration Release` with manual signing from the local file, and `xcodebuild -exportArchive` with `method` `developer-id`, `signingStyle` `manual` and `signingCertificate` `Developer ID Application`. No `-allowProvisioningUpdates`: a Developer ID app with these entitlements needs no profile, so nothing contacts the developer account.
3. **verify** (local, no flag): stops on any mismatch:
   - `SUPublicEDKey` in the exported app equals the output of `generate_keys -p`. In Sparkle 2.10.1, `-p` "looks up and just prints the existing public key stored in the Keychain", and fails with "No existing signing key found!" when there is none (`generate_keys/main.swift`). Plain `generate_keys` would make a new key in that case, so the script never runs it. On a mismatch or a missing key, the message says: restore the backup with `generate_keys -f`, and never change `SUPublicEDKey`, because every installed copy trusts only that key.
   - The updater is compiled in: the binary links `Sparkle.framework` and holds `SPUStandardUpdaterController`.
   - `codesign -d --entitlements -` shows the sandbox and the two mach-lookup names, and no network or `get-task-allow` entitlement. `codesign -dv` shows the `runtime` flag.
   - `SUFeedURL` is the address in decision 11.
   - `CFBundleVersion` is greater than the `sparkle:version` of the newest published feed, read from the feed address. With no published release, this check passes.
4. **notarize** (`--approve notarize`): decision 17.
5. **feed**: `generate_appcast` as in decision 13. Local only.
6. **tag** (`--approve tag`): creates `macos/<version>`, and `core/<version>` when the core version changed, on the recorded SHA, and pushes only those tags.
7. **release** (`--approve release`): `gh release create macos/<version> --draft --verify-tag --notes-file ...` with the disk image and `appcast.xml`.
8. Prints the publish commands and runs none of them: first publish as a pre-release (`gh release edit macos/<version> --draft=false --prerelease`), which `releases/latest` ignores; then `curl -I` the disk image address and the feed address under the tag with the slash; then mark it latest (`gh release edit macos/<version> --prerelease=false --latest`).

Without the flag for a step, the script prints the full command with the flag and exits 0. One flag opens one step. The first draft release also needs the owner's approval in the session (task 12.1).

After publish, the owner downloads the disk image, opens the app from it, and runs Check for Updates, which must say Tunerr is up to date (task 12.4). That proves the shipped app reads the live feed and accepts its signature.

### 19. The iPhone release script

`scripts/release-ios.sh <version> [--core-version <x.y.z>]` follows the same pattern, with the same main-checkout, hooks and state rules:

1. **prepare**: sets `MARKETING_VERSION` and adds 1 to `CURRENT_PROJECT_VERSION` in the `Tunerr` target, with the same core rule.
2. **build**: clean tree, recordings checks, lint, the full `swift test`, `xcodebuild archive -scheme Tunerr -destination 'generic/platform=iOS'`, then a local export with `method` `app-store-connect`, `destination` `export` and `manageAppVersionAndBuildNumber` NO. It runs without `-allowProvisioningUpdates`. When a profile is missing, the script stops and prints the command with `--approve provisioning`, which adds `-allowProvisioningUpdates` for that run, because that flag lets Xcode create profiles and certificates in the developer account.
3. **upload** (`--approve upload`): `xcodebuild -exportArchive` on the same archive with `destination` `upload`, signed in through Xcode's Accounts settings. An App Store Connect API key, kept outside every repo, is the alternative.
4. **tag** (`--approve tag`): `ios/<version>` on the commit of the build the owner sends to App Review.

Two one-time additions make uploads pass without questions: `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption: NO` and a `PrivacyInfo.xcprivacy` that declares the required-reason APIs the app uses, at least the user defaults.

### 20. CI

`.github/workflows/ci.yml` runs on push and pull request, plus a weekly schedule for the full-history scan, with `permissions: contents: read` and no secrets. Two jobs:

- **build-test**: `runs-on: xcode-27`, `timeout-minutes: 60`, skipped on the schedule, on tag pushes and on pushes to branches other than `main`. It installs XcodeGen 2.46.0 from its release and checks the archive's SHA-256, so the generated project does not change with the runner image. GitHub made that label generally available on 2026-10-15, and its image runs macOS 27 with Xcode 27 (runner-images README and issue 15397). The job reads `sw_vers -productVersion` at run time. On macOS 27 or later it runs the swift-format lint and the 700-line check, `swift test --skip tenMinutes` in `Core/`, `xcodebuild build` for both schemes with `CODE_SIGNING_ALLOWED=NO`, and a Release build of `TunerrMac` with `CODE_SIGNING_ALLOWED=NO` and `SWIFT_ACTIVE_COMPILATION_CONDITIONS='$(inherited) TUNERR_UPDATES'`, so the updater code compiles. On an older macOS, it runs the lint only, writes in its summary which steps it skipped, and passes, so the required check never fails for the runner's sake. The lint and the 700-line check come from `scripts/check-swift.sh`, which the pre-push hook also runs.
- **public-scan**: `runs-on: ubuntu-latest` (the scan needs only Bash, git, Python and gitleaks), `timeout-minutes: 15`, `fetch-depth: 0`, gitleaks 8.30.1 from its release with a checked SHA-256 (the owner uses the same version locally), the script tests (`python3 -I -m unittest discover scripts/tests`), then `check-public.sh --ci`. A pull request is scanned from its merge base with `origin/<base branch>`, and the job fails when there is none. A push is scanned from its before commit, or from its merge base with the default branch when the before commit is empty, all zeros or unknown, or as the whole history when neither works; the rule-file flag runs in each case. The schedule and a manual run scan the whole history.

The workflow runs on every branch push and on the release tags (`macos/*`, `core/*`, `ios/*`), on pull requests, on the weekly schedule and on a manual run, so public-scan checks every push, as decision 9 says. build-test runs on a push only for `main`: another branch builds through its pull request, so a branch with an open pull request builds once. GitHub turns off a scheduled workflow after 60 days without activity in a public repository; the owner turns it on again on the workflow's page in the Actions tab. It never fetches the recordings, so it tests what a stranger gets. If GitHub retires the `xcode-27` label, a job with an unknown label waits in the queue until GitHub cancels it after 24 hours, and the required check blocks pull requests meanwhile. The fix is to change the label to the newest Xcode image. The owner's bypass keeps direct pushes possible.

### 21. The owner's one-time steps

One task (4.1) lists them in order, each with its check, so the `wizard` skill can turn it into a guided script:

1. The public repo `oribarilan/tunerr` and the private repo `oribarilan/tunerr-private` exist (both made on 2026-12-03).
2. Make sure "Block command line pushes that expose my email" is off, because public commits use the personal email.
3. Create a Developer ID Application certificate in the Apple Developer account and install it in the login keychain. Check: `security find-identity -v -p codesigning` lists it.
4. Store the notary credentials: `xcrun notarytool store-credentials tunerr-notary`. Check: `xcrun notarytool history --keychain-profile tunerr-notary` succeeds.
5. Make the Sparkle keys with `generate_keys --account tunerr`, once. The private key stays in the login keychain. Copy the printed public key into `project.yml`. Export a backup with `generate_keys -x` straight into an encrypted place outside any cloud-synced folder, for example an encrypted disk image on an external drive. Test the restore with `generate_keys -f` in a second macOS user account, so a bad file cannot replace the key in use, and compare `generate_keys -p` in both accounts. Then delete the key from the second account's keychain, or delete the test account.
6. Write `Config/Signing.local.xcconfig` with the team id and the signing lines of decision 7.
7. Create the App Store Connect app record for `app.tunerr.Tunerr`, and sign in to Xcode's Accounts settings.
8. Install the tools: `brew install gitleaks`, and check `gh auth status`.

### 22. The private repo in the public docs

The owner asked on 2026-12-03: "The private repo and its reasoning should live in the public repo inside agents.md and contributing.md". `AGENTS.md` gets a section in the ASD-STE100 style of the rest of that file. A new `CONTRIBUTING.md` gets the same content in plain prose. Both sections say:

- What lives in `tunerr-private`: the Freesound recordings the app plays, the raw Freesound sources, the prototypes other than the music pages, and the maintainer's notes.
- Why: the recordings are other people's work under CC0 and CC BY, so the project does not publish them as source, also where the license would allow it. The notes and the experiments are not part of the product.
- What a contributor without access gets: both apps build, the nine recorded scenes are hidden, the six music scenes and Noise work, tests of one recorded scene skip with a note, tests over all scenes run for the music scenes and Noise, and the UI tests need the recordings.
- How a maintainer with access fetches the recordings: `scripts/fetch-recordings.py`, the commit that `scripts/recordings.json` pins, and the size and SHA-256 check per file.
- That secrets live in no repository.

`CONTRIBUTING.md` also covers the basics: build and test with the commands in `AGENTS.md`, the lint and the 700-line rule, the licenses, how a contributor sets their own bundle id prefix in the local signing file, and how to propose a change as an OpenSpec change under `openspec/changes/`. Neither file names the owner or holds the team id, and the scan checks them like every other file.

On 2026-12-11 the owner asked for the repository to read like a product page. The README opens with the icon, the name, the tagline, the website and a GIF of the Mac menu in each Purpose, then says what Tunerr does, where to get it, where to send feedback and the licenses. Its images live in `.github/readme/`. Tunerr takes no pull requests (the owner's choice): `CONTRIBUTING.md` sends bugs and ideas to the issue templates in `.github/ISSUE_TEMPLATE/`, welcomes forks, and holds the commands to build your own copy. This replaces the OpenSpec proposal flow and the contribution license above. `AGENTS.md` keeps the full command list for agents.

### 23. Backlog items become GitHub issues

`backlog.md` goes to neither repo. Each open item becomes one issue on https://github.com/oribarilan/tunerr. The old repo keeps the file and its history.

1. Draft one entry per open item in `notes/backlog-issues.md` in the private repo: a title, a body and labels. Items that are done or no longer apply are listed as dropped with a reason. Duplicates merge.
2. The owner reviews and approves the draft.
3. With the owner's explicit OK, `notes/create-issues.sh --approve` creates the missing labels and the issues with `gh`, prints each URL, and skips titles that exist already. Without the flag it only prints the commands. It is a one-time tool, so it lives in the private notes.

Style for every issue: a title a person scans in one line, in plain words ("Thunder tails end too early in Rain storm", not "Re-cut prototype clips (track B follow-up)"); a body of a few sentences on what is wrong or wanted and why; no internal ledger words, no personal details, no team id; the `humanizer` style.

| Label | For |
|---|---|
| `bug` | something that works wrong |
| `scene` | a scene's sounds, art or behavior |
| `mac` | the Mac app only |
| `ios` | the iPhone app only |
| `audio` | the engine, mixing, loops or levels |
| `tooling` | scripts, build, release and CI |
| `test-flake` | a test that fails without a code change |

Labels are created only with the issues, under the same OK. `AGENTS.md` tells agents to file new side items as issues in this style, and never to create an issue unless the owner asks.

### 24. Credits script

`scripts/credits.py` reads the kind of each scene from `Resources/Scenes/<id>.json` and skips the music scenes and Noise, instead of stopping on every folder that is not in `SCENES`. It refuses to write `CREDITS` unless `fetch-recordings.py --check` passes, so the credits always describe the pinned recordings.

### 25. The Mac App Store channel

The Mac app ships on two channels: the Developer ID build with Sparkle on GitHub releases (decisions 11 to 18), and a Mac App Store build. Apple does not accept an app that updates itself in the Mac App Store, so the App Store build holds no Sparkle.framework, no XPC service, no SU key, no mach-lookup exception and no updater code, so no Check for Updates item and no update rows. The App Store updates it.

**A second Mac target, not a build configuration.** `project.yml` gets the target `TunerrMacAppStore` and a scheme of the same name. XcodeGen has no dependency per configuration: a package that a target lists is linked and embedded in every configuration of that target. That is why every Mac build holds Sparkle.framework today, also without `TUNERR_UPDATES` (implementation note 10.2). A configuration would need a script phase that deletes the framework after the build, a linker flag that drops its load command, and an Info.plist and entitlements per configuration, and a mistake in any of them ships Sparkle. The second target does not list the Sparkle package, so Sparkle cannot get in. Its settings come from the `TunerrMac` settings through a YAML merge key (`<<: *macBase`), so `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` stay in the `TunerrMac` target only, where AGENTS.md and `release-mac.sh` find them. It lists its sources itself, the same as `TunerrMac` without `THIRD-PARTY-NOTICES`, because the App Store build bundles no Sparkle and so shows no Software section in Credits. It has the same product name and bundle id, so both builds are `Tunerr.app` with `app.tunerr.Tunerr`.

How the App Store build differs from the Developer ID build:

| | Developer ID (`TunerrMac`) | Mac App Store (`TunerrMacAppStore`) |
|---|---|---|
| Sparkle package | linked and embedded | not listed |
| Info.plist | `macOS/Info.plist` with the SU keys | `macOS/AppStore/Info.plist`, only the versions; both generated and ignored |
| Entitlements | `macOS/TunerrMac.entitlements`: sandbox and two mach-lookup names | `macOS/AppStore/Tunerr.entitlements`: sandbox only |
| Release signing | Developer ID, manual, from the local file | automatic, Apple Development; the export signs for the App Store |
| `TUNERR_UPDATES` in Release | from the local file | never |
| Review keys | none | `LSApplicationCategoryType`, `ITSAppUsesNonExemptEncryption` NO |
| `THIRD-PARTY-NOTICES` | bundled | not bundled |

The local file's Mac Release lines (decision 7) carry `[config=Release][sdk=macosx*]` and would reach every Mac target. The App Store target's config file is `macOS/AppStore/Signing.xcconfig`. It includes `Config/Signing.xcconfig`, with the optional local file, and then sets the same three settings under the same condition, which wins because it comes later: `SWIFT_ACTIVE_COMPILATION_CONDITIONS` empty (no `TUNERR_UPDATES`; the updater code would not compile without Sparkle anyway), `CODE_SIGN_STYLE` Automatic and `CODE_SIGN_IDENTITY` Apple Development. The team still comes from the local file. So, as AGENTS.md "Signing" asks, no target in `project.yml` sets a signing identity, style or team: of the `CODE_SIGN_*` settings, each Mac target sets only `CODE_SIGN_ENTITLEMENTS`, the path of its entitlements file. The hardened runtime from the local file stays: the App Store allows it. Debug keeps the local signature. `TunerrMac` excludes `macOS/AppStore/`, so the App Store files never reach the Developer ID bundle, and the App Store target excludes `macOS/Info.plist` and `macOS/TunerrMac.entitlements`. The one change to the Developer ID bundle is the privacy manifest below, which both builds bundle.

**What review needs.**

- The App Sandbox is on in both builds. The App Store entitlements hold no temporary exception and no network entitlement: the App Store build makes no network call.
- `INFOPLIST_KEY_LSApplicationCategoryType: public.app-category.music`. The Mac App Store requires a category. Music is the default until the owner picks the primary category in App Store Connect; the two should agree.
- `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption: NO`. Tunerr uses no encryption of its own, so uploads pass without the export compliance question.
- `macOS/PrivacyInfo.xcprivacy`, bundled by both Mac builds: no tracking, no collected data, and the required-reason APIs that the Mac app and the core code it links use: `UserDefaults` (`NSPrivacyAccessedAPICategoryUserDefaults`, reason `CA92.1`, data that only the app reads) and `ProcessInfo.systemUptime` in `PlayerModel` (`NSPrivacyAccessedAPICategorySystemBootTime`, reason `35F9.1`, time between events in the app). A search of `macOS/` and `Core/Sources/` on 2026-12-05 found no file timestamp, disk space or active keyboard API. A new use of a listed API needs a new entry.
- The app icon. Xcode 27 compiles `Resources/AppIcon.icon` into `Assets.car` with the `AppIcon` renditions from 16 pt @2x to 512 pt @2x (1024 px), and a 1024 px image at 1x. App Store Connect refuses a Mac app whose asset catalog lacks the 512 pt @2x icon (ITMS-90236). For macOS 27 the `AppIcon.icns` that Xcode writes holds only 16 to 128 pt, and the system reads the icon from `Assets.car`, so the project gets no second icon set. The check script stops when the 512 pt @2x rendition is missing.

**The check script.** `scripts/check-mac-appstore-app.sh <Tunerr.app>` stops with a non-zero exit when the app holds a Sparkle part (a file named after Sparkle, an XPC service, a link to Sparkle in the executable or an SU key), when its signature holds any entitlement but the sandbox and the app id and team that the signature adds (so also a mach-lookup exception, a network entitlement or any other temporary exception), when the app is not signed or not sandboxed, or when the category, the encryption key, the privacy manifest or the 512 pt @2x icon is missing. The release script runs it, and anyone can run it on a local build.

**The release script.** `scripts/release-mac-appstore.sh <version> [--core-version <x.y.z>] [--approve provisioning|upload]` follows `release-mac.sh` (decision 18): the main checkout and hooks rules, steps that resume, one flag for one step. The two scripts share `scripts/release-lib.sh` (the checkout rules, the `TunerrMac` setting reader and the private commit check). The App Store script keeps its state in `build/release/macos-<version>-<build>/appstore/`, inside the state folder of the Developer ID release of the same version and build.

1. **prepare**: when the `TunerrMac` version differs from `<version>`, it runs the prepare step of `release-mac.sh` with the same arguments, which prints the commit command and commits nothing.
2. **build**: clean tree with `ReleaseNotes/macos/<version>.md`, `fetch-recordings.py --check`, the private commit check, the lint, the full `swift test`, then `xcodebuild archive -scheme TunerrMacAppStore -configuration Release`. The owner types What's New in App Store Connect from the notes file. The script needs the file anyway, because `release-mac.sh` needs it in the same release commit, and the commit lock would stop a Developer ID run on a later commit that adds it.
3. **verify**: `check-mac-appstore-app.sh` on the archived app, and its version and build number against `project.yml`.
4. **export**: a local export with `method` `app-store-connect`, `destination` `export`, `signingStyle` `automatic` and `manageAppVersionAndBuildNumber` NO, to `Tunerr.pkg` in the state folder. It shows that the signing works before anything leaves the Mac.
5. **upload** (`--approve upload`): `xcodebuild -exportArchive` on the same archive with `destination` `upload`, signed in through Xcode's Accounts settings. An App Store Connect API key, kept outside every repo, is the alternative.
6. Prints what the owner does in App Store Connect: wait for processing, add the build to the macOS version with its What's New text, and submit it for review.

No step runs `-allowProvisioningUpdates` without `--approve provisioning`, as in decision 19, because that flag lets Xcode create certificates and profiles in the developer account. When the archive or the export fails, the script names that flag. The first run needs it, because no Mac App Store profile exists yet. The script tags nothing: the tag `macos/<version>` comes from the tag step of `release-mac.sh` on the same commit.

**One version and build on both channels.** AGENTS.md "Versions" gives the Mac app one version and one build number, in the `TunerrMac` target. The App Store target reads both from there, so it has none of its own. A Mac release is one release commit, made by the prepare step, and both channels ship that commit with the same version and build: the App Store script stops when the Developer ID state of the same version and build records another commit, and `release-mac.sh` stops when the App Store state in its `appstore/` folder records another commit. The build number stays one counter: each prepare adds 1, so it grows on both channels, as Sparkle (decision 18, verify) and App Store Connect (a new build number for each upload of a version) both need. A rejection that needs a code change gets a new patch version through prepare, which ships on both channels. A rejection for metadata only needs no new build. The first App Store upload waits for the owner's explicit approval (task 12.5), like the first Mac release.

**Submit through the API (2026-12-11).** A seventh step, **submit** (`--approve submit`), replaces the manual steps of step 6. It runs `scripts/submit-appstore.py macos <bundle-id> <version> <build> <notes>`, with the bundle id from the archived app's Info.plist. The script waits until the build is processed, uses the editable macOS version or creates it, attaches the build, sets What's New to the notes file, and creates and submits a review submission. A version that the script creates gets the release type `MANUAL`, so the owner releases each approved version by hand. An existing version keeps its release type. Apple refuses What's New on the first version of a platform, so the script leaves it empty there. `--check` reads and changes nothing. The script uses the standard library only: it signs the ES256 token with `/usr/bin/openssl` and converts the DER signature to the raw form that JWS needs. It reads `ASC_KEY_ID`, `ASC_ISSUER_ID` and an optional `ASC_KEY_PATH` from `Config/appstore-api.local` in the main checkout, which git ignores. The default key path is `$HOME/.appstoreconnect/private_keys/AuthKey_<ASC_KEY_ID>.p8`, where Xcode's tools also look. The key is a Team key with the App Manager role, and it never goes into a repository or GitHub. The owner setup wizard has a stage for it. The script takes `ios` too, for the later iPhone release script.

## Review findings (2026-12-03)

An independent review of this change returned "Needs fixes". Each finding and where it is handled:

| Finding | Decision |
|---|---|
| The scan runs only where `core.hooksPath` is set | 2, 9, 18, 20 |
| The scan checks the working tree, not each pushed commit | 8 |
| Nothing checks that the shipped app can update | 18 (verify step, check after publish), risks |
| Which commit is cut | 2 |
| `check-public.sh` is written too late | tasks 3.2 and 5.1 |
| Personal path patterns, scratchpad paths in public files | 8, tasks 3.10 and 7.3 |
| Recordings by hash, more audio types | 8 |
| The stranger test and Xcode's credential helper | 4, task 7.4 |
| Worktrees lack ignored files | 3, 4, 18 |
| CI on macOS 27, updater compile check | 20 |
| A home for the updater unit tests | 11 |
| An `info:` file for the SU keys | 11 |
| Release state by version, build and SHA | 18 |
| `-allowProvisioningUpdates` changes the account | 18, 19 |
| Archives without recordings | 5 |
| `credits.py` fails today | 24 |
| Signed apps carry the team id and the legal name | Goals |
| Tests over all scenes | 6 |
| Minor findings | 1, 3, 7, 8, 10, 13, 17, 18, 21, 22, tasks |

Taken in a changed form:

- One list for `.gitignore`, the cut and the scan: the cut and the scan share `scripts/public-paths.txt`, and the scan checks `.gitignore` against it, because `.gitignore` must also name local files (decision 1).
- The owner's email in CI: the scan uses every author and committer email in the history, which covers the owner's own commits without guessing which commit is the owner's (decision 8).
- The key restore test: in a second macOS user account, so a bad backup cannot replace the key in use (decision 21).

A re-review then found two more problems, both fixed: the scan of the cut had no local files (decision 2, and `--commits` fails closed in decision 8), and the verify step could make a new key (decision 18 uses `generate_keys -p`). Its minor findings are in decisions 7, 8, 9, 20 and 21, and in tasks 7.4, 8.4 and 9.2. Task 9.2's menu order and toggle checks became hand checks, because that logic is AppKit and SwiftUI glue with nothing to test apart from the view.

## Risks / Trade-offs

- [The app ships with a public key that does not match the keychain key, so no update ever installs] → The verify step compares them before anything leaves the Mac. If a wrong key ships anyway, a Developer ID signed disk image can carry a key change (customization page).
- [The Sparkle private key is lost] → The tested backup from step 5. Failing that, key rotation through a Developer ID signed disk image, and the signed-feed fallback after 20 days (`SUSignedFeedFailureExpirationInterval`).
- [The `macos/<version>` tag has a slash, which lands in the download address] → The release goes out first as a pre-release, which `releases/latest` ignores, and the owner checks the addresses with `curl -I` before marking it latest.
- [A GitHub release for something other than the Mac app would become "latest" and break the feed] → AGENTS.md rule, and the release script's check.
- [The Downloader service misbehaves on macOS 27] → The network entitlement fallback (decision 12). Task 9.3 tests a full download.
- [GitHub retires the `xcode-27` runner label, or its image moves below macOS 27] → build-test detects the OS version and runs the lint only, and passes. A retired label leaves the job queued until GitHub cancels it, so the fix is a one-line label change (decision 20). public-scan runs on Linux and is not affected.
- [A web edit or a merged pull request skips the local hook] → CI's public-scan, required before merge, and GitHub push protection.
- [A gentle reminder is easy to miss] → That is the trade the owner asked for. Manual checks always work.
- [A quiet-time install relaunches the app while the user reaches for it] → The relaunch takes about a second and returns paused on the same Scene.
- [The update test in task 9.3 needs a feed that is not public] → A test-only feed URL setting and a server on this Mac, with a self-signed HTTPS certificate if plain HTTP is refused. Neither goes into a release build.
- [The owner's email and legal name are public] → The email in commit metadata is the owner's choice. The legal name in the Developer ID signature comes with any notarized app from an individual account. The scan keeps both out of every file.
- [The public repo's `main` moves before the cut is pushed] → Fast-forward only. If refused, the cut is made again on the new `main`.
- [The private copy falls behind] → The pre-push reminder. `tunerr-private` starts from a snapshot of the notes, and the old repo keeps their history up to the cut.
- [A backlog item gets lost in the move to issues] → The draft accounts for every item, and the owner approves it first.
- [A link gets committed by mistake] → The links are ignored, and the scan fails on any tracked symbolic link.
- [The private repo is large for plain git (about 500 MB)] → No file is near GitHub's 100 MB limit, and only the owner clones it.
- [A personal fact in prose passes every pattern] → The read-through in task 7.3, and the owner's own read before approval.
- [Two notary submissions per release take longer] → Usually minutes each, and the steps resume.
- [Sparkle gets into the App Store build, and App Review rejects it] → The App Store target lists no Sparkle package, and the verify step stops on any Sparkle part before the export (decision 25).
- [App Store Connect still asks for a 512 pt @2x icon in ICNS format] → The asset catalog holds it, and Apple names that check in ITMS-90236. If an upload is refused anyway, a macOS `AppIcon.appiconset` exported from Icon Composer is the fallback.
- [The App Store reviewer asks why the build has a hardened runtime or no network] → Both are allowed. The App Store build makes no network call.

## Migration Plan

The order in tasks.md is the plan: the prep work lands on `public-prep`, the owner sets up accounts and keys, the private repo goes up, a stranger's build is tested, `public-prep` merges into `v1`, the cut is made from that exact commit and scanned, the owner approves the first push and the GitHub protections, then the updater and the release scripts land in the public repo, and the owner approves the first Mac release and the first iPhone upload.

Rollback: before the first push, everything is local and can be thrown away. After it, a public repo can be made private or deleted, but anything published must count as seen. A bad Mac release is fixed with a new release with a higher build number. Sparkle never downgrades.


## Sources

Read on 2026-12-03.

- Sparkle basic setup (EdDSA keys, `generate_keys`, `generate_appcast`, distribution, testing): https://sparkle-project.org/documentation/
- Sparkle sandboxing (Installer and Downloader XPC services, entitlements, signing): https://sparkle-project.org/documentation/sandboxing/
- Sparkle customization (Info.plist keys, security settings): https://sparkle-project.org/documentation/customization/
- Sparkle gentle reminders: https://sparkle-project.org/documentation/gentle-reminders/
- Sparkle settings UI: https://sparkle-project.org/documentation/preferences-ui/
- Sparkle programmatic setup: https://sparkle-project.org/documentation/programmatic-setup/
- Sparkle publishing an update (`sign_update`, appcast items, minimum system version): https://sparkle-project.org/documentation/publishing/
- Sparkle 2.10.1 headers and tools: https://github.com/sparkle-project/Sparkle/blob/2.10.1/Sparkle/SPUUpdaterDelegate.h, https://github.com/sparkle-project/Sparkle/blob/2.10.1/Sparkle/SPUStandardUserDriverDelegate.h, https://github.com/sparkle-project/Sparkle/blob/2.10.1/generate_appcast/main.swift
- Sparkle 2.10.1 `generate_keys` options (`-p`, `-x`, `-f`): https://github.com/sparkle-project/Sparkle/blob/2.10.1/generate_keys/main.swift
- Sparkle releases: https://github.com/sparkle-project/Sparkle/releases
- GitHub runner images and labels, including `xcode-27`: https://github.com/actions/runner-images/blob/main/README.md and https://github.com/actions/runner-images/issues/15397
- Apple, Notarizing macOS software before distribution: https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution
- Apple, Customizing the notarization workflow (`notarytool`, keychain profile, stapling): https://developer.apple.com/documentation/security/customizing-the-notarization-workflow
- Apple, Creating distribution-signed code for macOS (archive and export, Developer ID): https://developer.apple.com/documentation/xcode/creating-distribution-signed-code-for-the-mac
- Apple, Packaging Mac software for distribution (`hdiutil`, signing a disk image): https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution
- Apple, Distributing your app for beta testing and releases: https://developer.apple.com/documentation/xcode/distributing-your-app-for-beta-testing-and-releases
- Apple, ITSAppUsesNonExemptEncryption: https://developer.apple.com/documentation/bundleresources/information-property-list/itsappusesnonexemptencryption
- Apple, Describing use of required reason API: https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api
- Apple, LSApplicationCategoryType: https://developer.apple.com/documentation/bundleresources/information-property-list/lsapplicationcategorytype
- App Store Connect icon check ITMS-90236 and Icon Composer icons, read on 2026-12-05: https://mjtsai.com/blog/2025/08/08/separate-icons-for-macos-tahoe-vs-earlier/ and https://github.com/jamesmittlerii/xyscope/pull/10
- Local tool help on Xcode 27.2, read on 2026-12-05: `xcodebuild -help` (`-allowProvisioningUpdates`, export options `method` `app-store-connect`, `destination`, `signingStyle`, `manageAppVersionAndBuildNumber`), and `xcrun assetutil --info` on the archived `Assets.car`.
- Local tool help on Xcode 27.2: `xcodebuild -help` (export options `method`, `destination`, `teamID`, `manageAppVersionAndBuildNumber`, and the authentication key flags), `xcrun notarytool store-credentials --help`, `xcrun stapler --help`.

## Implementation notes

- 9.1: `SUFeedURL` and `SUPublicEDKey` in `macOS/Info.plist` name the build settings `TUNERR_FEED_URL` and `SUPublicEDKey` of the `TunerrMac` target. The owner's public key goes into that `SUPublicEDKey` setting in `project.yml`, which stays empty until task 4.1 step 5, and a test build can set both on the command line without a change to `project.yml`.
- 9.3: The Downloader service worked on macOS 27.0.1, so the app keeps no network entitlement. In a sandboxed Release test build with its own bundle id, the throwaway key and a feed on `http://127.0.0.1`, only the Downloader process fetched the feed and the disk image, the install on quit and the quiet-time install with relaunch both succeeded, a disk image with one changed byte failed the EdDSA check, and a feed without its signature was rejected before any download. The test builds had no hardened runtime: with a local signature, library validation refuses `Sparkle.framework` ("different Team IDs"). The owner's Developer ID build signs both with one team, so the release keeps the hardened runtime. Not checked, and left to the owner in task 9.9: Install and Relaunch in Sparkle's window while a Scene plays, with the fade, the relaunch and the resume, because the agent could not click that window.
- 9.4: The update line sits at the top of the Tunerr menu, above the card. Task 9.6 lets the owner move it.
- 9.5: The 15 quiet minutes count from the later of two moments: when Sparkle hands over the downloaded update, and the last change of the sound or the menu. Tunerr checks every 30 seconds, so an install comes at most 30 seconds late.
- 10.2: Every Mac build links and embeds `Sparkle.framework`, so the verify step finds the updater by the undefined symbol `SPUStandardUpdaterController` (`nm -u`), which only the `TUNERR_UPDATES` code uses.
- 10.3: The tag step adds `core/<version>` when no tag names the `CoreVersion.current` of the release commit, and keeps its tag list in the state folder, so a failed push pushes the same tags again. The notarize step also makes and signs the disk image, as decision 17 orders it. `prepare` runs only while the `TunerrMac` version differs from `<version>`; to build a later commit of a prepared version, the owner removes its state folder, all but `appstore/`, as the script's message shows.
- Review fixes: Sparkle is pinned by `revision:` to ab7d71291238df6e0492143b120c9b696a35f603, the commit of the 2.10.1 tag, which is stricter than `exactVersion`. Before a relaunch, a playing Scene now pauses with its fade instead of closing, and a failed or cancelled install deletes the resume mark, so the Scene stays open and a later launch does not play by surprise.
- 25 (2026-12-05): an unsigned archive of `TunerrMacAppStore` held no Sparkle.framework, no XPC service and no SU key, and held the category, the encryption key, the privacy manifest and the 512 pt @2x icon. An ad hoc signed archive passed `check-mac-appstore-app.sh` with only the sandbox entitlement. A Release build of `TunerrMac` with `TUNERR_UPDATES` still held Sparkle.framework with both XPC services, the SU keys and the two mach-lookup names, and the check script refused it. With a local file that sets `TUNERR_UPDATES` for Release, `xcodebuild -showBuildSettings` showed no compilation condition for the App Store target in Release.
- Sparkle key account (owner, 2026-12-05): the owner's keychain already holds a Sparkle key of another app. Tunerr uses its own key under the account `tunerr`. The setup wizard and the release script pass `--account tunerr` to `generate_keys` and `generate_appcast`.
