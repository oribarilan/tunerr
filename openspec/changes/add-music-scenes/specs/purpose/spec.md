# Spec Delta

## MODIFIED Requirements

### Requirement: Relax stays mostly calm
With Relax, the Scene SHALL visit all its Sections and SHALL apply each Section's Dial targets at about 50% of full size. This size is provisional until the owner's listening answer. The Scene SHALL stay in its start Section for at least the first 3 minutes. A music scene SHALL be exempt from this hold: its start Section SHALL last its bars, or its seconds when it has no bars, as in the prototype.

#### Scenario: Relax Sections
- **WHEN** the Forest plays with Relax for a long time
- **THEN** every Forest Section can occur

#### Scenario: Relax start
- **WHEN** the Forest starts with Relax
- **THEN** it stays in the calm Section for at least 3 minutes

#### Scenario: Relax start in a music scene
- **WHEN** a music scene starts with Relax and its start Section is 8 bars long
- **THEN** the next Section starts on the bar line of bar 8, even when that is before 3 minutes

#### Scenario: Relax start in a music scene with no bars
- **WHEN** a music scene with Sections in seconds starts with Relax and its start Section lasts 90 s
- **THEN** the next Section starts at 90 s
