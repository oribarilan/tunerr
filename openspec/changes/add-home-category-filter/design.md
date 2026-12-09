# Design

## Context

See proposal.md for why. The scene-finder delta in this change has the requirements.

Home today:

- `ListenStream.scenes(for:in:)` in Core builds each Purpose's stream from the catalog: every Scene that fits, in the spec order, then the Scenes that the order does not list, in catalog order. `SceneKind.allCases` is already Nature, Urban, Music, Noise, which is the order the owner asked for.
- `ListenView` (iPhone) draws the stream, the Purpose words, the captions and the dock from `ListenMotion`, and runs Surprise me through `PlayHistory.surprise(from:)`.
- The last Purpose and the last pick are not stored on their own. `PlayHistory` derives them from the play records in SwiftData. The Mac's `ScenePlayback` keeps its last Purpose in `UserDefaults` under `lastPurpose`, and `PlaybackSettings` keeps the settings there too.
- All scenes already offers only the kinds that have Scenes, and `SceneCatalog.groups(fitting:)` drops empty kinds for the Mac menu.

Which Scenes fit which Purpose (`Resources/Scenes/*.json`, 2026-12-03):

| Kind | Relax | Focus | Sleep |
|---|---|---|---|
| Nature | 6 | 6 | 6 |
| Urban | Library | Library, Train ride | Train ride |
| Music | 5 | 5 | 4 (no Techno) |
| Noise | Noise | Noise | Noise |

So today every kind has at least one Scene in every Purpose, and all five words show in all three rows. That changes once Hide people sounds removes Scenes from the streams, or when a Scene file changes.

Geometry on the iPhone 18 Pro (402 × 874 pt, with the 62 pt top inset that the mockup uses), which every number below uses: the Purpose words' frame starts at the top inset + 44 (y 106) and the current word's middle is at y 136. The swipe hint's middle is at y 176. Home's sun arc puts the Focus sun's middle at y 208 (874 − 366 − 300) with a 74 pt disc, so the disc spans y 171 to 245. The mockup puts the row's middle at about y 209, right across the sun.

## Goals / Non-Goals

**Goals:**

- All filter logic and the memory of each Purpose's kind live in Core, so a later Mac filter or a test needs no iPhone code.
- The row never makes text unreadable over the sun, in light or dark mode, on any iPhone height.
- No new SwiftData model.

**Non-Goals:**

- Any change to the player's sky or the lock-screen art.
- A per-kind order inside the filtered stream. A filtered stream keeps the full stream's order.

## Decisions

### 1. The filter lives in `ListenStream`

Add to `ListenStream`:

- `kinds(for purpose:in:)`: the kinds that have a Scene in `scenes(for:in:)`, in `SceneKind.allCases` order.
- `scenes(for purpose:kind:in:)`: the stream of `scenes(for:in:)` with only that kind, or the full stream when the kind is nil (All).
- `shownKind(_ saved:for:in:)`: the saved kind if `kinds(for:in:)` has it, else nil. This is the fallback to All.
- `page(of sceneID:in:)`: the index of that Scene in a stream, or 0.

Everything builds on `scenes(for:in:)`, so when the profile's Hide people sounds and Steady first change that stream, the row and the filter follow with no extra work. No app keeps a list of kinds or Scenes.

### 2. A kind with no Scenes does not show

A kind that has no Scene in a Purpose's stream gets no word in that Purpose's row. A word that leads to an empty stream is a dead end, and VoiceOver would read it for nothing. The rest of the app already works this way: All scenes offers only kinds that have Scenes, the Mac menu drops empty groups, and the owner chose to hide unfit Scenes on Home. It also makes the fallback rule simple: a saved kind that is not in the row shows as All.

The other option was a dimmed, disabled word, so that every row has the same five words. I rejected it because it adds a state to style, to test and to explain, and Home has no other disabled control.

### 3. The chosen kinds live in `UserDefaults`

A new `HomeKinds` class in `Common/Home/` (`@MainActor @Observable`) keeps one value per Purpose under `homeKind.relax`, `homeKind.focus` and `homeKind.sleep`, using `Purpose.storedName` for the key and `SceneKind.rawValue` for the value. All removes the key. A missing key, or a value that is no longer a `SceneKind`, reads as All. It takes `defaults: UserDefaults = .standard` so the unit tests use their own suite, as `PlaybackSettings` does.

