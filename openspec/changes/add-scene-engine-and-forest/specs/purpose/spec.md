# Spec Delta

## Purpose

Defines how the listener's Purpose (Relax, Focus or Sleep) shapes the way a Scene moves over a session. The values come from `research/reports/Listening targets and tuning defaults.md`. Most are cautious defaults with no direct study behind them; tune them by ear and record each change in the design notes. The Relax Section size and the Sleep event rate stay provisional until the owner answers the listening round `prototypes/assessment/rounds/2026-11-29-tuning.json`.

## ADDED Requirements

### Requirement: The user picks one Purpose
The app SHALL offer the Purposes Relax, Focus and Sleep. Exactly one Purpose SHALL be active. Relax SHALL be the default. A change of Purpose SHALL take effect while the Scene plays, with no restart.

#### Scenario: Change Purpose while playing
- **WHEN** the Scene plays and the user picks Focus
- **THEN** playback continues and the Focus limits apply from then on

### Requirement: Relax stays mostly calm
With Relax, the Scene SHALL visit all its Sections and SHALL apply each Section's Dial targets at about 50% of full size. This size is provisional until the owner's listening answer. The Scene SHALL stay in its start Section for at least the first 3 minutes.

#### Scenario: Relax Sections
- **WHEN** the Forest plays with Relax for a long time
- **THEN** every Forest Section can occur

#### Scenario: Relax start
- **WHEN** the Forest starts with Relax
- **THEN** it stays in the calm Section for at least 3 minutes

### Requirement: Focus keeps changes small
With Focus, the Scene SHALL visit only the Sections its definition marks as calm or steady (in the Forest: calm and breezy). Dial targets SHALL move away from their middle value by at most 40% of full size. Reactions that make an Element play, such as a bird that answers, SHALL happen less often than with Relax. Reactions that hush an Element SHALL keep their Relax rate.

#### Scenario: Focus Sections
- **WHEN** the Forest plays with Focus
- **THEN** only the calm and breezy Sections occur

#### Scenario: Focus switches away from a disallowed Section
- **WHEN** the Forest is in the lively Section and the user picks Focus
- **THEN** the Scene moves to an allowed Section within a few seconds

#### Scenario: Hush still works in Focus
- **WHEN** the Forest plays with Focus and a strong gust comes
- **THEN** the birds hush as often as they would with Relax

### Requirement: Focus keeps events soft
With Focus, event Elements SHALL play softer than with Relax, so that their peaks stay within about 6 dB of the bed. Their pitch spread SHALL be at most ±1%.

#### Scenario: Focus bird calls
- **WHEN** the Forest plays with Focus
- **THEN** no bird call peaks more than about 6 dB above the wind and stream, and two calls of one variant differ in pitch by at most 2%

### Requirement: Sleep winds down
With Sleep, the Scene SHALL visit only its quiet Sections (in the Forest: calm and hush), SHALL apply each Section's Dial targets at about 50% of full size at the start, falling to none by the end of the settle, and SHALL settle over 20 minutes.

#### Scenario: Fully settled
- **WHEN** the Forest has played with Sleep for 20 minutes
- **THEN** the Scene stays at its settled level and does not get louder or busier

#### Scenario: Leaving Sleep
- **WHEN** the user picks Relax after Sleep has settled
- **THEN** the settling effect goes away over several seconds

### Requirement: How Sleep settles
As the Scene settles, event Elements SHALL get quieter (up to about 8 dB), rarer (down to about 5% of their rate) and farther away, and modulation such as gusts SHALL get weaker. Steady beds such as the stream SHALL fade less (about 3 dB). Reactions SHALL get rarer. The 5% rate is provisional until the owner's listening answer.

#### Scenario: Birds when settled
- **WHEN** the Forest has settled with Sleep
- **THEN** the birds call at about 5% of their Relax rate, and the stream is about 3 dB quieter than at the start

### Requirement: Sleep drops sharp events
With Sleep, event Elements that the Scene marks as sharp SHALL fade out completely by the time the Scene has settled.

#### Scenario: Woodpecker at night
- **WHEN** the Forest has played with Sleep for 20 minutes
- **THEN** the woodpecker no longer plays

### Requirement: Sleep softens each event
With Sleep, each event SHALL start with a fade-in of at least 200 ms.

#### Scenario: Soft attack
- **WHEN** a bird call plays with Sleep
- **THEN** its level rises over at least 200 ms

### Requirement: Sleep plays quieter
With Sleep, the Scene's overall level SHALL be about 5 dB below its Relax level.

#### Scenario: Switch to Sleep
- **WHEN** the Forest plays with Relax and the user picks Sleep
- **THEN** the whole Scene gets about 5 dB quieter

### Requirement: Fast-forward shortens the Sleep wind-down
With the fast-forward test setting on, Sleep SHALL settle over 2 minutes instead of 20.

#### Scenario: Fast-forward Sleep
- **WHEN** fast-forward is on and Sleep has been active for 2 minutes
- **THEN** the Scene is fully settled
