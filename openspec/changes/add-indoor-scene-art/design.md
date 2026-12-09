# Design

## Context

The art of a Scene is in the `art` object of its file in `Resources/Scenes/`. `PaperArtView`, `ListenLand` and `PlayerArt` stack the sky, three land layers (far, middle, near) and the details of each layer. Each ridge is a line of points in land box points. The land box is the bottom 382 pt of the 393 x 852 pt phone, from y 470. `LandLayer` fills a ridge down to 60 pt below the land box and flattens it to an image while `artFlattens` is on. The image starts at the top of the land box and is 442 pt tall. So a ridge point above the land box does not show.

`PaperSky` draws the Purpose gradient, the stars at night and the sun or moon on its arc. On Home, one `ListenSky` stays behind all pages, and each page is a `ListenLand` that moves up with its own share for each layer (`PaperGeometry.parallax`, far 0.42). Home keeps the sun or moon below the kind row (`ListenLayout.sunCentre`).

Cafe and Library are window Scenes today. Their `art.window` holds a wall, a frame, bars and a sill as path parts (`ArtWindow`). `WindowRoom` draws these parts over all three outdoor layers. In a window Scene, the player and the Mac card show the wall colour as a flat panel. The player keeps the whole land still behind the panel.

The owner's picks come from the Indoor Art page. The page's script is the reference for the look. It holds the ridges, the detail places, the colours, and the drawing of the back wall, the spotlight, the cone and the pendant lamp. The page draws the Home art at phone size and the Mac card. It does not draw the iPhone player.

## Goals / Non-Goals

Goals: the five Scenes show the picked rooms in every art view. The window shows the Purpose sky with its sun or moon. Jam and Lounge show a back wall with a room light. The panel is the near layer of the room. Today's window drawing goes away.

Non-Goals: indoor art for other Scenes, moving lights, a new ink rule for words on the walls, changes to the sound.

## Decisions

### 1. Each part of a room is a ridge in the Scene file

Each room layer is one ridge, drawn as today. Generate the points with the page's functions (`wallWithWindow`, `hiddenBelow`, `onBase`, `bookTops`, `sofa`, `FLAT` and the item shapes) and store them in the Scene file. The code draws the points as they are. The ridges are:

| Scene | Far | Middle | Near |
|---|---|---|---|
| Jam | back riser: `[[0,146],[30,146],[30,128],[58,128],[58,112],[335,112],[335,128],[363,128],[363,146],[393,146]]` | middle riser: `JAM_MID`, 6 points | stage edge: `JAM_NEAR`, 4 points |
| Lounge | sideboard: `SIDEBOARD`, 54 points | sofa: `sofa()`, 45 points | small stage: `LOUNGE_NEAR`, 4 points |
| Lo-fi | wall with window, lower edge 144 (decision 3) | shelf: `LOFI_SHELF`, 45 points | desk front: `FLAT(206)` |
| Library | wall with window, top -290, lower edge 118 | bookshelves: `bookTops()` 18 pt lower, 99 points | reading table: `FLAT(206)` |
| Cafe | wall with window, lower edge 132 | back shelf: `CAFE_SHELF`, 90 points | counter: `FLAT(202)` |

Some middle ridges step back to the left (a lamp shade or a plant), so their x values do not always increase. Only the near ridge feeds `PaperGeometry.ridgeY`, and every near ridge above has increasing x.

### 2. A far ridge can rise above the land box

A far ridge can have points above the land box, up to y -640, and up to 8 pt outside each side of the screen. The middle and the near ridge keep today's rule: x from 0 to 393, y inside the land box.

`LandLayer` draws from the ridge's highest point minus 24 pt (room for the paper shadow) to its bottom. A ridge that stays inside the land box keeps today's frame, so its image keeps today's size. The frame does not depend on how SwiftUI clips a shape or a drawing group.

