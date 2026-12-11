# Spec Delta

## Purpose

Defines the public Tunerr repository and its licenses. Also defines how the owner makes its first history, which scan must pass before a push, and how a clone without the private recordings builds and tests.

## ADDED Requirements

### Requirement: Public repository content
One allow list in the repository SHALL name the paths that may be public. The public repository SHALL hold the source code of the iPhone app, the Mac app and the core. It SHALL also hold the UI tests, the scene files, the rendered music audio, the tools, the scripts, the specs and `AGENTS.md`. It SHALL hold `prototypes/music/` and `prototypes/techno/`, because `tools/music-render` reads them. It SHALL NOT hold the recorded audio or any other prototype folder.

#### Scenario: Files of a fresh clone
- **WHEN** a person clones the public repository
- **THEN** the clone holds `Core/`, `iOS/`, `macOS/`, `TunerrUITests/`, `Resources/Scenes/`, the six music folders in `Resources/Audio/`, `tools/` and `scripts/`
- **AND** the clone holds no folder of a recorded scene in `Resources/Audio/`

### Requirement: Private notes and prototypes stay out
The public repository SHALL NOT hold `backlog.md`, `research/`, `showcases/` or a prototype folder other than `prototypes/music/` and `prototypes/techno/`. The private repository `tunerr-private` SHALL hold `research/` and `showcases/` under `notes/` and the prototypes under `prototypes/`, without build folders.

#### Scenario: Notes after the cut
- **WHEN** the owner works in the public clone and changes a file in `research/`
- **THEN** the public `git status` shows no change, and the change shows in the private checkout

### Requirement: Private copy stays current
In the owner's public clone, a checkout of `tunerr-private` SHALL live in a folder that git ignores. Links SHALL keep the old paths of the notes and the private prototypes working. The public pre-push hook SHALL remind the owner when the private checkout has uncommitted or unpushed changes, and SHALL NOT block the push for it.

#### Scenario: Unpushed note
- **WHEN** the owner changed a file in `showcases/` and pushes the public repository
- **THEN** the hook prints a reminder about the private checkout and the push continues

### Requirement: Fresh public history
The public history SHALL start with the owner's existing "Initial commit" on GitHub. The next commit SHALL come from the current tree, not from the current history, and SHALL replace the initial `README.md` with the project's README. No commit of the public repository SHALL contain a recorded audio file. The current private history SHALL stay unchanged on the owner's Mac, and the owner's local repository SHALL NOT get the public repository as a remote.

#### Scenario: Cut on top of the initial commit
- **WHEN** the owner pushes the public cut
- **THEN** `main` on GitHub holds "Initial commit" and one commit after it, and the push is a fast-forward with no force

#### Scenario: History holds no recordings
- **WHEN** a person searches all commits of the public repository for files in the folders of the nine recorded scenes
- **THEN** the search finds no file

#### Scenario: Private history stays
- **WHEN** the public repository exists
- **THEN** the owner's local repository holds the same commits and branches as before

### Requirement: Pre-publish scan of each pushed commit
Before each push, a scan SHALL check every commit that the remote does not have yet, each from its own tree in git objects. It SHALL fail on a key, a token, a password, a certificate, a provisioning profile, the team id or the owner's email in a file. It SHALL also fail on a home or temporary folder path, a recorded audio file, a private note, a private prototype, a tracked symbolic link, an archive that the allow list does not name and a path outside the allow list.

#### Scenario: File added and removed again
- **WHEN** one pushed commit adds a recording and a later pushed commit removes it
- **THEN** the scan fails and names the first commit and the path

#### Scenario: Ignored local files
- **WHEN** the working tree holds the ignored private checkout and the ignored recordings, and the pushed commits hold neither
- **THEN** the scan passes

#### Scenario: Email in a file
- **WHEN** a pushed commit adds a file that holds the owner's email
- **THEN** the scan fails and names the commit, the file and the line

### Requirement: Scan of commit and tag messages
The scan SHALL check the message of each pushed commit and of each pushed annotated tag for the personal paths, the team id and the private strings. It SHALL NOT fail on the email in a message, because sign-off lines carry it as public metadata.

#### Scenario: Path in a commit message
- **WHEN** a pushed commit's message holds a real path in the agent's temporary folder
- **THEN** the scan fails and names the commit and the line of the message

### Requirement: Recordings found by content
The scan SHALL fail on a tracked file whose SHA-256 is in the recordings manifest, under any name. It SHALL fail on an audio file of type mp3, wav, aif, aiff, flac, ogg, caf, m4a, aac, mp4 or opus outside the six music folders.

#### Scenario: Renamed recording
- **WHEN** a pushed commit adds a recorded clip under the name `Core/Tests/fixture.bin`
- **THEN** the scan fails, because the file's SHA-256 is in the manifest

### Requirement: Personal paths from the running account
The scan SHALL build its path patterns at run time from the login name and the home folder, including the flattened form with dashes that agent tools use in folder names. It SHALL also fail on real paths in the agent's temporary folders under `/private/tmp/`, in `/var/folders/` and under `~/`, except the exact entries in a committed allow file. A pattern SHALL need a real path segment, so a placeholder in angle brackets SHALL NOT count as a finding.

