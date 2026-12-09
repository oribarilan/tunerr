# Spec Delta

## ADDED Requirements

### Requirement: Anchor Scene
Home SHALL keep one anchor Scene. The anchor SHALL be the last Scene that the user moved to with a vertical page move, or that Surprise me or a kind change landed on. At launch the anchor SHALL be the Scene that Home first shows. A Purpose change by a swipe, a flick or a tap on a Purpose word SHALL not change the anchor. The owner chose this rule on 2026-12-05.

#### Scenario: Swipe keeps the anchor
- **WHEN** Relax shows the Rain page and the user swipes to Focus
- **THEN** Rain is still the anchor

#### Scenario: Kind change sets the anchor
- **WHEN** Relax shows All on the Forest page and the user taps Music
- **THEN** the first Music Scene is the anchor

### Requirement: Page after a Purpose change
After a Purpose change, Home SHALL show the anchor's page if the shown stream of the new Purpose has the anchor. If not, Home SHALL show the page at the same index as the page that showed before the change. If the new stream is shorter, Home SHALL show its last page. The shown stream SHALL be the stream after the kind filter of that Purpose. During a sideways drag, the neighbour's land, sun and captions SHALL show the page that the change lands on.

#### Scenario: Scene in both Purposes
- **WHEN** Relax shows the Rain page and the user swipes to Focus
- **THEN** Focus shows the Rain page

#### Scenario: Scene missing in the new Purpose
- **WHEN** Focus shows the Library page, Library is the seventh page, and the user swipes to Sleep, which has no Library
- **THEN** Sleep shows its seventh page

#### Scenario: Shorter stream
- **WHEN** Relax shows Music on the last page, and Sleep shows Music with one page less and no such Scene, and the user swipes to Sleep
- **THEN** Sleep shows the last page of its Music stream

#### Scenario: Swipe back
- **WHEN** Focus shows the Library page, the user swipes to Sleep and then swipes back to Focus
- **THEN** Focus shows the Library page

#### Scenario: Full loop
- **WHEN** Relax shows the Library page and the user swipes from Relax to Focus, to Sleep and to Relax
- **THEN** Relax shows the Library page

#### Scenario: Page move in the other Purpose
- **WHEN** Relax shows the Tent page, the user swipes to Focus, which has no Tent, pages in Focus to Rain, and swipes back
- **THEN** Relax shows the Rain page, because the page move made Rain the anchor

#### Scenario: Drag that springs back
- **WHEN** Focus shows the Library page and the user drags halfway toward Sleep
- **THEN** the land of the seventh Sleep page shows in the drag, and Focus still shows Library after the drag springs back