The page puts the top of a wall at -500. This change puts it at -640. At rest the two look the same, because -500 is already 30 pt above the screen. The higher top covers Home's motion. A page that comes in from below sits up to 176 pt lower (420 x 0.42). A full pull moves the far layer down about 118 pt (0.55 x 852 x 0.6 x 0.42). With -500, the shared Home sky shows above the wall in these moves.

### 3. The window wall

A window wall is the page's `wallWithWindow` with its top at -640: `[[-8,-640],[401,-640],[401,h],[369,h],[369,t],[24,t],[24,h],[401,h]]`, with no window bars (owner's answer, 2026-12-05), so the caption has a clear wall behind it. The last point closes the wall below the window across the whole width, so `RidgeShape`'s closing line runs below the land box. `t` is the window top: -280, or -290 for Library. `h` is the window's lower edge: 8 pt below the middle ridge's lowest point (144 for Lo-fi, 118 for Library, 132 for Cafe).

The wall needs no new drawing code. The sky behind it is the normal Purpose sky. So the window shows the gradient, the stars at night and the sun or moon on its arc. The middle layer covers the window's lower edge. The wall's light rim and paper shadow outline the window.

The art's optional `sunAngle` sets the sun's or moon's angle for each Purpose. Lo-fi, Library and Cafe use `[141, 90, 39]`: the Relax sun at 141 degrees (from 155) and the Sleep moon at 39 degrees (from 28), so both show whole inside the window on the iPhone (owner's answer, 2026-12-05). The art's sky takes the angle, so the player, the card and the lock screen image use it. On Home, `ListenView` passes each page's angle to the shared `ListenSky`, and between two pages the sun moves from one page's angle to the next one's. The Home dock and the All scenes thumbnails pass their Scene's angle. A test checks that the disc stays between the window's sides and below the window's top on Home and in the player, on the 852, 874 and 956 pt iPhones.

A test checks each far ridge that rises above the land box. Its lowest point must be at least 8 pt below the middle ridge's lowest point. Then no gap shows under the window.

