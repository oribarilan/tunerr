# Design

## Context

See proposal.md for why. The scene-finder delta in this change has the requirements.

Home today:

- `ListenMotion` holds a spring for the page of each Purpose and a spring for the sideways swipe. Each Purpose's page changes only by its own vertical moves, Surprise me and a kind change. A swipe leaves the pages as they are.
- `ListenView` gives `ListenMotion` the page count of each shown stream (`pageCounts`). During a sideways drag it draws the neighbour's land and sun from the neighbour's page, and the sky and the words blend toward the neighbour.
- The paths that change Home's Purpose are the sideways drag (a release past 30% or a flick) and a tap on a neighbour Purpose word. Both end in `ListenMotion.stepPurpose`. Launch picks the first Purpose.
- The paths that change a page are the vertical drag, VoiceOver's Next scene and Previous scene (`show(page:)`), Surprise me and the pull to surprise (`surprise(to:)`), and a kind change (`place(page:of:)`).
- The player's Purpose menu changes the Purpose of the session. Home's Purpose and pages do not follow it. All scenes, the bottom row and My Mixes open a player and do not move Home.

## Goals / Non-Goals

**Goals:**

- The mapping is one pure function in Core with unit tests.
- The neighbour's page is right for the whole drag, so the art does not jump when the swipe lands.

**Non-Goals:**

- Keeping the anchor when the app quits. At launch the anchor is the first Scene that Home shows.
- A change to the player's Purpose menu.

## Decisions

### 1. One pure function maps the page

`ListenStream.swipePage(anchor:from:in:)` takes the anchor's id, the index of the current page and the Scene ids of the new shown stream. It returns the anchor's index if the stream has it, else the index clamped to the stream's last page. An empty stream gives 0.

### 2. `ListenMotion` keeps the streams and the anchor

`ListenMotion.streams` holds the Scene ids of each shown stream. It takes the place of `pageCounts`, because the mapping needs the ids. `ListenView` sets it in `countPages()`, as it set the counts.

`ListenMotion.anchor` is set:

- by a vertical drag's release, to the Scene of the page it springs to;
- by `show(page:)`, VoiceOver's page move;
- by `surprise(to:)`, to the pick, when it starts. A Purpose change during Surprise me does not stop the old stream's move, so the old stream still lands on the pick. Surprise me does nothing during a swipe, because its pick would come from the stream that leaves;
- by a kind tap, at once, to the Scene that the kind change lands on (`setAnchor(scene:)`), and again by `place(page:)` at the end of the fade;
- by a pull to surprise, to the first page, where the pull leaves the stream. If Surprise me runs, its pick becomes the anchor;
- when `streams` first gives the current Purpose a Scene, to the Scene that Home first shows.

A swipe does not set it.

### 3. The neighbours' pages are set when a swipe starts

`ListenMotion` puts the pages of both neighbours at their mapped pages at the moment the swipe starts: when a drag locks to the sideways axis, and in `stepPurpose`, which a Purpose word tap calls. Both neighbours are set, because a drag can turn from left to right before it ends. The page that the current stream goes to does not change during a swipe, so a second mapping in the same swipe (the release calls `stepPurpose`) gives the same pages, and nothing jumps. There are two exceptions. A stream that the drag caught in flight still moves to its page (decision 4); its target stays the same. A kind change whose fade ends during a swipe puts the current page at its new place while the pages fade. The kind tap already moved the anchor, so the neighbours map from the Scene that the change lands on. When the neighbour does not have that Scene, the index comes from the page before the change. A drag that springs back leaves the current page as it was. The neighbours' new pages are not seen until the next swipe, which maps them again.

Setting the pages at each swipe, and not keeping them in step with every page move, keeps the rule in one place and costs nothing during a vertical drag.

### 4. The current page is where the stream goes

A drag can catch the stream while it springs to a page. Today a drag that then goes sideways leaves the stream stopped between two pages. Now, when the drag locks sideways, the stream springs on to the page it was going to. The mapping uses that page as the current page, and the anchor already names its Scene.

### 5. A touch that catches a swipe in flight stays sideways

A touch that catches a swipe on its way to a Purpose, or a swipe still in sight (1% or more), locks sideways, even when the finger moves up or down. A vertical move would scroll a stream that is almost hidden, and the swipe would stay frozen. On release, the swipe ends as a swipe does: it changes the Purpose past 30%, or springs back. A touch that catches only the last of a spring back locks to its own direction, and the spring back ends at once, so a scroll right after a spring back scrolls. A sideways drag that catches the pull on its way back lets the pull finish.

### 6. The player's Purpose menu does not move Home

The player's Purpose menu changes the session's Purpose only. When the player closes, Home shows the Purpose and the page it showed before. This keeps today's behaviour and keeps the anchor rule simple: the player does not set the anchor. A tap on Home's page of the session's Scene in another Purpose already moves the Scene to that Purpose.

## Risks / Trade-offs

- [A kind change whose fade ends during a swipe moves the current page under the swipe] → The pages are faded out at that moment, and the anchor moved at the tap. The fade lasts 0.11 s.
- [`pageCounts` leaves the public interface of `ListenMotion`] → Only `ListenView` and the unit tests used it.

## Migration Plan

None. Nothing is stored.
