# Spec Delta

## Purpose

Defines the sound profile: optional questions about sound and situation that set the user's sound defaults, the switches that the answers set, the offers, the recap, and how the user sees, changes or clears answers. Answers describe sound and situation, never a condition, and stay on the device. The answer-to-sound mappings, the follow-up wording and the re-check intervals are inferred from research and are provisional until TestFlight testing.

## ADDED Requirements

### Requirement: Setup sheet per Purpose
The first time the user starts a scene with each Purpose, the app SHALL show the setup sheet for that Purpose before the scene starts. The sheet SHALL show only the questions for that Purpose that have no answer. When every question for that Purpose has an answer, the scene SHALL start with no sheet. The app SHALL show the sheet for each Purpose at most once.

#### Scenario: First Sleep pick
- **WHEN** the user starts a scene with Sleep for the first time and has answered no questions
- **THEN** the setup sheet shows questions 1, 2, 3, 4 and 7 before the scene starts

#### Scenario: Shared question already answered
- **WHEN** the user answered questions 1 and 7 on the Sleep sheet and then starts a scene with Relax for the first time
- **THEN** the scene starts with no sheet

#### Scenario: Skipped question asked again
- **WHEN** the user left question 1 with no answer on the Focus sheet and then starts a scene with Relax for the first time
- **THEN** the Relax sheet shows question 1 and question 7

#### Scenario: Second Sleep pick
- **WHEN** the user starts a scene with Sleep for the second time
- **THEN** no sheet opens, even if some Sleep questions have no answer

### Requirement: Shared questions
Every sheet SHALL include these questions when they have no answer, in this order:
1. "Do some sounds bother you more than they seem to bother other people?" Yes / No. Shown for Relax, Focus and Sleep.
1a. Only after Yes to 1: "Which ones? Choose any." Loud sounds / Sudden sounds / Sounds people make, like chewing or tapping / Busy, changing sound.
7. "Do you hear ringing or buzzing in your ears that bothers you when it's quiet?" Yes / No. Shown for Relax and Sleep, last on the sheet.

#### Scenario: Focus sheet
- **WHEN** the user starts a scene with Focus for the first time and has answered no questions
- **THEN** the sheet shows question 1 first, and does not show question 7

### Requirement: Sleep questions
The Sleep sheet SHALL include these questions when they have no answer, after question 1 and in this order:
2. "Does a baby sleep in the room where you'll play sounds?" Yes / No.
3. "Is sleep often hard for you?" Yes / No.
3a. Only after Yes to 3: "What's harder?" Falling asleep / Staying asleep / Both.
4. "Is it noisy where you sleep, like traffic, neighbours or snoring?" Yes / No.

#### Scenario: Baby question second
- **WHEN** the Sleep sheet opens with no answers
- **THEN** question 2 comes right after question 1

### Requirement: Focus questions
The Focus sheet SHALL include these questions when they have no answer, after question 1 and in this order:
5. "Does steady background sound help you focus?" Helps / Gets in my way / Not sure.
6. "Can you hear people talking where you work or study?" Yes / No.

#### Scenario: Not sure
- **WHEN** the user answers Not sure to question 5
- **THEN** no switch changes and no offer appears

### Requirement: Sheet layout
All rows of a sheet SHALL be on one scrolling page. Each question SHALL be a row of answer buttons, and the sheet SHALL NOT use sliders. A follow-up SHALL appear under its question, on the same sheet, only after Yes. When the user changes the answer to No, the follow-up SHALL disappear and its answer SHALL be cleared.

#### Scenario: Follow-up appears
- **WHEN** the user taps Yes on question 3
- **THEN** "What's harder?" appears under it on the same sheet

#### Scenario: Follow-up removed
- **WHEN** the user taps Yes on question 3, picks Both, and then taps No on question 3
- **THEN** "What's harder?" disappears and its answer is cleared

### Requirement: Optional answers
The sheet title SHALL be "A few optional questions to set up" followed by the Purpose name. The sheet SHALL show a Skip button at the top, a Done button at the bottom and the line "Used only to set up your sounds. Stays on this iPhone." No answer SHALL be preselected. A question with no answer SHALL change nothing. Skip SHALL close the sheet and keep any answers already given on it. The app SHALL work fully with no answers.

#### Scenario: Skip the whole sheet
- **WHEN** the user taps Skip on the Sleep sheet with no answers
- **THEN** the scene starts and every Sleep default is unchanged

#### Scenario: Skip one question
- **WHEN** the user answers questions 1, 2, 3 and 4 on the Sleep sheet, leaves question 7 with no answer and taps Done
- **THEN** the four answers apply and question 7 stays unanswered

### Requirement: Switches
Answers SHALL change sound only through the named switches in this spec. A switch SHALL turn on when the user closes the sheet, or changes the answer on the Sound setup page. Sudden sounds and Busy, changing sound in 1a SHALL add nothing beyond Softer sound, and SHALL be stored for a later change.