The window fits around the words (review, 2026-12-05). The Scene file places the window from the bottom of the screen, but the words stand from the top, and the player's words grow with the text size. So each view gives the art the lowest point of its words, `SceneArt.wordsBottom`: on Home the kind row's pills, in the player the measured bottom of the Section (before the first measure, an estimate that the iPhone app makes from UIKit's fonts at the text size, with the Scene name wrapped at its width, so the window does not move when the player opens), and on the Mac card `MenuLayout.cardWordsBottom` (70 pt). If the words reach within 8 pt of the window's top, the top moves down to 8 pt below them, and stays at least 100 pt above the window's lower edge. The sun or the moon then stays at least 4 pt below the window's top, on Home, in the player, on the card and in the lock screen image. On Home the sun's lowest place moves from page to page with the angle. Tests check the window's top on the 852, 874 and 956 pt iPhones, for the player at the default text size and two sizes larger, and the card's window and sun below the card's words.

### 4. Lo-fi's city behind the wall

Lo-fi's art gets a new optional `city` object: `{"ridge": [...], "skyMix": 0.55, "darken": 0.12}`. The ridge is today's Lo-fi far ridge (32 points, the same points as the page's `LOFI_CITY`). The city's colour is the far paper mixed toward the sky's middle colour by `skyMix`, then toward black by `darken`. The city is drawn as a land layer (fill, rim and shadow) inside the far layer, behind the far ridge. So it moves with the far layer everywhere: the far share of Home's motion, and the far layer's lift in the player.

### 5. The back wall of Jam and Lounge

The art of Jam and Lounge gets a new optional `backWall` object: `{"flatten": 0.6, "darken": {"light": [0.42, 0.15, 0.2], "dark": [0.42, 0.42, 0.2]}, "light": {...}}`. `darken` is one value, one for each Purpose, or `{"light": ..., "dark": ...}` with one of these for each look (decision 10). Sleep uses the light look's Sleep value. The back wall's three colours are the Purpose sky's colours (already dimmed in dark mode) mixed toward their mean by `flatten`, then toward black by `darken`, or toward white where `darken` is below 0. The back wall draws them as the sky's gradient, with the same stops. It draws no stars, no sun and no moon.

The back wall takes the sky's place:

- In the player and the Mac card (`PlayerBackdrop`) and in the lock screen image (`PaperArtView`), the back wall replaces `PaperSky`. It stays still when the panel rises, as the sky does.
- On Home, the shared `ListenSky` stays. Each page with a back wall draws the back wall over it, from y -640 of the land box to the bottom of the screen. The back wall moves with the far layer's share. So the back wall comes and goes with its page. The shared sun or moon stays hidden behind it.

### 6. The room light

The `light` of a back wall replaces the sun or moon. It stands where the sun or moon would stand: on the view's arc at the Purpose's angle, and on Home below the kind row. `ListenLand` takes an optional `kindRowY`, as `ListenSky` does, and `ListenView` passes it. The Home dock and the All scenes thumbnails pass none, as they do for the sky.

The Scene file holds the light's kind, its colour and its strength for each Purpose. The code holds the shapes, as named constants from the page:

```json
"light": { "kind": "spotlight", "color": ["#ffd58a", "#fff1c4", "#8ea2ff"], "strength": [1, 1, 0.5], "cone": [0.2, 0.75, 0.55] }
"light": { "kind": "wallLamp", "color": ["#ffcf87", "#ffe4ad", "#f2b66c"], "strength": [1, 1, 0.55], "x": 366 }
```

A light's optional `x` fixes its x in phone points in every Purpose. Only its height follows the arc. A wider screen keeps the light's distance from the right edge (27 pt). The owner chose x 366 for Lounge's lamp on 2026-12-05. A test checks that the lamp's plate, arm and shade clear the Home caption, the Purpose words, the kind row, the All scenes and Settings buttons, and the player's Scene name and Section, on the 852, 874 and 956 pt iPhones.

- Spotlight (Jam): a wide glow of radius 150 at opacity 0.3, a bright glow of radius 36 (0.75 at the centre, 0.55 at 0.4), and a disc of radius 13 in the colour mixed 45% toward white at opacity 0.95. Multiply each opacity by `strength`.
- Wall lamp (Lounge, owner's answer, 2026-12-05): a glow of radius 200 at opacity 0.36, 10 pt below the centre. A plate of 6 x 12 pt on the back wall, 20 to 26 pt right of the centre and 30 to 18 pt above it, in the near paper with the paper rim. An arm from the plate's middle that curves left and comes down onto the top of the shade, in the near paper mixed 20% toward black, 1.6 pt wide. No cord. The shade `M-22 8 Q-20 -16 0 -16 Q20 -16 22 8 Z` around the centre, in the near paper, with the paper rim. The shade's shadow has radius 1.25, y -1.5 and opacity 0.3. A glow of radius 60 at opacity 0.6, 10 pt below the centre. The bulb: an ellipse of radius 21 and height 0.17 of that, 8 pt below the centre, in the colour mixed 50% toward white at opacity 0.95. Multiply each opacity by `strength`.

The light's sizes do not grow with the card's detail scale, as on the page. The light's colours do not dim in dark mode, as on the page. The near paper of the wall lamp does dim. Decoding rejects a `cone` on a wall lamp and a spotlight with no `cone`.

### 7. The spotlight's cone

The cone joins the spotlight to the top of the near layer at the middle of the frame. It is six trapezoids, for s = 1, 0.87, ..., 0.35. Each has a top half-width of 9 + 7s and a bottom half-width of 100 s times the spread. Each trapezoid has a gradient from opacity 0.06 at the light to 0.025 at the stage. A pool of light lies on the stage. It is a radial glow of radius 125 times the spread, at opacity 0.32, squashed to 0.13 of its height. The spread is the art's `detailScale` (1 on the iPhone, 1.8 on the card). Multiply each opacity by the light's `cone` value. The cone blends as light (`.screen`).

The cone draws over the land, the panel and the details, and under the grain and the controls. Its ends follow their layers:

- In the player, the bottom end follows the panel's crest when the panel rises.
- On the card, the bottom end is the near crest at the middle of the card, not at the play button, as on the page.
- On Home, the top end moves with the far layer's share and the bottom end moves with the near layer's share. So the cone stretches while the page moves.

### 8. Detail places

The details keep their shapes, sizes, motions and events. Their places change. Places in the Scene files are fractions of the phone's width and height (x / 393, y / 852).

| Scene | Detail | Today (layer, x, y) | Page | This change |
|---|---|---|---|---|
| Jam | drum kit | 2, 94.3, 692.7 | 1, 130, 636 | as the page: moves to the middle riser |
| Jam | saxophone | 1, 290.8, 647.5 | 2, 283, 678 | as the page: moves to the front stage edge |
| Lounge | nylon guitar | 2, 78.6, 696.9 | 2, 79, 676 | as the page |
| Lounge | vibraphone | 1, 283.0, 647.5 | 1, 300, 656 | as the page |
| Lo-fi | turntable | 2, 78.6, 696.9 | 2, 79, 678 | as the page |
| Lo-fi | eighth notes | 1, 283.0, 562.3 | 1, 283, 560 | as the page |
| Library | open book | 2, 330.1, 663.0 | 2, 134, 678 | 2, 330.1, 641: on the book stack, which it follows |
| Library | book stack | 2, 330.1, 700.0 | 2, 267, 678 | 2, 330.1, 678 |
| Cafe | cup and saucer | 2, 58.9, 700.0 | 2, 63, 674 | 2, 58.9, 674 |
| Cafe | espresso machine | 2, 334.1, 700.0 | 2, 267, 674 | 2, 334.1, 674 |

The page does not show the iPhone player. In the player, each grounded near detail rides the panel at its x. The 72 pt play button sits at the middle of the screen, from x 160.5 to 232.5. At the page's places, three boxes would go under the button. On 2026-12-05 the owner chose to keep today's x places of Library and Cafe, on the new table and counter, clear of the play button. Library's open book follows the book stack (`follows`). So it lies on the stack on Home, and in the player it rides the panel on top of the stack. Today it does not follow the stack, so in the player both would ride the panel top at the same x. A test checks the 4 pt play button rule for every Scene.

Jam's saxophone now rides the panel in the player and the card. Jam's drum kit now stays in the backdrop with the middle riser.

### 9. The panel is the near layer, and the window drawing goes away

With no `window`, the player and the card draw the near ridge as the panel, in the near paper, for all five Scenes. The player's far and middle layers rise with the panel, as in every other Scene.

After Library and Cafe drop their `window`, no Scene uses it. Remove the window drawing, as the train change removed `run`:

- `ArtWindow`, `SceneArtSettings.window` and its decoding.
- `WindowRoom` and its uses in `PaperArtView`, `ListenLand` and `PlayerBackdrop`.
- The window branch of `PlayerBackdrop` that keeps the land still behind the panel.
- The flat wall branch of `PanelLand`, and the wall branch of `SceneArt.panel`.
- The test `cafeAndLibraryAreSeenThroughAWindowAndTheOtherScenesAreNot`.

### 10. The words keep their ink, and the walls are tuned for it

The words on Home, on the player and on the card now sit on a wall in these Scenes, not on the sky. The words, labels and buttons look the same in every Scene: this change keeps today's ink, halo and shadow, and the art fits around them (owner's answer, 2026-12-05). Each wall keeps its hue and moves toward black or white by the smallest change that gives today's ink a WCAG ratio of 4.5:1 wherever small text sits and 3:1 wherever only large text sits. Small text is the swipe hint, the kind row, the caption's small lines, the player's Purpose label and the Section. Large text is the Purpose words and the Scene names.

- Jam and Lounge tune the back wall's `darken` for each Purpose and look (decision 5).
- Lo-fi, Library and Cafe tune the far paper with the art's new `farTone`, in the same form: above 0 toward black, below 0 toward white. It applies to the far layer's paper only, after the dark mode dim. Lo-fi's city keeps the untuned far paper (decision 4).

The tuned values, in steps of 0.005 from the design's value (`darken` 0.42, or 0.2 in Sleep; `farTone` 0):

| Scene | Light, Relax | Light, Focus | Sleep | Dark, Relax | Dark, Focus |
|---|---|---|---|---|---|
| Jam, Lounge (`darken`) | 0.42 | 0.42 | 0.2 | 0.42 | 0.42 |
| Lo-fi (`farTone`) | 0.405 | 0.405 | 0.215 | 0.215 | 0.22 |
| Library (`farTone`) | 0.435 | 0.445 | 0.26 | 0.26 | 0.275 |
| Cafe (`farTone`) | 0.42 | 0.43 | 0.24 | 0.24 | 0.255 |

`IndoorWordsTests` renders Home and the player at rest on the 852, 874 and 956 pt iPhones, with the lights, the cone and the grain, and measures each band of words over 6 x 6 pt squares from the band's left to its right. It checks both targets for every indoor Scene in every Purpose and look, and checks that one step back toward the design's value misses them.

### 11. Sleep, light and dark, Reduce Motion and still images

Sleep is night. The window shows the night sky with stars and the moon. The back wall uses Sleep's `darken`, and a window wall Sleep's `farTone`. The lights use their Sleep colour and strength. Dark mode dims the sky colours before the back wall mixes them, and dims the paper, as today. The lights, the back wall and the city do not move. So with Reduce Motion, in a paused Scene and in still images, the room draws as when it plays. Only the details' motion stops. The still images are the lock screen image, the card's cached image, the Home dock and the All scenes thumbnails.

## Risks / Trade-offs

- A far layer that covers the screen makes a larger flattened image: from y -334 to 442 of the land box, 1.76 times today's 442 pt (implementation notes). Home can show two pages and a neighbour page at once. Measure on the iPhone in a Release build with the `apple-ios-smooth-ui` method. If it stutters, flatten the wall once for each Purpose and look.
- An opaque wall covers the page under it while a new page slides in on Home. Today the sky stays and only the land slides. The owner checks this.
- At the Purposes' own angles, the Relax sun (x 44 on Home, x 47 in the player) and the Sleep moon (x 345 and x 342) would stand partly behind the window's sides at x 24 and x 369. The window Scenes' `sunAngle` keeps them whole (decision 3).
- On the 956 pt iPhone the Focus sun of the window Scenes stands about 45 pt lower than its arc, inside the window. In the lock screen image it stands about 45 pt lower too (decision 3).
- The tuned walls are darker than the page's walls in light Relax and light Focus (decision 10).

## Owner check

The owner picked J1, L1, F1, B1 and C1 on 2026-12-05. After the build, install it on the iPhone and the Mac. Ask the owner to look at each of the five Scenes in Relax, Focus and Sleep, in light and dark mode. Look on Home, in the Mac menu card, and in the player with the panel at rest, with the controls and with Tune open. Ask these questions:

1. Do the words read on the walls? (On 2026-12-05 the owner chose to tune the walls instead, decision 10.)
2. Is it right that the open book, the book stack and the espresso machine moved to clear the play button? (On 2026-12-05 the owner chose to keep today's places, decision 8.)
3. Is the pendant cord across the Scene name in Relax acceptable? (On 2026-12-05 the owner chose a fixed x of 366, and then a wall lamp with no cord, decision 6.)
4. Is the sun or moon behind the window's side acceptable? (On 2026-12-05 the owner chose new angles for the window Scenes, decision 3.)
5. Is the wall that covers the old page during a Home page change acceptable?

## Implementation notes

- Decision 2: `LandLayer` starts its frame at `min(0, highest point - 24)`. So a ridge inside the land box keeps today's frame only when its highest point is at least 24 pt below the top of the land box. Every bundled middle and near ridge is (the highest is at 52). A ridge closer to the top gets room for its shadow too.
- Decision 2: the `ImageRenderer` test of the wall passes also with today's frame, because `ImageRenderer` does not clip a drawing group to its frame. The unit tests of `LandLayer.frameTop(of:)` check the frame.
- Decisions 2, 3 and 5: the top of a wall and of Home's back wall is at y -760 of the land box, not -640. With -640, the next page's wall does not cover the top of the screen while it comes in from below. On Home a page shows while it is less than one page away, and the far layer of a page one page below sits 176 pt low (420 x 0.42). Then the wall's top is at 470 - 640 + 176 = 6 pt on the 852 pt phone, 28 pt on the 874 pt iPhone 18 Pro and 110 pt on the 956 pt Pro Max, and the sky shows above it. With -760, the top stays above the screen up to a 956 pt screen (574 - 760 + 176 = -10). The ridge rule of the test and `BackWallView.homeTop` use -760. The far layer's image then runs from y -784 to 442 of the land box, 2.8 times today's 442 pt.
- Decision 8, changed by the owner's answer of 2026-12-05: Library and Cafe keep today's x places on the new table and counter. The book stack stands at x 330.1 (0.84) with the open book on top of it at y 641, the cup and saucer at x 58.9 (0.15) and the espresso machine at x 334.1 (0.85). The x values 117, 275 and 279 are not used. The open book follows the book stack.
- Decision 6, changed by the owner's answer of 2026-12-05: Lounge's pendant lamp hangs at a fixed x of 366 in every Purpose (the light's new `x`). Only its height follows the Purpose's arc. On a wider screen it keeps its 27 pt from the right edge, so it stays right of the caption's frame, which ends 30 pt from the right edge.
- Decision 3, changed by the owner's answer of 2026-12-05: Lo-fi, Library and Cafe set the art's new `sunAngle` to `[141, 90, 39]`. Only these three Scenes change. On Home the shared sky takes each page's angle (`ListenSky.Sun`).
- Decision 10, changed by the owner's answer of 2026-12-05: the walls are tuned for today's ink, and the Home and player ink stay as they are. The values come from the app's own colours on the 402 x 874 pt iPhone with its 62 pt top inset. The test takes each band of words from `ListenLayout` and `PanelLayout`. On a back wall, it samples the gradient at the band's top and bottom and at any stop between them, and it stops the band at the far layer's top. On a window wall, a band counts only when its top is above the window's top at rest, because below that the words sit on the window's sky. The questions page's reference values were 0.415 for Library in light Relax and 0.155 for Jam and Lounge in light Focus. The app's colours give 0.415 and 0.15.
- Decision 10: in the player the far wall stays still when the controls rise or Tune opens, so the window stays below the Purpose label, the Scene name and the Section (review, 2026-12-05).
- Decision 9: `PanelLand` keeps no flat wall branch. A Scene with no art, which no bundled Scene is, gets a flat near ridge at the land box's top as its panel. The Library and Cafe tests check that their files have no `window` key, because the decoder no longer reads one.
- Decisions 3 and 5 (review, 2026-12-05): a far wall stays still in the player when the panel rises, as the back wall does, so the window does not rise behind the Scene name and the Section. The middle layer still rises.
- Risks (review, 2026-12-05): `LandLayer` flattens a wall only from 30 pt above its window's top. A plain rectangle of the same paper covers the wall above that, and the cut's rim and shadow. The far layer's image then runs from y -334 to 442 of the land box, 1.76 times today's 442 pt, not 2.8. The Home dock and the All scenes tiles do not flatten their art at all, because they shrink it, and a still page's back wall draws no part above the screen. `BackWallView` takes plain colour and light values and is `Equatable`, so it does not draw again on each frame of paging. `PurposeSky.of` makes each sky once.
- Decision 7 (review, 2026-12-05): with Tune open the panel's crest stands above the spotlight, so the cone would turn over and draw on the panel. The cone fades out as the stage comes within 180 pt of the light and is gone within 60 pt.
- Decision 5 (review, 2026-12-05): on Home a page with a wall covered the current page at the first point of a drag, because the next page is drawn on top, and the previous page popped in at the end of a drag back. `ListenLayout.pageLook` now stacks and fades the two pages. A page with a wall that leaves upward stays on top and fades as before. Under a back wall the page below is opaque, so no sky shows between the two. Under a window wall or an open land, a page with a wall fades in over its first half page. Under a back wall the rule overrides `landOpacity`: the page below stays opaque, also in v1's fade in the last quarter page down (1dba80f). Elsewhere the rule takes the lower of its fade and `landOpacity`.
- Decisions 1, 3 and 6, changed by the owner's answers of 2026-12-05: the window walls have no bars. Library's shelves stand 18 pt lower than the page's, so its window's lower edge is at 118. Lounge's left table lamp stands at x 170, between the vase and the books, clear of the caption's play circle. Lounge's light is a wall lamp (`"kind": "wallLamp"`): the shade hangs from a short arm on a small plate on the right of the shade, with no cord. It keeps x 366, its height on the arc and its light.
- Decision 10, changed by the owner's answer of 2026-12-05: the small labels are solid. The unlit kind words (0.72), the caption's kind line (0.85), the caption's line (0.92), the player's Purpose label (0.72) and the swipe hint (0.7) now draw at full opacity, so the contrast the test measures is the contrast the user sees. After the review of 2026-12-05 the Mac card's Purpose label is solid too, instead of 0.85.
- Decision 10, changed by the owner's answer of 2026-12-05 (v1 commit 75f19e4): Focus text is white in every Scene, like Relax and Sleep. The Focus sky in light mode is a deep clear blue: top #1f5aa6, middle #2c69ad, low #3a76b6. White reaches 4.7:1 on its low colour. The Focus inverse for filled buttons is #14263a. Dark mode dims this deep blue, as it dims the Relax sky, so dark Focus is darker than light Focus (owner's answer of 2026-12-05, v1 commit 0508bea). The first Focus sky (#3b82cf, #86bde9, #e0f0fb) is gone. The light Focus walls are tuned again for white: `darken` 0.42 for Jam and Lounge, and `farTone` 0.405, 0.445 and 0.43 for Lo-fi, Library and Cafe, after the rendered test on the three iPhones and the Mac card.
- Decision 3, changed by the review of 2026-12-05: the window's top fits below the words of each view, and the sun or the moon stays inside the window. The Mac card shows its words on the wall, with a low window below them, so the window's sides do not cut the words.
- Decisions 7 and 10, changed by the review of 2026-12-05: the contrast test now renders the art, so it counts the room lights, the cone and the paper grain. The grain lightens each wall a little, so the window walls are tuned about 0.02 to 0.035 darker. In Relax, Jam's cone crosses the Home caption, from the light on the left down to the middle of the stage; at full strength it gave the caption's kind line 3.3:1 in light mode. The cone's strength is now 0.25 in Relax and 0.8 in Focus, the largest values that keep every word at its target with the wall at its design value. Darkening Jam's wall instead would need `darken` 0.67 in Relax, which turns the room almost as dark as Sleep. The owner checks the fainter cone.
- Decisions 7 and 10, changed by the review of 2026-12-05: the contrast test runs on the 852, 874 and 956 pt iPhones, not only on the 874 pt one. There Jam's caption kind line in light Relax measured 4.49 and 4.43, so Jam's cone is 0.2 in Relax and 0.75 in Focus. The grain falls a little differently on each screen, so four window wall values moved one or two steps darker.
- Decision 10, changed by the owner's answer of 2026-12-05 (v1 commit 0dd29a3): the Focus sun keeps its place, and its glow is softer. The sky's new `glow` scales the sun's wide halo and its close glow, and Focus sets it to 0.25. That is the largest value, in steps of 0.01, at which white text keeps 4.5:1 in light Focus over all 11 outdoor Scenes on the three iPhones. The lowest band is Home's kind row over Forest on the 852 pt iPhone, at 4.54. `OutdoorWordsTests` renders it. The glow is the same in dark mode. The outdoor captions on pale land do not change.
- Decision 3, changed by the review of 2026-12-05: where there is no window, the sun, the moon or a room's spotlight still stays `windowGap` below `wordsBottom`. On the phone this changes nothing at the default text size, because Home's kind row rule and the player's arc already put them lower. On the Mac card it moves them from behind the Scene name down to just above the hills, in every Purpose. `CardWordsTests` renders the card: in light Focus its words reach their targets over every Scene with no window wall. Over the outdoor Scenes, the light Relax sun's glow still gives the card's Section 2.4:1, and 2.95:1 in dark mode. The test does not count the words' shadow.
- Decision 10, changed by the review of 2026-12-05: the wall test also renders the Mac card and measures its Purpose label, Scene name and Section, which all sit on the wall. With the card counted, four window wall values moved one step darker: Lo-fi in light Relax (0.405), Library in Sleep (0.26) and in dark Focus (0.275), and Cafe in light Focus (0.43). On the card those labels measured 4.49 to 4.5 before.
- Decision 10, after the owner's dark Focus answer of 2026-12-05: with the deep blue dimmed in dark Focus, `OutdoorWordsTests` and `CardWordsTests` also run in dark Focus. The lowest phone band over the outdoor Scenes is Home's kind row over Campfire on the 852 pt iPhone, at 5.63:1. The lowest card band over the Scenes with no window wall is the Section over Tent, at 6.31:1. The wall search finds the dark Focus walls already at their smallest values: `darken` 0.42 for Jam and Lounge, and `farTone` 0.22, 0.275 and 0.255 for Lo-fi, Library and Cafe. No wall value changes.
- Decision 10, changed by the owner's answer of 2026-12-05 (option 1, "Gentler sky + soft glow"): the light Relax sky keeps its top #654c64 and gets a deeper middle, #985e54 (from #cf8a6a), and low, #de9f71 (from #f3c997). Relax also takes the soft glow of 0.25, on the card and on the phone. Dark mode dims these colours as before. No Relax glow alone could fix the card: with today's sky, light Relax gave the card's Section 3.17:1 even with no glow, because the peach behind it is too light. `OutdoorWordsTests` and `CardWordsTests` now run in every Purpose and look and hold each band to 4.5:1. The lowest bands over the outdoor Scenes are these. Light Relax: card 4.53 (Section over Rain), phone 5.75 (Home's kind row over Drift, 852 pt). Dark Relax: card 6.18 (Section over Rain), phone 7.56 (kind row over Campfire, 852 pt). Sleep: card 10.22 (Section over Ocean beach), phone 11.28 (kind row over Campfire, 874 pt). Before, light Relax measured 2.40 on the card and 3.91 on the phone. The back walls of Jam and Lounge and Lo-fi's city mix the sky's colours, so they are darker in light Relax: the back wall at `darken` 0.42 is now #4f383a, #5a3c36 and #6b4b3d (from #574241, #705042 and #785f4c). The wall search for light and dark Relax finds every wall already at its smallest value, so no wall value changes.
