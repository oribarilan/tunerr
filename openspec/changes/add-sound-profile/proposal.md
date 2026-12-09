# Proposal

## Why

People need different sound for the same Purpose. The research in `research/reports/Onboarding questionnaire design.md` and `research/reports/Listening targets and tuning defaults.md` found that sound sensitivity, sleep trouble, a noisy bedroom, voices at work, ringing in quiet rooms and a baby in the room each change what a scene should do. None of them needs its own Purpose. A few optional questions about sound and situation can set better defaults, if the app never asks for a diagnosis and keeps the answers on the phone.

The owner decided (2026-11-29): build the profile step by step, on the first use of each Purpose. Ask only the questions for that Purpose that have no answer yet. Every question and every sheet can be skipped. The user can return to the questions in Settings. The "Gentle" switch from the first research report goes away as a separate setting; its parts come from the answers.

## What Changes

- Add a setup sheet that opens the first time the user starts a scene with each Purpose, before the scene starts. It shows two to five yes/no questions, chosen from seven questions and two follow-ups, about sound and situation. A question that has an answer does not show again.
- Map answers to named sound switches: Softer sound, Quieter start, Hide people sounds, Baby room, Longer Sleep timer, Steady first and Quieter Focus. Calming switches turn on at once.
- Offer, but never apply, any change that adds sound, raises a level or plays all night: a low all-night sound, a Noise trial for Focus, and steady noise to cover voices.
- Show a recap after the sheet, in sound terms, with Undo on each line.
- Add a Sound setup page in Settings to see and change every answer and switch, and to clear all answers.
- Add one-time cautions for ringing, sleep trouble and a baby room, and a short "not a medical device" line in About.
- Mark each scene as steady or not, and mark sharp Elements (thunder, pops, gulls), so switches can act on them.
- Keep the answers on the device only.

Out of scope for this change:

- Any question about a diagnosis or a named condition, and any score.
- Analytics or any data that leaves the device, including drop-off counts for the sheet.
- Export of the answers.
- A fade to a low bed instead of silence at the end of the Sleep timer.
- A question about a shared bedroom or headphones.
- A loud noise default for Focus.
- Learning taste from play history. A later change can add it.

## Capabilities

### New Capabilities

- `profile`: the setup sheets, the questions and their wording, the switches that the answers set, the offers, the recap, the Sound setup page, re-checks, cautions, the word rules, the scene marks that the switches use, and local storage of the answers.

### Modified Capabilities

None. The capabilities of the earlier changes are not archived yet. This change adds to them through `profile`, and tasks 1.2 to 1.4 align their text.

## Impact

- New Swift code in the app target for the sheet, the recap, the Sound setup page and the answer store.
- A profile layer in the `Conductor` target of `Core/` between the scene defaults and the user's changes.
- New fields in every `prototypes/scenes/<id>/scene.json`: `steady` per scene and `sharp` per Element.
- No new network use. The App Privacy label stays "Data Not Collected".
- Depends on `add-scene-engine-and-forest` and `add-scene-finder-and-library`. Apply it after both are archived.
