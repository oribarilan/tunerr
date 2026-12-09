# Tasks

Each task names how to verify it. Run the Core tests with `swift test --skip tenMinutes` in `Core/` unless the task says otherwise. Build both apps with the commands in `AGENTS.md`. Generate the ridge points with the functions of `showcases/tunerr-indoor-art.html` (design decision 1).

## 1. Specs

- [x] 1.1 Write the proposal, the design and the scene-art spec delta. Verify with `openspec validate add-indoor-scene-art --strict`.

## 2. Core: indoor drawing

- [x] 2.1 Decode the art's optional `backWall` and `city` (design decisions 4, 5 and 6). `backWall` holds `flatten`, `darken` and `light`. `city` holds `ridge`, `skyMix` and `darken`. Verify with unit tests in `SceneArtSettingsTests` on JSON written in the test:
  - A spotlight and a wall lamp decode their colour and strength for each Purpose.
  - One `darken` value applies to all three Purposes.
  - A wall lamp with a `cone` fails to decode. A spotlight with no `cone` fails to decode.
  - The bundled Scenes decode no `backWall` and no `city`.
- [x] 2.2 Let a far ridge rise above the land box (design decision 2). `LandLayer` draws from the ridge's highest point minus 24 pt. Change the ridge rule in `everyBundledSceneDecodesItsArtWithThreeLandLayers`. A far ridge must stay within y -640 to 382 and x -8 to 401. The middle and the near ridge keep today's rule. Add the window gap test of design decision 3. Verify with unit tests:
  - A ridge with its highest point at -640 gives a frame top of -664.
  - A ridge inside the land box gives today's frame.
  - An `ImageRenderer` image of a test wall ridge has paper at the top row of the screen.
- [x] 2.3 Draw Lo-fi's city inside the far layer, behind the far ridge (design decision 4). Verify with a unit test of the city colour for Relax in light mode. Verify with an `ImageRenderer` test on an art with a test city and a test wall. In that image, a pixel inside the window and below the city's top has the city colour.
- [x] 2.4 Draw the back wall and its light (design decisions 5 and 6). Draw them in place of `PaperSky` in `PlayerBackdrop` and `PaperArtView`. On each Home page, draw them in `ListenLand` at the far layer's share. Add `kindRowY` to `ListenLand`. Pass it from `ListenView`. Verify with unit tests:
  - The back wall colours for Relax and Sleep match the page's formula within 1/255.
  - The light centre equals the sun centre on the Home arc, on the player arc and below the kind row.
  - An `ImageRenderer` image of a test art with a back wall has no sun disc colour at the sun's centre.
- [x] 2.5 Draw the spotlight's cone (design decision 7). Verify with unit tests on the cone's geometry:
  - On the phone's Home art in Relax with a near ridge at 206, the cone runs from (44.2, 359) to (196.5, 676).
  - On the card, its bottom half-width is 1.8 times the phone's.
  - In the player, its bottom end moves up by the panel's lift.
  - On Home, its top end moves by 0.42 of the page's rise and its bottom end by 1.0 of it.
- [x] 2.6 Add a test for the play button rule of design decision 8. No grounded near detail of any Scene may come within 4 pt of the iPhone play button's span, x 160.5 to 232.5. Verify that the test passes with today's Scene files.

- [x] 2.7 Page change with a wall page on Home (review, 2026-12-05): a page with a wall that leaves upward stays on top and fades; under a back wall the page below is opaque; under a window or an open land, a page with a wall fades in over its first half page. Verify with unit tests that no page pops in or out at any step between two rest positions and that no sky shows under a back wall. Verify with a simulator recording of slow drags both ways across Library, Jam, Lo-fi and Lounge in Focus.

## 3. Scene art

Each task changes one Scene file. Verify each task in three ways:

- A unit test in `SceneArtSettingsTests` reads the real file and verifies the values that the task names.
- The tests of task 2 pass.
- On the iPhone simulator, the Scene looks right on Home and in the player, in Relax, Focus and Sleep.