Home derives its last Purpose and last pick from the play history, but a kind choice is not a play, so it has no record to hang on. A new SwiftData model would mean a schema change for three short strings. `UserDefaults` is what the Mac already uses for `lastPurpose` and what Settings uses, it stays on the device, and it does not sync.

The fallback to All happens when Home reads the value and never writes. If a kind is empty for a while (a Scene file changes during development, or Hide people sounds is on), the listener's choice comes back when the kind has Scenes again. The listener's next tap replaces it anyway.

In a debug build, `-emptyStore` also removes the three keys, so UI tests start from All. A test can set a kind with the launch argument `-homeKind.focus music`, which `UserDefaults` reads for free.

### 4. The row sits under the words, the hint goes above them, and the sun stays below the row

The owner's notes ask for the row or the Focus sun angle to move, whichever is the smaller visual change. I moved both a little, and moved the hint to make room.

- **Row.** Its middle is 72 pt below the top of the Purpose words' frame (y 178), where the hint is today. Each word's pill is 28 pt tall (y 164 to 192). This is 31 pt higher than the mockup, which keeps the row close to the words it belongs to.
- **Hint.** "Swipe to change" moves above the Purpose words, with its middle 8 pt above the top of their frame (y 98). It still reads as being about the Purpose. It shows until the first Purpose change, as today. It stays left of the top buttons: on the iPhone 18 Pro there are about 22 pt between them, on a 390 pt wide phone about 16 pt.
- **Sun.** On Home the middle of the sun or moon never goes higher than 63 pt below the row's middle: 14 pt to the pill's bottom, 45 pt for the disc and its bright inner glow, and 4 pt of space. Where the arc runs lower, nothing changes. In Focus the sun stays in the middle of the screen and moves 33 pt down (y 208 to 241). Relax (y 381) and Sleep (y 367) do not move. During a swipe through Focus the top of the arc goes flat for a moment, which reads as the same arc.
- **Pull indicator.** Its base moves from the top inset + 149 to the top inset + 166, so it starts below the row instead of under it.

Why the limit and not a new Focus angle: to clear the row, the angle has to move about 25 to 35 degrees, which moves the sun 70 to 100 pt sideways on the iPhone 18 Pro. On a shorter phone the arc sits higher relative to the top inset, so even that angle still crosses the row there. A limit tied to the row works on every height. Keeping the mockup's row place instead would push the sun 64 pt down.

Why the glow counts and not only the disc: in dark mode the ink is the light night ink, and the sun stays pale, so light text over the disc or the bright glow loses almost all contrast. Dark Focus ink in light mode would read, but the rule must hold in both.

The constants go in `ListenLayout` with the other Home layout values: `purposeWordsTop = 44`, `kindRowOffset = 72`, `kindPillHeight = 28`, `kindHitSize = 44`, `swipeHintY = -8`, `sunBelowKindRow = 63`, `pullIndicatorY = 166`. `PlayerLayout` holds the player and the menu, so they do not belong there. The limit is a function, `ListenLayout.sunCentre(onArc:kindRowY:)`, so a unit test can check it. Its `kindRowY` is the row's middle on the screen (`ListenLayout.kindRowMiddle(topInset:)`). `ListenSky` and `PaperSky` take that optional `kindRowY` and keep the sun's middle `sunBelowKindRow` below it. The player and the lock screen pass none and keep their arcs.

The 375 × 667 size of the iPhone SE (top inset 20) is not in the unit tests' list of screens. The iOS 27.0 simulator runtime lists iPhone SE (2nd and 3rd generation) as supported (checked 2026-12-03 with `xcrun simctl list runtimes`), so iOS 27 seems to run on that size. There the row's middle is at y 136 and the limit at y 199, so every sun is held at the limit: Relax moves 25 pt down (from y 174), Sleep 39 pt (from y 160) and Focus 198 pt (from y 1). On the 375 × 812 iPhone 13 mini (inset 50) only Focus moves. The screenshots on the iPhone SE (3rd generation) simulator (task 5.1, 2026-12-03) show the row fitting the width, the hint about 10 pt left of the top buttons, and the sun about 7 pt above the caption's kind line. The kind line stays readable in light and dark mode.