#### Scenario: Scratchpad path in a task file
- **WHEN** a pushed commit adds a line with a real path in the agent's temporary folder under `/private/tmp/`
- **THEN** the scan fails and names the file and the line

### Requirement: Scan needs its local data
For a push to `oribarilan/tunerr` and for a check of a commit range, the scan SHALL stop with an error when gitleaks, the local signing file or the local pattern file is missing. For a push to another remote, it SHALL run every check that needs no local data and SHALL state which checks it skipped.

#### Scenario: Worktree without local files
- **WHEN** the owner pushes to `oribarilan/tunerr` from a worktree and the main checkout has no local signing file
- **THEN** the scan stops with an error that names the missing file

### Requirement: Scan is enforced
Every clone that the owner pushes from SHALL have `core.hooksPath` set to `.githooks`. The release scripts SHALL refuse to run when it is not set. The CI SHALL run every scan check that needs no local data on each push and pull request. The scan SHALL NOT block a push for the author identity of a commit.

#### Scenario: Hooks not set
- **WHEN** the owner runs a release script in a clone without `core.hooksPath`
- **THEN** the script stops and prints the command that sets it

#### Scenario: Contributor commits
- **WHEN** the owner pushes a merged pull request with commits by another author
- **THEN** the scan does not fail for the author

### Requirement: GitHub protection
After the owner's approval, the public repository SHALL have secret scanning with push protection, and SHALL require the CI checks to pass before a pull request merges into `main`.

#### Scenario: Pull request with a failing scan
- **WHEN** a pull request adds a file with a home folder path
- **THEN** the CI scan fails and GitHub blocks the merge

#### Scenario: Scan script holds no personal data
- **WHEN** a person reads the scan script in the public repository
- **THEN** the script holds no team id and no email

### Requirement: No push before approval
The first push to the public repository SHALL happen only after the audio split is complete and the pre-publish scan passes. The owner SHALL give an explicit approval for that push.

#### Scenario: Scan fails
- **WHEN** the scan finds a home folder path in a plan file
- **THEN** no push happens until the path is removed and the scan passes

### Requirement: Code license
The public repository SHALL hold a `LICENSE` file with the exact text of the Mozilla Public License 2.0, so that GitHub detects it as MPL-2.0. The MPL 2.0 SHALL cover every file of the repository except the rendered music audio, which `AUDIO-LICENSE` covers, and the app icon. A `NOTICE` file SHALL state that the name Tunerr and the app icon are licensed under neither the MPL 2.0 nor CC0, and that the repository owner holds them. The icon file SHALL stay in the public repository.

#### Scenario: License file
- **WHEN** a person opens the repository root
- **THEN** a `LICENSE` file holds the Mozilla Public License 2.0, and a `NOTICE` file states that neither the MPL 2.0 nor CC0 covers the name Tunerr or the app icon

### Requirement: Rendered music license
One `AUDIO-LICENSE` file at the repository root SHALL give the license of the rendered music audio in the six music folders: lofi, lounge, techno, jam, kalimba and drift. That license SHALL be CC0 1.0. The note SHALL state that the recorded audio is not in the repository and keeps its own licenses.

#### Scenario: License of a music file
- **WHEN** a person asks which license covers `Resources/Audio/lofi/bass-33.caf`
- **THEN** `AUDIO-LICENSE` names CC0 1.0 for the six music folders

### Requirement: Recording credits stay public
`CREDITS` and `Resources/credits.json` SHALL stay in the public repository and SHALL list every recording with its title, author, license and source URL. A released app SHALL show the same list on its Credits screen, because the 15 CC BY recordings need attribution.

#### Scenario: CC BY credit in a release
- **WHEN** a person opens Credits in a released Mac app
- **THEN** each CC BY recording shows its author, its license and a link to its Freesound page

### Requirement: Private repository documented
The public `AGENTS.md` and `CONTRIBUTING.md` SHALL each have a section about the private repository. The section SHALL state what it holds, why it is private, what a contributor without access gets, how a maintainer with access fetches the recordings, and that no repository holds a secret. `AGENTS.md` SHALL use the ASD-STE100 style. `CONTRIBUTING.md` SHALL use plain prose for people.

#### Scenario: Contributor without access
- **WHEN** a contributor without access reads the private repository section of `CONTRIBUTING.md`
- **THEN** the section states that the app builds, the recorded scenes are hidden, the music scenes work, and which tests skip and why

#### Scenario: Why the recordings are private
- **WHEN** a person reads the private repository section of `AGENTS.md`
- **THEN** the section states that the recordings are other people's work under CC0 and CC BY, and that the project does not publish them as source, also where the license would allow it

### Requirement: Contributor guide
The public repository SHALL hold `CONTRIBUTING.md`. It SHALL tell people how to report a bug and suggest an idea through the issue templates in `.github/ISSUE_TEMPLATE/`, and SHALL state that Tunerr takes no pull requests and that a fork is welcome under the licenses. It SHALL hold the commands to build both apps and run the core tests, and SHALL state the lint rule. `AGENTS.md` SHALL keep the full list of commands. It SHALL name the licenses: the Mozilla Public License 2.0 for everything except the music audio, CC0 for the music audio, the name and the icon held by the owner as `NOTICE` states, and the recordings under their own licenses.

