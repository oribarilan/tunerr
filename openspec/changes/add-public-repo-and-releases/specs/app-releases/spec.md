# Spec Delta

## Purpose

Defines how the owner releases the Mac app through GitHub and the Mac App Store, and the iPhone app through App Store Connect, with three scripts, which steps stop for the owner's approval, and how versions, build numbers and tags change.

## ADDED Requirements

### Requirement: Approval stop for outward steps
Each step that sends data to Apple or GitHub, or makes a change that other people can see, SHALL stop unless the owner gives the approval flag for that step. Without the flag, the script SHALL print the exact command with the flag and SHALL exit with success. The outward steps are the notary submission, the App Store Connect upload, the tag push and the GitHub release.

#### Scenario: Notarization without approval
- **WHEN** the owner runs the Mac release script to the notarization step without the notarization flag
- **THEN** the script submits nothing, prints the command with the notarization flag, and exits

#### Scenario: One flag, one step
- **WHEN** the owner gives the notarization flag
- **THEN** the script notarizes, then stops before the tag push and prints the command for the tag push

### Requirement: Steps resume
A release script SHALL keep the state of each finished step for its version and build number, with the SHA of the release commit. A second run SHALL skip each finished step and continue at the first step that is not finished. It SHALL stop when `HEAD` differs from the recorded SHA.

#### Scenario: HEAD moved
- **WHEN** the owner made a new commit after the build step and runs the next step
- **THEN** the script stops and names the recorded SHA and the current `HEAD`

#### Scenario: Resume after notarization
- **WHEN** the notarization finished and the owner runs the script again with the tag flag
- **THEN** the script does not archive or notarize again and pushes the tag

### Requirement: Mac version bump
The Mac release script SHALL set `MARKETING_VERSION` of the `TunerrMac` target in `project.yml` to the new version and SHALL add 1 to its `CURRENT_PROJECT_VERSION`. It SHALL NOT change the iPhone target. The script SHALL NOT commit. It SHALL print the commit command for the owner.

#### Scenario: Bump to 1.1.0
- **WHEN** the Mac version is 1.0.0 with build 3 and the owner prepares release 1.1.0
- **THEN** the `TunerrMac` target shows version 1.1.0 and build 4, and the `Tunerr` target does not change

### Requirement: Core version with the release
When `Core/` changed since the newest `core/<version>` tag, or no such tag exists, a release script SHALL stop unless the owner passes the new core version as an argument. It SHALL write that version to `CoreVersion.current`.

#### Scenario: Core changed
- **WHEN** a file in `Core/Sources` changed since tag `core/1.0.0` and the owner prepares a Mac release
- **THEN** the script stops and asks for the argument with a new core version

### Requirement: Clean tree before the archive
A release script SHALL run only in the main checkout with `core.hooksPath` set, and SHALL archive only from a clean working tree in which the new version is committed. It SHALL stop when the release notes file for the version is missing. It SHALL run the recordings check, the lint and the core tests first, and SHALL stop when one fails. It SHALL stop when the manifest's commit is not on `main` of the private repository.

#### Scenario: Recordings commit not pushed
- **WHEN** the manifest pins a commit of the private repository that exists only on the owner's Mac
- **THEN** the script stops before the archive and names the commit

#### Scenario: Uncommitted change
- **WHEN** the working tree has an uncommitted change and the owner runs the build step
- **THEN** the script stops before the archive and names the changed file

### Requirement: Mac verify before outward steps
Before the notarization, the Mac release script SHALL check the exported app and SHALL stop on a mismatch. The app's `SUPublicEDKey` SHALL equal the public half of the keychain key. The updater SHALL be compiled in. The entitlements and the hardened runtime SHALL be set. The build number SHALL be greater than the newest published feed's version.

#### Scenario: Wrong public key
- **WHEN** the exported app holds a public key that differs from the keychain key
- **THEN** the script stops before the notarization, names both keys, and says to restore the key backup and never to change the app's public key

#### Scenario: No key in the keychain
- **WHEN** the keychain holds no Sparkle key
- **THEN** the script stops, makes no new key, and says to restore the key backup

#### Scenario: Build number not higher
- **WHEN** the newest published feed names build 7 and the exported app has build 7
- **THEN** the script stops before the notarization

### Requirement: Mac build and package
The Mac release script SHALL archive the Mac app with manual signing and the installed Developer ID certificate, and export it with the hardened runtime. It SHALL notarize and staple the app. It SHALL put the app in a disk image with a link to Applications, sign the disk image with Developer ID, and notarize and staple the disk image.