### 5. Hit areas and the swipe

Each word is a `Button` whose hit area is at least 44 pt wide and exactly 44 pt tall, centred on its 28 pt pill. The pills sit 2 pt apart, so the hit areas meet without overlap. At the 14 pt size the five words need about 306 pt, which fits a 390 pt wide phone with room on both sides. The row sits above the Purpose words in z-order, so the 6 pt where the row's hit area meets the current word's frame go to the row. A tap on the current word does nothing, so nothing is lost.

`ListenView` attaches its drag to the whole stage as a simultaneous gesture, which is why a swipe that starts on a Purpose word already works. The row gets the same behaviour for free. To stop a word from also taking a tap at the end of a short sideways drag, the row ignores a tap while `ListenMotion` has a drag locked to an axis or the swipe is not at rest. It also ignores taps while Surprise me moves the stream, as drags do.

### 6. The kind change fades, with or without Reduce Motion

A kind change fades the lands and the captions out over 0.11 s, swaps the stream, and fades them in over 0.22 s, as the mockup does. The sky, the words, the row and the dock stay. At the swap, Home saves the kind, recounts the pages, and sets the page at once with a new `ListenMotion.place(page:)`, so the stream never scrolls to its new page. The lit pill changes words inside the same fade and does not slide. If the listener taps another word during the fade, the latest tap wins at the swap.

With Reduce Motion the change is the same. A fade has no movement, and Home's Reduce Motion rule already swaps slides for crossfades, so there is nothing to reduce.

During a sideways swipe the row uses the captions' fade: `ListenLayout.kindRowOpacity(swipe:entering:)` returns the same factor that `captionOpacity` uses at the current page, and `captionOpacity` calls it, so the two cannot drift apart.

### 7. VoiceOver

- The row is a container labelled "Show in Relax" (or the current Purpose).
- Each word is a button labelled with its name: "All", "Nature", "Urban", "Music", "Noise". The lit word has the selected trait. The other words have a hint: "Shows only Music scenes", or "Shows every scene" for All.
- After the swap, Home posts an announcement with the kind, the count and the page: "Music, 5 scenes. Jam." It says "1 scene" for one. The text comes from `HomeKinds.announcement(kind:count:scene:)` in Core, so a unit test checks it. Focus stays on the tapped word, because the row keeps the same words.
- The words' identifiers are `kind.all`, `kind.nature`, `kind.urban`, `kind.music` and `kind.noise`, for the UI tests.

### 8. Surprise me follows the filter, the last pick does not

Surprise me and the pull to surprise both call `ListenView.surprise()`, which now passes the filtered stream. The last pick stays the last session in the Purpose, whatever its kind. The owner's rule names only Surprise me, and the last pick is a shortcut back to what you played. If it disappeared under a filter, the dock would change when the listener taps a word, which would feel like a bug.

### 9. Pages of the other Purposes

`countPages()` counts each Purpose's filtered stream, and runs again after a kind change. The neighbour's land during a swipe comes from the neighbour's filtered stream at its own page. Each Purpose keeps its own page, as today. At launch each Purpose starts on the first page of its shown kind.

## Risks / Trade-offs

- [A listener may think Scenes are missing from a filtered stream] → The lit word always shows next to the Purpose, and the caption counts the filtered pages.
- [The Focus sun sits 33 pt lower than in the approved M2 look] → The owner checks Home on the iPhone in light and dark mode as the last task.
- [On a narrow phone the hint sits about 16 pt from the top buttons] → The screenshot task also covers the narrowest iPhone simulator, and the hint only shows until the first Purpose change.
- [A short sideways drag on a word could also count as a tap] → The guard in decision 5 and a UI test for a swipe that starts on a word.
- [A stored kind is lost if `SceneKind` renames a case] → It reads as All, which is the same as a first launch.

## Migration Plan

None. On the first launch after the update no key exists, so every Purpose shows All, as it does today.

## Owner check

On 2026-12-03 the owner used the kind row, the launch into Home and All scenes on an iPhone 17 Pro Max and said: "Category row, launch and all feel very good".