- [x] 3.1 Jam (J1): set the three ridges of design decision 1. Add the `backWall` with the spotlight. Move the drum kit to layer 1 at (130, 636). Move the saxophone to layer 2 at (283, 678). The test verifies the far ridge's points, the spotlight's colours and the two places.
- [x] 3.2 Lounge (L1): set the sideboard, the sofa and the small stage. Add the `backWall` with the wall lamp at the fixed x 366 (owner's answers, 2026-12-05). Put the left table lamp at x 170. Place the nylon guitar at layer 2 (79, 676). Place the vibraphone at layer 1 (300, 656). The test verifies the ridges' point counts (54, 45, 4), the lamp's colours and the two places. A second test verifies that the lamp is clear of the words and the buttons.
- [x] 3.3 Lo-fi (F1): move today's far ridge to `city`. Set the window wall with its lower edge at 144, the shelf, and the desk front at 206. Place the turntable at layer 2 (79, 678). Place the eighth notes at layer 1 (283, 560). The test verifies the city's 32 points, the window edge and the two places.
- [x] 3.4 Library (B1): remove the `window`. Set the window wall with its top at -290 and its lower edge at 118, the bookshelves 18 pt lower than the page's, and the reading table at 206. Place the book stack at layer 2 (330.1, 678). Place the open book on it at layer 2 (330.1, 641), following the stack (owner's answer, 2026-12-05). The test verifies the window edges, the shelf's 99 points, the two places and that the open book rests on the stack in the player.
- [x] 3.5 Cafe (C1): remove the `window`. Set the window wall with its lower edge at 132, the back shelf, and the counter at 202. Place the cup and saucer at layer 2 (58.9, 674). Place the espresso machine at layer 2 (334.1, 674) (owner's answer, 2026-12-05). The test verifies the window edge, the shelf's 90 points and the two places.
- [x] 3.6 Sun and moon in the window Scenes (owner's answer, 2026-12-05, design decision 3): set `sunAngle` to `[141, 90, 39]` in Lo-fi, Library and Cafe. Pass each page's angle to Home's shared sky. The test verifies that the disc stays between the window's sides on Home and in the player.
- [x] 3.7 Words on the walls (owner's answer, 2026-12-05, design decision 10): tune the back wall's `darken` for each Purpose and look, and the far paper's `farTone` in the window Scenes, by the smallest change that gives today's ink 4.5:1 where small text sits and 3:1 where only large text sits. The test renders Home and the player on the 852, 874 and 956 pt iPhones, and the Mac card, with the lights, the cone and the grain, and verifies both targets for every indoor Scene in every Purpose and look (review, 2026-12-05). The Focus and Relax suns' glow is soft enough, and the light Relax sky deep enough, that the kind row, the swipe hint, the player's Section and the Mac card's words keep 4.5:1 over every outdoor Scene in every Purpose and look (owner's answers, 2026-12-05). Where a light lowers a word below its target, lower the light's strength.
- [x] 3.8 Fit the window around the words (review, 2026-12-05, design decision 3). Each view gives the art its words' lowest point: Home's kind row, the player's measured Section and the card's `MenuLayout.cardWordsBottom`. The window's top moves down to 8 pt below the words where they reach it, and the sun or the moon stays inside the window. Verify with unit tests on the 852, 874 and 956 pt iPhones, at the default text size and two sizes larger, with a card test, and with a pixel test of the far layer. Verify on the simulator at a larger text size.

## 4. Window removal

- [x] 4.1 Remove the window drawing of design decision 9. Verify that `grep -rn "ArtWindow\|WindowRoom" Core/Sources Core/Tests` finds nothing. Verify that the Core tests pass. Verify with a unit test that `SceneArt.panel` for Library and Cafe equals the near paper in each Purpose and look.

## 5. Checks

- [x] 5.1 Run the full lint, the full Core tests, both app builds, the iPhone UI tests and the Mac tests. Verify that each passes. The known flakes in `backlog.md` must pass when they run alone.
- [ ] 5.2 Measure Home paging and the player with Jam and Library (design.md, Risks). Use the iPhone, a Release build and the `apple-ios-smooth-ui` method. Also open the Home dock with Library playing and scroll the All scenes tiles. Verify that the Animation Hitches trace shows no more hitches than the same steps with Forest, and that the app's memory in the Allocations or VM Tracker trace stays within 10% of the same steps with Forest.
- [ ] 5.3 Install the build on the iPhone and the Mac for the owner's check (design.md, "Owner check"). Record the owner's answers in `backlog.md`.