#### Scenario: Report a bug
- **WHEN** a person wants to report a bug
- **THEN** `CONTRIBUTING.md` links the bug template, and the template asks what happened, which app, the device, the system version and the Tunerr version

#### Scenario: Offer a change
- **WHEN** a person wants to add a scene
- **THEN** `CONTRIBUTING.md` tells them that Tunerr takes no pull requests, that an idea issue is the way to suggest it, and that they can fork the code under the licenses

### Requirement: Product README
`README.md` SHALL open with the app icon, the name, the tagline "Silence is overrated.", a link to the website and an animated image of the app. It SHALL say what the app does, where to get it, where to send feedback and which licenses apply. It SHALL link `CONTRIBUTING.md` for the build. The images that only the README shows SHALL live in `.github/readme/`.

#### Scenario: First visit
- **WHEN** a person opens the repository on GitHub
- **THEN** the README shows the icon, the name, the tagline and the app before any build command

### Requirement: No personal data in public docs
`README.md`, `AGENTS.md` and `CONTRIBUTING.md` SHALL hold no personal detail of the owner and no team id. The pre-publish scan SHALL check them like every other file.

#### Scenario: Scan of the contributor guide
- **WHEN** the owner runs the scan after a change to `CONTRIBUTING.md`
- **THEN** the scan passes only if the file holds no email, no home folder path and no team id

### Requirement: Backlog as public issues
Each open item of `backlog.md` SHALL become one issue on the public repository, and `backlog.md` SHALL be in neither repository. Items that are done or no longer apply SHALL be dropped, and duplicates SHALL be merged. No issue and no label SHALL be created before the owner approves the draft and gives an explicit OK.

#### Scenario: Draft before creation
- **WHEN** the issue draft is ready and the owner has not approved it
- **THEN** no issue and no label exists on the public repository from this migration

#### Scenario: Every item accounted for
- **WHEN** the owner reviews the draft
- **THEN** each item of `backlog.md` shows as an issue entry, as part of a merged entry, or as dropped with a reason

### Requirement: Issue style
Each issue SHALL have a title that a person scans in one line and a body of a few plain sentences that says what is wrong or wanted and why. An issue SHALL hold no internal ledger words, no personal detail and no team id. Each issue SHALL use only the labels `bug`, `scene`, `mac`, `ios`, `audio`, `tooling` and `test-flake`.

#### Scenario: Flaky test item
- **WHEN** the backlog item about a test that fails only in the full run becomes an issue
- **THEN** the issue has a short plain title, a body of a few sentences, and the label `test-flake`

### Requirement: Agents file issues only on request
The public `AGENTS.md` SHALL tell agents to file new side items as GitHub issues in the issue style, not in a backlog file. It SHALL tell agents never to create an issue without the owner's request.

#### Scenario: Agent finds a side item
- **WHEN** an agent finds a problem outside its task and the owner did not ask for an issue
- **THEN** the agent drafts the issue text in its report and creates no issue

### Requirement: Third-party notices
A released Mac app SHALL show the license notice of each bundled third-party framework on its Credits screen. The public repository SHALL list the same notices.

#### Scenario: Sparkle notice
- **WHEN** a person opens Credits in a released Mac app
- **THEN** the Credits screen shows the Sparkle license notice

### Requirement: Build without the recordings
A clone without access to the recordings SHALL build both apps and SHALL pass the lint and the core tests. A test of one recorded scene SHALL skip and SHALL name the fetch script in its skip note. A test over several scenes SHALL drop only the recorded scenes, so that the music scenes and Noise still run.

#### Scenario: Stranger runs the tests
- **WHEN** a person without access to the recordings runs `swift test --skip tenMinutes` in `Core/`
- **THEN** the tests pass, each skipped test names the fetch script, and the bundled-scene tests still run for the music scenes and Noise

### Requirement: Continuous integration without secrets
On each push and each pull request, the public repository SHALL run the lint, the core tests and the scan checks that need no local data on the new commits. It SHALL scan the whole history once a week, and SHALL flag every change to the scan's own rule files. It SHALL also make a Release build of the Mac app with the updater compiled in. The workflow SHALL use no secret and SHALL NOT fetch the recordings.

#### Scenario: Pull request from a stranger
- **WHEN** a stranger opens a pull request
- **THEN** the workflow runs the lint and the core tests without the recordings and without secrets

### Requirement: Signing data outside git
No file in any repository, the private one included, SHALL hold the team id, a certificate, a provisioning profile, notary credentials, an App Store Connect key or the Sparkle private key. Release signing SHALL read the team id from a local settings file that git ignores. A build without that file SHALL sign the apps to run locally and SHALL have no updater.

#### Scenario: Build without the local file
- **WHEN** a person builds the Mac app without the local signing file
- **THEN** the build signs the app to run locally and succeeds