#### Scenario: No other effect
- **WHEN** the user answers No to every question
- **THEN** every sound default is the app default

### Requirement: Softer sound
Yes to question 1 SHALL turn on Softer sound. With it, Dial targets SHALL move at most 25% of full size, Dials SHALL take at least 60 seconds to reach a new target, event peaks SHALL stay within about 3 dB of the bed, sharp Elements SHALL NOT play, and Sleep SHALL settle over 10 minutes.

#### Scenario: Sudden sounds off
- **WHEN** Softer sound is on and the user plays Rain storm with Relax
- **THEN** Thunder does not play

### Requirement: Quieter start
Loud sounds in 1a SHALL turn on Quieter start. With it, each Scene's own level SHALL start lower and level changes SHALL ramp slowly. The app SHALL NOT change the system volume.

#### Scenario: System volume untouched
- **WHEN** Quieter start turns on
- **THEN** the system volume is the same as before

### Requirement: Hide people sounds
Sounds people make in 1a SHALL turn on Hide people sounds. With it, Cafe, Library and Train ride SHALL leave the Home stream, Surprise me, the last pick and suggestions, and SHALL stay in All scenes.

#### Scenario: Hidden but reachable
- **WHEN** Hide people sounds is on and Home shows Focus
- **THEN** the stream has no Library or Train ride page, and All scenes still shows Library

### Requirement: Baby room
Yes to question 2 SHALL turn on Baby room. With it and Sleep, the Scene SHALL start at a low level, sharp Elements SHALL NOT play, and the Sleep timer SHALL start every session, also when the last timer choice was Off.

#### Scenario: Timer always starts
- **WHEN** Baby room is on and the last Sleep timer choice was Off
- **THEN** the next Sleep session starts the timer at its default length

### Requirement: Longer Sleep timer
Falling asleep or Both in 3a SHALL turn on Longer Sleep timer. With it, the Sleep timer SHALL start at 60 minutes, and Sleep SHALL settle over 10 minutes.

#### Scenario: Sixty minutes
- **WHEN** Longer Sleep timer is on and the user plays a scene with Sleep that has no saved timer choice
- **THEN** a 60-minute timer runs

### Requirement: Steady first
Yes to question 4 or Yes to question 7 SHALL turn on Steady first. With it, steady scenes SHALL come first in the Sleep and Relax streams on Home, and Surprise me SHALL prefer steady scenes for those Purposes.

#### Scenario: Steady first order
- **WHEN** Steady first is on and Home shows Sleep
- **THEN** Noise, Rain on a tent, Rain storm and Ocean beach come before Forest in the stream

### Requirement: Quieter Focus
Gets in my way in question 5 SHALL turn on Quieter Focus. With it and Focus, the Scene SHALL start at a lower level, and the app SHALL NOT suggest Noise.

#### Scenario: No Noise suggestion
- **WHEN** Quieter Focus is on and Home shows Focus
- **THEN** no card suggests Noise

### Requirement: Offers are never applied
The app SHALL offer, and SHALL NOT apply, any change that adds sound, raises a level or plays all night. Each offer SHALL appear once, as a card that the user accepts or dismisses. Dismissing an offer SHALL change nothing.

#### Scenario: Dismiss
- **WHEN** the user dismisses an offer
- **THEN** no sound default changes and the offer does not appear again

### Requirement: All-night offer
After Staying asleep or Both in 3a, Yes to question 4 or Yes to question 7, the app SHALL offer "Keep a low sound on all night?". Accepting SHALL set the Sleep timer choice to Off.

#### Scenario: Timer still on
- **WHEN** the user answers Staying asleep and taps Done
- **THEN** the Sleep timer still starts, and the app shows the all-night offer once

### Requirement: Focus offers
After Helps in question 5, the app SHALL offer "Try Noise for 10 minutes, then compare with quiet." Accepting SHALL play Noise with Focus and a 10-minute timer. After Yes to question 6, the app SHALL offer "Try steady noise to cover voices?" Accepting SHALL play Noise with Focus.

#### Scenario: Noise trial
- **WHEN** the user accepts the Noise trial
- **THEN** Noise plays with Focus and a 10-minute timer

### Requirement: Recap
After the sheet closes, the player SHALL show a recap card with one line for each switch that the sheet turned on. Each line SHALL describe the sound, not the person, for example "Sudden sounds are off." Each line SHALL have an Undo button that turns off its switch. The recap SHALL NOT appear when no switch changed.

#### Scenario: Undo a line
- **WHEN** the recap shows "Sleep timer: 60 minutes" and the user taps Undo
- **THEN** Longer Sleep timer is off and the next Sleep session starts a 45-minute timer

### Requirement: Sound setup page
Settings SHALL have a Sound setup page. It SHALL list every question with its current answer or "Not answered", in the order of the questions. The user SHALL be able to give, change or remove each answer. The page SHALL show each switch with its state and let the user turn it on or off. The page SHALL say that the answers stay on this iPhone.