#### Scenario: Check the disk image
- **WHEN** the package step finished
- **THEN** `stapler validate` and `spctl` accept the disk image and the app in it

### Requirement: Mac update signature and feed
The Mac release script SHALL sign the disk image with the Sparkle EdDSA key from the owner's login keychain, and SHALL write a signed update feed with the release notes embedded. The script SHALL read no private key from a file in the repository.

#### Scenario: Feed for 1.1.0
- **WHEN** the feed step finished for version 1.1.0
- **THEN** the feed names version 1.1.0, its build number, the minimum macOS version, the download address in the GitHub release, and a valid EdDSA signature

### Requirement: Release notes
Each Mac release SHALL have a release notes file for its version in the repository, outside the sources that the Mac app bundles. The same text SHALL go into the update feed and the GitHub release.

#### Scenario: Missing notes
- **WHEN** the owner runs the build step for 1.1.0 and the notes file for 1.1.0 is missing
- **THEN** the script stops and names the missing file

### Requirement: Mac tag and draft release
With the tag flag, the Mac release script SHALL create the tag `macos/<version>` on the recorded release commit and push only that tag. With the release flag, it SHALL create a draft release for that tag in https://github.com/oribarilan/tunerr with the disk image, the feed and the release notes. The owner SHALL publish it by hand, first as a pre-release and then as the latest release.

#### Scenario: Draft release created
- **WHEN** the owner gives the release flag for 1.1.0
- **THEN** a draft release `macos/1.1.0` holds the disk image and the feed, and Mac users get no update before the owner publishes it

### Requirement: iPhone version bump
The iPhone release script SHALL set `MARKETING_VERSION` of the `Tunerr` target to the new version and SHALL add 1 to its `CURRENT_PROJECT_VERSION` for each upload. It SHALL NOT change the Mac target. Xcode SHALL NOT change the build number during the export.

#### Scenario: Second upload of one version
- **WHEN** build 5 of iPhone version 1.0.1 was uploaded and the owner prepares another upload of 1.0.1
- **THEN** the `Tunerr` target shows version 1.0.1 and build 6

### Requirement: Check after publish
After the owner publishes a Mac release, the owner SHALL download its disk image, open the app from it and run Check for Updates. The app SHALL report that it is up to date.

#### Scenario: Fresh download
- **WHEN** the owner opens Tunerr 1.1.0 from the published disk image and picks Check for Updates…
- **THEN** the update window states that Tunerr is up to date

### Requirement: Account changes need a flag
A release script SHALL NOT let Xcode change signing assets in the Apple developer account without its own approval flag. The Mac release SHALL use the installed Developer ID certificate with manual signing.

#### Scenario: Missing iPhone profile
- **WHEN** the iPhone archive needs a provisioning profile that is not installed
- **THEN** the script stops and prints the command with the provisioning flag

### Requirement: iPhone archive and upload
The iPhone release script SHALL archive the iPhone app and export a signed App Store package to a local folder. With the upload flag, it SHALL upload that package to App Store Connect. The owner SHALL send the build to TestFlight testers and to App Review in App Store Connect.

#### Scenario: Export without upload
- **WHEN** the owner runs the iPhone release script without the upload flag
- **THEN** the script writes the package to the local folder, uploads nothing and prints the upload command

### Requirement: iPhone tag
With the tag flag, the iPhone release script SHALL create the tag `ios/<version>` on the commit of the build that the owner sends to App Review, and push only that tag.

#### Scenario: Tag after App Review submission
- **WHEN** the owner sent build 6 of 1.0.1 to App Review and runs the tag step with the tag flag
- **THEN** the tag `ios/1.0.1` points to the commit of build 6

### Requirement: Core tag
When a release changed the core version, the release script SHALL create the tag `core/<version>` with the app tag, under the same tag flag.

#### Scenario: Core tag with a Mac release
- **WHEN** release 1.1.0 changed the core version to 1.1.0 and the owner gives the tag flag
- **THEN** the script pushes the tags `macos/1.1.0` and `core/1.1.0`

### Requirement: Approval before the first release
The first Mac release and the first iPhone upload SHALL happen only after the owner gives an explicit approval for that release in the session.

#### Scenario: First Mac release
- **WHEN** the Mac release script is ready for the first draft release
- **THEN** no release is created until the owner approves the first release

### Requirement: Mac App Store build without Sparkle
The Mac App Store build SHALL hold no part of the update framework: no framework, no XPC service, no link from the executable, no update key in its Info.plist and no mach-lookup exception in its entitlements. It SHALL have no update menu item and no update options. The Developer ID build SHALL keep the update framework.

