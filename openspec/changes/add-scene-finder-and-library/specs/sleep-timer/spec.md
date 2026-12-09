# Spec Delta

## Purpose

Defines the sleep timer: how the user sets it, its default for Sleep, and how the scene fades and stops at the end. The values come from `research/reports/Listening targets and tuning defaults.md`. No study tests timer or fade length for a sound aid, so they are cautious defaults.

## ADDED Requirements

### Requirement: Timer button
The player's control bar SHALL have a Timer button for every Purpose. It SHALL offer 15, 30, 45, 60 and 90 minutes, a custom time and Off. While a timer runs, the button SHALL show the time left.

#### Scenario: Set a timer
- **WHEN** the user picks 30 minutes
- **THEN** the Timer button shows the minutes left, counting down

### Requirement: Sleep default
When the user picks Sleep for a scene with no saved timer choice, the timer SHALL start at 45 minutes, or at 60 minutes when the profile switch Longer Sleep timer is on. The app SHALL remember the user's timer choice for Sleep.

#### Scenario: First Sleep session
- **WHEN** the user plays a scene with Sleep for the first time
- **THEN** a 45-minute timer runs

#### Scenario: Longer Sleep timer
- **WHEN** Longer Sleep timer is on and the user plays a scene with Sleep that has no saved timer choice
- **THEN** a 60-minute timer runs

### Requirement: Timer with Baby room
With the profile switch Baby room on, every Sleep session SHALL start the timer at its default length, also when the user's last Sleep timer choice was Off.

#### Scenario: Timer always starts
- **WHEN** Baby room is on and the last Sleep timer choice was Off
- **THEN** the next Sleep session starts the timer at its default length

### Requirement: Fade at the end
During the last 10 minutes of a timer, the scene SHALL get quieter and sparser smoothly, with no audible step, and then SHALL stop. A timer shorter than 20 minutes SHALL fade over its second half.

#### Scenario: Timer ends
- **WHEN** a 30-minute timer reaches 20 minutes
- **THEN** the scene gets quieter and plays fewer events over the next 10 minutes and then stops

#### Scenario: Short timer
- **WHEN** a 15-minute timer runs
- **THEN** the fade starts after 7.5 minutes

### Requirement: Timer and pause
Pausing SHALL pause the timer. Playing again SHALL continue it.

#### Scenario: Pause during a timer
- **WHEN** 10 minutes are left and the user pauses for 5 minutes
- **THEN** 10 minutes are still left when the user plays again
