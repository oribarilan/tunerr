# Spec Delta

## ADDED Requirements

### Requirement: Indoor rooms
The art of Jam, Lounge, Lo-fi, Library and Cafe SHALL show a room, with no outdoor land. Each of the three layers SHALL be one part of the room. The owner picked the rooms on 2026-12-05: Jam J1, Lounge L1, Lo-fi F1, Library B1 and Cafe C1.

#### Scenario: Jam
- **WHEN** Jam's art shows
- **THEN** the far layer is a back riser, the middle layer is a middle riser and the near layer is the front stage edge

#### Scenario: Lounge
- **WHEN** Lounge's art shows
- **THEN** the far layer is a sideboard with two table lamps, the middle layer is a long low sofa and the near layer is a small stage on the left

#### Scenario: Lo-fi
- **WHEN** Lo-fi's art shows
- **THEN** the far layer is the bedroom wall with a wide window, the middle layer is a shelf and the near layer is the desk front

#### Scenario: Library
- **WHEN** Library's art shows
- **THEN** the far layer is a wall with a window, the middle layer is a row of bookshelves and the near layer is a reading table

#### Scenario: Cafe
- **WHEN** Cafe's art shows
- **THEN** the far layer is a wall with a window, the middle layer is a back shelf and the near layer is the counter

### Requirement: Window wall
In Lo-fi, Library and Cafe, the far layer SHALL be a wall that covers the top of the screen, with one wide window. Only the window SHALL show the Purpose sky, with its stars at night and its sun or moon on its arc, whole inside the window on the iPhone. The middle layer SHALL cover the lower edge of the window. The wall SHALL cover the top of the screen also while a Home page moves in or a pull moves the art down.

#### Scenario: Sun in the window
- **WHEN** Cafe's art shows in Focus
- **THEN** the sun shows through the window on its arc, and the wall hides the sky around the window

#### Scenario: Moon inside the window
- **WHEN** Lo-fi's art shows in Sleep on the iPhone, on Home or in the player
- **THEN** the moon stands at 39 degrees on its arc and shows whole between the window's sides

#### Scenario: No gap under the window
- **WHEN** Library's art shows
- **THEN** the bookshelves cover the lower edge of the window, and no sky shows below them

#### Scenario: Home page change
- **WHEN** a Library page slides in from below on Home
- **THEN** no sky shows above the wall

### Requirement: Window fits around the words
The window's top SHALL stay below the top words over the art: on Home the swipe hint, the Purpose words and the kind row; in the player the Purpose label, the Scene name and the Section, at every text size; and on the Mac card the Purpose label, the Scene name and the Section. The Home caption sits lower, inside the window. The sun or the moon SHALL stay whole inside the window.

#### Scenario: Words stay on the wall
- **WHEN** Library's player opens on a 393 x 852 pt iPhone at a text size two steps larger than the default
- **THEN** the window's top stays below the Section, and the sun shows whole inside the window

#### Scenario: Card words
- **WHEN** the Mac menu's card shows Lo-fi
- **THEN** the Purpose label, the Scene name and the Section sit on the wall, and the window starts below them

### Requirement: Sun below the words
Where the art has no window, the sun, the moon or a room's spotlight SHALL stand at least 8 pt below the lowest of the words over the art, in the player and on the Mac card.

#### Scenario: Card in Focus
- **WHEN** the Mac menu's card shows Rain on a tent in Focus
- **THEN** the sun stands below the Section, and the card's words keep 4.5:1

### Requirement: Soft sun glow
The Focus and Relax suns' glow and the Relax sky SHALL let white text keep 4.5:1 near the sun: Home's kind row and swipe hint, the player's Section, and the Mac card's Purpose label, Scene name and Section, over every outdoor Scene, in light and dark mode. The phone bands SHALL hold on the 852, 874 and 956 pt iPhones. The sun SHALL keep its place on its arc.

#### Scenario: Forest in light Focus
- **WHEN** Forest shows on Home in Focus in light mode on a 393 x 852 pt iPhone
- **THEN** the white kind row reads with a contrast of at least 4.5:1 over the sun's glow