#### Scenario: Archive for the App Store
- **WHEN** the owner archives the Mac App Store build
- **THEN** the app bundle holds no Sparkle.framework, no XPC service and no SU key

#### Scenario: Developer ID build unchanged
- **WHEN** the owner builds the Developer ID Mac app in Release with the local signing file
- **THEN** the app holds Sparkle.framework with its XPC services and the SU keys

### Requirement: Mac App Store review content
The Mac App Store build SHALL be sandboxed. It SHALL hold the app category, `ITSAppUsesNonExemptEncryption` set to NO, a privacy manifest with the required-reason APIs that the Mac app uses, and the 512 pt @2x app icon.

#### Scenario: Review keys in the archive
- **WHEN** the owner archives the Mac App Store build
- **THEN** the app bundle holds the category, the encryption key, the privacy manifest and the 512 pt @2x icon, and its entitlements hold only the sandbox

### Requirement: Mac App Store verify before the upload
Before the export and the upload, the Mac App Store release script SHALL check the archived app and SHALL stop with a non-zero exit when it holds a part of the update framework or lacks a part that review needs. It SHALL stop when the app's version or build number differs from `project.yml`.

#### Scenario: Sparkle in the archive
- **WHEN** the archived App Store app holds Sparkle.framework
- **THEN** the script stops before the export, names the Sparkle part, and uploads nothing

### Requirement: Mac App Store upload
The Mac App Store release script SHALL archive the Mac App Store build, export a signed App Store package to a local folder, and upload the archive to App Store Connect only with the upload flag, signed in through Xcode's Accounts settings. Xcode SHALL NOT change the build number during the export. The script SHALL submit the build for review only with the submit flag, as "Mac App Store submit" states. The owner SHALL release the approved version by hand in App Store Connect.

#### Scenario: No upload flag
- **WHEN** the owner runs the Mac App Store release script without the upload flag
- **THEN** the script writes the package to the local folder, uploads nothing, prints the command with the upload flag and exits with success

#### Scenario: Failed step
- **WHEN** a step of the Mac App Store release script fails
- **THEN** the script stops with a non-zero exit and does not mark the step as finished

### Requirement: Mac App Store submit
After the upload, and only with the submit flag, the Mac App Store release script SHALL submit the build for review through the App Store Connect API: it SHALL wait until the build is processed, attach it to the macOS version, set What's New from the release notes and submit the version. A version that the script creates SHALL have the manual release type. The owner's API key SHALL stay outside every repository and GitHub, named by a local file that git ignores.

#### Scenario: No submit flag
- **WHEN** the upload is finished and the owner runs the Mac App Store release script without the submit flag
- **THEN** the script submits nothing, prints the command with the submit flag and exits with success

#### Scenario: Submit flag
- **WHEN** the upload is finished and the owner runs the Mac App Store release script with the submit flag
- **THEN** the script submits the macOS version with the uploaded build for review, and a later run does not submit it again

#### Scenario: New version
- **WHEN** App Store Connect has no macOS version of the release version
- **THEN** the script creates it with the manual release type before it submits it

### Requirement: One Mac version on both channels
The Developer ID build and the Mac App Store build SHALL take the version and the build number from the `TunerrMac` target. A Mac release SHALL ship one release commit with one version and one build number on both channels. The Mac App Store release script SHALL run the prepare step of the Mac release script for a new version, and SHALL stop when the Developer ID release of the same version and build recorded another commit.

#### Scenario: Prepare from the App Store script
- **WHEN** the Mac version is 1.1.0 with build 2 and the owner runs the Mac App Store release script for 1.2.0
- **THEN** the `TunerrMac` target shows version 1.2.0 and build 3, and the script builds nothing

#### Scenario: Another commit than the Developer ID release
- **WHEN** the Developer ID release of 1.1.0 build 2 recorded one commit and `HEAD` is another
- **THEN** the Mac App Store release script stops before the archive

### Requirement: Developer ID release on the App Store commit
The Mac release script SHALL stop when the Mac App Store release of the same version and build recorded another commit.

#### Scenario: Another commit than the Mac App Store release
- **WHEN** the Mac App Store release of 1.1.0 build 2 recorded one commit and `HEAD` is another
- **THEN** the Mac release script stops before the archive

### Requirement: Approval before the first Mac App Store upload
The first Mac App Store upload SHALL happen only after the owner gives an explicit approval for it in the session.

#### Scenario: First upload
- **WHEN** the Mac App Store release script is ready for its first upload
- **THEN** nothing is uploaded until the owner approves the first upload
