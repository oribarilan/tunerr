# Design

## Context

This change builds on `add-scene-engine-and-forest` (the engine, the Purposes and the player) and `add-scene-finder-and-library` (Home, the finder, Settings, the sleep timer and SwiftData storage). Apply it after both are archived. The evidence and the source of every question, mapping and wording rule are in `research/reports/Onboarding questionnaire design.md`. The numbers for Softer sound come from edit 12 of `research/reports/Listening targets and tuning defaults.md`, without its scene hiding, which moves to Hide people sounds.

## Goals / Non-Goals

**Goals:**

- Better first sound for people with different needs, with no diagnosis question.
- Every effect of an answer is visible, can be undone, and never surprises the user with louder or longer sound.
- Nothing leaves the phone.

**Non-Goals:**

- Learning taste from play history.
- Any measurement of how many users finish the sheet. Test the sheet with TestFlight testers instead.
- A medical or therapy feature.

## Decisions

### 1. Answers, switches and playback are separate

Store answers as values (yes, no, a follow-up choice, or none). A pure function turns answers into switch states. A switch that the user sets by hand is stored as an override and wins over the function. The engine sees only switch states, through a profile layer that sits between the scene defaults with the Purpose and the user's own changes. This keeps the mapping testable without UI and lets a later change alter the mapping without migrating answers.

Alternative: store the switches only. Rejected, because the Sound setup page must show the answers, and a later mapping change could not reach users who already answered.

### 2. Storage

Keep the answers, overrides and re-check dates in a small local store that is not part of the CloudKit-capable SwiftData container from the finder change. Use a separate SwiftData `ModelConfiguration` with `cloudKitDatabase: .none`, in a file that sets `isExcludedFromBackup`. Apple guideline 5.1.3(ii) bans health information in iCloud, and the guideline is silent on device backup, so exclude the file to be safe.

Alternative: `UserDefaults`. Simple, but it is backed up and needs a required-reason entry in the privacy manifest.

### 3. Calming changes apply, stimulating ones are offered

A short screen is wrong for about two in three "yes" answers at a 10% base rate. A wrong calming switch only makes the sound calmer or hides three scenes. A wrong noise boost harms focus, and all-night sound can reduce REM sleep. So switches that remove or soften sound turn on at once, and changes that add sound, raise a level or extend play are one-time offers.

### 4. Sheets per Purpose, questions once

The sheet opens on the first pick of each Purpose. It shows that Purpose's questions that have no answer, so a skipped question can come back on the next Purpose's first pick, and an answered one never does. Each sheet opens once. This follows the owner's decision of 2026-11-29.

### 5. Words

Questions ask about sound and situation. Recap lines describe the sound. Code names follow the switch names (`softerSound`, `hidePeopleSounds`), never a condition. Under the EU MDR, the maker's statements set the intended purpose, and public code and docs are statements.

## Risks / Trade-offs

- [The mappings are inferred, not tested] → Mark them provisional. Ask TestFlight testers to describe what changed and whether it helped.
- [A user who skips everything gets no benefit] → The Sound setup page stays available, and the app works fully without answers.
- [Hide people sounds removes the whole Urban kind under some Purposes] → All scenes still shows every scene, and the recap line has Undo.
- [Re-check intervals are guesses] → Each re-check is a dismissible card that shows once.

## Open Questions

- Which scenes are steady is inferred. The owner's answers to the listening round `prototypes/assessment/rounds/2026-11-29-tuning.json` confirm it.
- The sheet opens on the first scene start of each Purpose, because Horizon has no Purpose pick step. It delays that first sound by one sheet, which has Skip at the top.
- The research suggests the Sleep timer end could fade to a low bed for people who hear ringing in quiet rooms. It is out of scope here.