#### Scenario: Answer later
- **WHEN** the user skipped the Sleep sheet and then answers Yes to question 2 on the Sound setup page
- **THEN** Baby room turns on and the next Sleep session starts the timer

### Requirement: Clear my answers
The Sound setup page SHALL have a "Clear my answers" action. It SHALL ask for confirmation, then remove every answer, every hand override and every re-check date, and turn off every switch.

#### Scenario: Clear
- **WHEN** the user taps Clear my answers and confirms
- **THEN** every question is not answered and every sound default is the app default

### Requirement: Order of precedence
For each value, the app SHALL use the first that exists: the user's own change in the Scene or Mix, then a switch that the user set by hand, then a switch that an answer set, then the scene default with the Purpose. A switch that the user set by hand SHALL keep its state when answers change later. Switches SHALL apply at playback and SHALL NOT be stored in a Mix.

#### Scenario: Thunder back on
- **WHEN** Softer sound is on and the user turns Thunder up in Tune for Rain storm
- **THEN** Thunder plays in Rain storm, and Softer sound still applies to every other Scene

#### Scenario: Hand setting kept
- **WHEN** the user turned Steady first off on the Sound setup page and later answers Yes to question 4
- **THEN** Steady first stays off

### Requirement: Sleep re-check
The app SHALL NOT ask question 1 again. After 7 nights of Sleep use with an answer to 3a, the app SHALL ask once whether the same part is still harder, for example "Is falling asleep still the harder part?". The interval is provisional.

#### Scenario: Seven nights
- **WHEN** the user answered Falling asleep and has used Sleep on 7 nights
- **THEN** a dismissible card asks once whether falling asleep is still the harder part

### Requirement: Baby re-check
About 8 weeks after Yes to question 2, the app SHALL ask once, "Still playing sounds near a baby?". The interval is provisional.

#### Scenario: Baby check
- **WHEN** 8 weeks have passed since the user answered Yes to question 2
- **THEN** a dismissible card asks once whether the user still plays sounds near a baby

### Requirement: Override re-check
When the user overrides the effect of the same switch in 3 sessions, the app SHALL offer once to turn that switch off.

#### Scenario: Thunder turned up three times
- **WHEN** Softer sound is on and the user turns Thunder up in 3 sessions
- **THEN** a dismissible card offers once to turn Softer sound off

### Requirement: Ringing caution
After Yes to question 7, the app SHALL show once: "If ringing is new, in one ear, pulses with your heartbeat, or comes with hearing loss, see a doctor."

#### Scenario: Shown once
- **WHEN** the user answers Yes to question 7
- **THEN** the caution shows once and does not show again

### Requirement: Sleep caution
After Yes to question 3, the app SHALL show once: "If poor sleep goes on for weeks or affects your days, talk to a doctor."

#### Scenario: Shown once
- **WHEN** the user answers Yes to question 3
- **THEN** the caution shows once and does not show again

### Requirement: Baby room caution
After Yes to question 2, the app SHALL show once, before the next Sleep play: "Keep the phone away from the cot, keep the volume low, and use the timer."

#### Scenario: Before the next play
- **WHEN** the user answers Yes to question 2 and then plays a scene with Sleep
- **THEN** the caution shows before the sound starts

### Requirement: Not a medical device
About SHALL show: "Tunerr plays sounds for relaxing, focusing and sleeping. It is not a medical device and does not diagnose or treat any condition."

#### Scenario: About text
- **WHEN** the user opens About
- **THEN** the line shows

### Requirement: Neutral words
No question, recap line, offer, caution, setting label, store text or documentation SHALL name a condition (for example ADHD, autism, anxiety, insomnia, tinnitus, hyperacusis or misophonia), show a score, or claim that a switch treats, relieves or masks anything. Code identifiers for the profile SHALL describe sound behavior or the answer, not a condition.

#### Scenario: Ringing words
- **WHEN** the user answers Yes to question 7
- **THEN** no text in the app uses the word "tinnitus" or "mask"

### Requirement: Scene marks
Each scene file SHALL mark the scene as steady or not steady. A steady scene has a continuous broadband bed. Noise, Rain on a tent, Rain storm and Ocean beach SHALL be marked steady; this list is provisional. Each event Element SHALL be marked sharp or not sharp. A sharp Element has a fast, loud onset, for example thunder, fire pops or gulls.

#### Scenario: Thunder is sharp
- **WHEN** the engine loads Rain storm
- **THEN** the Thunder Element is marked sharp

### Requirement: Answers stay on the device
The app SHALL store only the answer values, the switch states and the dates that the re-checks need, on the device. It SHALL NOT send them off the device, sync them through iCloud or include them in the iCloud backup. Deleting the app SHALL remove them.

#### Scenario: No network
- **WHEN** the phone has no network and the user answers the Sleep sheet
- **THEN** every switch applies at once and nothing waits for a network