#### Scenario: Card in light Relax
- **WHEN** the Mac menu's card shows Rain on a tent in Relax in light mode
- **THEN** the white Section reads with a contrast of at least 4.5:1 over the sky and the sun's glow

### Requirement: City behind the window
In Lo-fi, a small city line SHALL show through the window, in front of the sky and behind the wall. The city line SHALL move with the wall.

#### Scenario: City line
- **WHEN** Lo-fi's art shows
- **THEN** a city line shows through the window, in front of the sky and behind the wall

### Requirement: Back wall with a room light
In Jam and Lounge, a back wall SHALL replace the sky. The back wall SHALL use the Purpose sky's colours, flatter and darker, with no stars, sun or moon. A room light SHALL stand at the height of the sun or moon: a spotlight in Jam and a wall lamp in Lounge. Jam's spotlight SHALL send a faint cone of light down to the middle of the stage edge. A pool of light SHALL lie on the stage edge. In Sleep, Jam's spotlight SHALL be a dim blue and Lounge's lamp a dim warm light.

#### Scenario: Jam's spotlight
- **WHEN** Jam's art shows in Relax
- **THEN** a back wall shows in place of the sky, and a spotlight stands at the sun's place with a faint cone down to the stage

#### Scenario: Lounge's lamp
- **WHEN** Lounge's art shows in the iPhone player
- **THEN** a wall lamp stands at x 366, at the height where the sun or moon would stand, its shade on a short arm from a plate on its right, with no cord, and no part of it lies behind a word or a button

#### Scenario: Cone follows the panel
- **WHEN** the panel rises in the player while Jam shows
- **THEN** the cone still ends at the top of the panel

### Requirement: Words on the walls
The words, labels and buttons on Home, in the player and in the card SHALL keep today's ink, halo and shadow in the five Scenes. Each wall SHALL keep its hue and move toward black or white by the smallest change that gives today's ink a contrast of at least 4.5:1 where small text sits and 3:1 where only large text sits, in each Purpose and look.

#### Scenario: Library in light Relax
- **WHEN** Library shows on Home in Relax in light mode
- **THEN** the white kind row reads on the wall with a contrast of at least 4.5:1

### Requirement: Indoor detail places
The details of the five Scenes SHALL keep their shapes, sizes, motions and events, and SHALL stand on their room parts. Jam's drum kit SHALL stand on the middle riser and Jam's saxophone on the front stage edge. Library's open book and book stack SHALL lie on the reading table. Cafe's cup and saucer and espresso machine SHALL stand on the counter. In the iPhone player, a detail that rides the panel SHALL stay at least 4 pt to the side of the play button.

#### Scenario: Jam's drum kit
- **WHEN** Jam plays in the iPhone player
- **THEN** the drum kit stands on the middle riser behind the panel, and the saxophone rides the panel

#### Scenario: Play button
- **WHEN** Cafe plays in the iPhone player
- **THEN** the play button does not cover the espresso machine or the cup and saucer

### Requirement: Indoor panel
In the iPhone player and in the Mac menu card, the panel of each of the five Scenes SHALL be its near layer, in the near layer's colour. This is the stage edge, the small stage, the desk front, the reading table or the counter. The far and the middle layer SHALL rise with the panel, as in the other Scenes.

#### Scenario: Cafe in the card
- **WHEN** Cafe plays in the Mac menu card
- **THEN** the panel under the play button is the counter, and the cup and saucer and the espresso machine stand on it

### Requirement: Indoor art in every view
The rooms SHALL show in each view that shows the art. These views are Home, the Home dock, the All scenes thumbnails, the iPhone player, the Mac menu card and the lock screen image. The rooms SHALL follow the Purpose, light and dark mode, and Sleep, as the other art does. The room lights, the back wall and the city line SHALL not move. With Reduce Motion on, in a paused Scene and in still images, the room SHALL look as it does while the Scene plays. Only the details' motion stops.

#### Scenario: Dark mode
- **WHEN** Jam's art shows in Relax in dark mode
- **THEN** the back wall and the paper show their dimmed colours

#### Scenario: Reduce Motion
- **WHEN** Reduce Motion is on and Lounge plays
- **THEN** the lamp, the back wall and the room show and do not move
