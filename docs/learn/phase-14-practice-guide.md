# Learning guide: Phase 14, the first-run practice guide

This guide explains Phase 14. At the end of setup, TakeTray now offers a two-minute practice run: the person turns Shooting mode on, adds five sample clips, tags them into a reel (skipping one bad take), and sends the reel to an editor, on the app's own screens, with nothing real touched. A glowing ring lights the one control to use next, and a small note says what to do. The phase also builds the other half of an old owner decision, **D-212**: the question "Mark as Ready to edit?" no longer pops up after a timer. It waits until the person is back from the editor.

Every snippet is real code from this repository. You don't need to know Flutter or Android well to follow it; basic programming knowledge is enough.

## How to read this guide

- **Order.** The task sections follow the order the phase was built. The status questions come first (Task 1), then the sample clips (Task 2), then the two parts of the design system that draw the guide (Tasks 3 and 4), then the guide's steps and pages (Tasks 5 and 6), the practice run itself (Task 7), the screens it lights (Task 8), the layer that shows each step (Task 9), the start card and Replay (Task 10), the proof that nothing leaked (Task 11), and the phone tests written without a phone (Task 12). After them come the deep dives that several tasks share, and the closing summary.
- **Names you will meet.** `D-xx` is an entry in `docs/decisions.md`; this phase's are D-213 to D-224. The owner's design is D-211 (the guide) and D-212 (the status questions). `R14-n` is a ruling that filled a gap in the spec, and `F-n` is a finding of the pre-flight check; both are listed in the decisions they belong to. The spec is `design/handoff/practice-guide.md`, and the hub's screens 46 to 53 show the result.
- **Commands.** Run them from the repository root, through the wrappers in `tool/`. A test in the design system package runs with `cd packages/taketray_ui && ../../tool/flutter test <file>`; one in the app with `cd app && ../tool/flutter test <file>`.
- **Seven words.**
  - A **beat** is one thing the guide asks the person to do. There are 13 beats in seven **steps**.
  - The **note** is the small card that tells the person what to do. The **lit control** is the control it points to.
  - The **hole** is the cut-out in the dark layer over the screen that lets the lit control show and be tapped. The **dim** is the dark layer.
  - A **stand-in** is a fake that answers like a real part of the phone (the camera folders, the editors, notifications) but does nothing real.
  - A **container** is Riverpod's store of providers. The app has a real one; the practice has its own.
  - The **hand-off page** is the guide's page that stands in for CapCut, Edits, VN or Other app….
  - A **golden** is a stored picture a test compares the screen against.
- **Every task section has the same shape:** **what we built**, **why TakeTray needs it**, **key ideas** (with short snippets of real code), **where it lives**, **try it yourself** and **decisions**.
- **Test-driven.** Every task wrote its edge-case tests first and saw them fail ("red"), then wrote the code, then broke the code on purpose to see that a test noticed (a "mutation check"). The "try it yourself" parts name some of those mutants. Where a test could only be written after the code (the isolation proof and the Patrol flows), the task says so.
- **Numbers come from the design.** Every size, colour and duration is a named constant (`TtMetrics.…`, `TtColors.…`) with the line of the design's CSS or JavaScript that it copies written above it.
- **No phone until the end.** Tasks 1 to 13 ran on no phone at all. The S24 check is Task 14, after this guide was written, so this guide cannot say how the guide feels on the phone. `docs/dev-setup.md` ("Phase 14 check") lists what the owner looks at.

## Contents

1. [Task 1: Questions that wait for the person to come back](#task-1-questions-that-wait-for-the-person-to-come-back)
2. [Task 2: Five sample clips, made by a tool](#task-2-five-sample-clips-made-by-a-tool)
3. [Task 3: The note and the glow](#task-3-the-note-and-the-glow)
4. [Task 4: The overlay, the targets and the TalkBack proxy](#task-4-the-overlay-the-targets-and-the-talkback-proxy)
5. [Task 5: The beats, worked out from the state](#task-5-the-beats-worked-out-from-the-state)
6. [Task 6: The hand-off page and the done page](#task-6-the-hand-off-page-and-the-done-page)
7. [Task 7: The practice run](#task-7-the-practice-run)
8. [Task 8: The lit controls on the real screens](#task-8-the-lit-controls-on-the-real-screens)
9. [Task 9: The coach layer and step 2's clips](#task-9-the-coach-layer-and-step-2s-clips)
10. [Task 10: The start card and Replay](#task-10-the-start-card-and-replay)
11. [Task 11: Proving nothing leaked](#task-11-proving-nothing-leaked)
12. [Task 12: The Patrol flows](#task-12-the-patrol-flows)
13. [A question that waits for you to come back](#a-question-that-waits-for-you-to-come-back)
14. [Two containers, one app](#two-containers-one-app)
15. [Running real screens on fake data](#running-real-screens-on-fake-data)
16. [A spotlight that follows a widget](#a-spotlight-that-follows-a-widget)
17. [Deriving the step from the state](#deriving-the-step-from-the-state)
18. [Proving nothing leaked](#proving-nothing-leaked)
19. [What the phase leaves you with](#what-the-phase-leaves-you-with)

## Task 1: Questions that wait for the person to come back

### What we built

D-212 as code. After **Edit video** sends a reel to CapCut or Instagram Edits, TakeTray used to wait 1.3 seconds and then ask "Mark Goa as Ready to edit?", whether or not the person was in the editor yet, so the question could sit on top of a tap the person was making. Now one object, `StatusOffers`, holds at most one such question. It asks when the person is back from the editor and on that reel's page, and it drops the question if the person moved on, or if the editor never came to the front. The "Mark as Published?" question after **Done editing** follows the same idea with a simpler rule.

### Why TakeTray needs it

The practice guide's last real step is a send to an editor. A question that steals a tap or covers a screen would be worst in the guide, and it was already a bug in the real app (`docs/later.md` had it as "Mark as Ready to edit? steals a tap"). The fix is the same either way, so it was built first.

### Key ideas

**1. One pure function judges the question.** Given what is waiting and what the screen looks like now, it answers ask, hold or drop. It reads no clock, no router and no widget, so a table of cases tests it:

```dart
OfferVerdict judgeOffer(PendingStatusOffer offer, OfferScene scene) {
  final calm = !scene.popupOpen && scene.choosingReelId == null;
  final location = scene.location;
  if (offer.status == ReelStatus.published) {
    return location == offer.armedAt && calm
        ? OfferVerdict.ask
        : OfferVerdict.drop;
  }
  if (location.path == Routes.reel(offer.reelId)) {
    return calm ? OfferVerdict.ask : OfferVerdict.drop;
  }
  final jobId = offer.copyJobId;
  if (jobId == null) return OfferVerdict.drop;
  …
  return ownCopyScreen ? OfferVerdict.hold : OfferVerdict.drop;
}
```

"Calm" means no popup is open and no clips are being chosen. The Published question compares the whole location (path and query), so a different page of the same reel does not count.

**2. The editor must have come to the front.** The question is armed when the send happens. If the app is not paused (the editor did not take the screen) within 2 seconds, the question is dropped and a line is logged. If it is paused, the question waits for the next `resumed`, which is the person's return.

**3. A copy screen holds the question instead of dropping it.** When a CapCut send also copied photos (Phase 13), the return opens TakeTray's own copy screens. They are not "moving on". The verdict is hold, and the question is asked when the person is back on the reel's page.

**4. The copy screen needs a moment to open.** On the return, the question reads the copy job once more and waits one frame before it judges. Two things listen to the same return, and the order they fire in must not decide the outcome. `CopyJobController.onResume` therefore shares one engine read between its callers (`_resumeRead ??= …`).

### Where it lives

- `app/lib/features/editors/view_models/status_offers.dart` and its `.g.dart`.
- `app/lib/features/editors/view_models/copy_job_controller.dart`, `views/editor_sheet.dart`, `views/done_editing_dialog.dart`.
- `app/test/features/editors/status_offers_test.dart` (40 tests), `app/test/support/lifecycle_steps.dart` (`roundTripToEditor`).

### Try it yourself

```sh
cd app && ../tool/flutter test test/features/editors/status_offers_test.dart
```

Then break it: change `editorFrontWindow` from 2 s to 3 s. A test that sends the pause at 2.1 seconds notices. Or remove the one-frame wait after the engine read: every CapCut-split test fails.

### Decisions

- D-213 (builds D-212; amends D-126 and D-128).

## Task 2: Five sample clips, made by a tool

### What we built

Five short clips and five poster pictures (a bus, a bowl of soup, a bad night take, a river and a sunset), bundled in `app/assets/practice/` and made by `tool/make_practice_clips`. The clips are the design prototype's own pictures, rendered by headless Chrome and turned into moving H.264 video by ffmpeg: a slow push-in and a small pan. The bad take is the dark picture made darker, blurred, tilted and shaky, so that it looks like an accidental shot from a pocket. All five clips together are about 0.23 MB.

### Why TakeTray needs it

The guide has to have clips to tag, and the person has none yet (setup just ended). The clips must be small, must never be a real person's, and must be reproducible: the tool can make them again, and a second run gives the same bytes.

### Key ideas

**1. The bad take is a flag, never a position.** Anything that needs "the accidental clip" asks `PracticeSample.bad`, not "the third one", so a re-ordered list cannot move the Skip beat to a good clip.

**2. Copies, and a sweep.** A run copies the five clips into `<cache>/practice/` (an app cache folder, not the gallery), and deletes the folder when it ends. If the app is killed in the middle, the next app start deletes a leftover folder first. A failed copy deletes what it wrote and throws one named error, so no half-copy is left.

**3. The tool names what is missing.** Chrome, Node, ffmpeg and ImageMagick are found by an environment variable, then `PATH`, then known places. A missing one is named and nothing is touched; the new files are built in a temporary folder and moved in only when all ten exist.

### Where it lives

- `tool/make_practice_clips`, `app/assets/practice/`.
- `app/lib/features/practice_guide/practice_samples.dart`, `app/test/features/practice_guide/practice_samples_test.dart` (15 tests).

### Try it yourself

```sh
tool/make_practice_clips --check
cd app && ../tool/flutter test test/features/practice_guide/practice_samples_test.dart
```

Then break it: move `bad: true` from `bad_take` to `river`. Two tests notice. Or make `copy` leave what it wrote when it fails: "a missing asset: no practice folder is left" notices.

### Decisions

- D-214 (amends D-138; R14-6, R14-19).

## Task 3: The note and the glow

### What we built

Three pieces of the design system package, `taketray_ui`: `TtCoachNote` (the card with the step, the title, the body and, on step 2, a button), `placeCoachNote` (the function that decides whether the note goes above or below the hole, and where its arrow points) and `TtCoachGlow` (the breathing ring and halo round the lit control).

### Why TakeTray needs it

The note is the guide's voice. Where it goes depends on the screen, so the rule for where is a pure function a table of cases can test, and the look is a component with goldens, like every other piece of the design system.

### Key ideas

**1. Placement is a pure function.** `placeCoachNote` takes the area, the hole and the note's height and returns the side, the top, the arrow's x and the maximum height. It prefers below the hole, and falls back to the larger side when neither fits (the note is then cut and its body scrolls). It keeps 8 dp clear of the status and navigation bars (R14-11) and 40 dp from the top on a video screen.

**2. The note is measured without an arrow first.** The arrow is drawn outside the box, so the note measures the same with or without it. The overlay lays the note out once with no side, learns its height, places it, and then builds it with the real side and arrow.

**3. One semantics node, read first.** A screen reader reads the note (as "Practice guide, step 1 of 7. …"), then the lit control, then Skip guide, last. The note is a live region, so a new note is announced by Android itself.

**4. Reduced motion removes movement only.** At "Remove animations" the ring stays (still, 3 dp, with a faint 4 dp ring round it), and the breathing stops.

### Where it lives

- `packages/taketray_ui/lib/src/components/coach_note.dart`, the constants in `tt_metrics.dart` and `tt_colors.dart`.
- `packages/taketray_ui/test/components/coach_note_test.dart` (69 tests), `coach_note_golden_test.dart`, `widgetbook/lib/components/coach_note.dart`.

### Try it yourself

```sh
cd packages/taketray_ui && ../../tool/flutter test test/components/coach_note_test.dart
```

Then break it: make `placeCoachNote` prefer above. A test with a hole where both sides fit notices (its first version used a hole where only below fit, and the mutant survived until the test was changed).

### Decisions

- D-215 (R14-11).

## Task 4: The overlay, the targets and the TalkBack proxy

### What we built

`TtCoachOverlay`: the dim with a hole, painted above the app. With it come `TtCoachTarget` (a widget that registers a control under an id so the overlay can find it), `TtCoachTargets` (the registry) and `TtCoachProxy` (what a screen reader sees in the lit control's place). The shooting mode switch, the nav pill's items and the "All done" button gained an optional id, so the overlay can light them.

### Why TakeTray needs it

The guide lights real controls on real screens, so the overlay needs to find where a control is on every frame, let a tap reach only that control, and keep a screen reader away from everything dimmed.

### Key ideas

**1. The hole is read after every frame.** The overlay does not trust a rectangle it calculated once. After each frame it asks the registry where the control is now (`getTransformTo` handles any box in the tree) and moves the hole only if it changed. That is the spotlight that follows a widget (see the deep dive below).

**2. Only the control's own bounds take taps.** The hole has a margin round the control, but a tap in the margin over a neighbouring button must not reach it. The dim's `hitTest` lets a pointer through only inside the lit control's rectangle:

```dart
@override
bool hitTest(BoxHitTestResult result, {required Offset position}) {
  if (!size.contains(position)) return false;
  final through = pass;
  result.add(BoxHitTestEntry(this, position));
  return through == null || !through.contains(position);
}
```

Everywhere else the dim claims the tap, calls `onBlockedTap`, and the note nudges.

**3. A drag from the hole is held.** A review found that dragging from the lit control scrolled the page under the overlay and the control left the screen. The hole passes taps (and a long press where a beat needs one), not drags (R14-21).

**4. One announcement mechanism.** The brief planned both a live region and `SemanticsService.sendAnnouncement`. Flutter's Android bridge already announces a live region whose label changes, including a node that appears with a label, so a second call would be read twice. Only the live region is used; Task 14's TalkBack check confirms one read.

### Where it lives

- `packages/taketray_ui/lib/src/components/coach_overlay.dart`, `shooting_mode_card.dart`, `nav_pill.dart`, `tag_done.dart` (the ids).
- `packages/taketray_ui/test/components/coach_overlay_test.dart`, `widgetbook/lib/components/coach_overlay.dart`.

### Try it yourself

```sh
cd packages/taketray_ui && ../../tool/flutter test test/components/coach_overlay_test.dart
```

Then break it: let a tap in the hole's margin through. "A tap in the 6 dp margin over a neighbour is absorbed and nudges" fails.

### Decisions

- D-216 (R14-21; pre-flight F1, F6, F8).

## Task 5: The beats, worked out from the state

### What we built

`beatOf`, a pure function that takes the practice's state (its router location, how many sample clips landed, how many wait in To tag, whether Shooting mode is on, whether the editor sheet is open, and the tag player's clip) and returns one of the 13 beats. Beside it are `stepOf`, `noteOf` (the title, body and step of each beat) and the lit control of each beat, and 31 strings in `app_en.arb`.

### Why TakeTray needs it

Back, a paused app, an editor sheet that closes: any of them can put the person on any screen of the guide. If the guide stored "I am on step 4", it could be wrong. If it works the step out from what is on the screen, it cannot be.

### Key ideas

**1. The beat is never stored.** It is read from the facts each time. The rules are an ordered list, in the order of `guide.js`'s `beatOf`:

```dart
if (path == Routes.practiceDone) return PracticeBeat.done;
if (path == Routes.practiceSend) return PracticeBeat.send;
if (path == Routes.tagPlayer) { … }
if (path == Routes.reel(f.reelId)) {
  return f.sheetOpen ? PracticeBeat.editor : PracticeBeat.edit;
}
if (path == Routes.toTag) return PracticeBeat.startTagging;
if (f.recorded > 0 && f.pending == 0 && !f.filming) return PracticeBeat.reel;
```

The order matters: a page the guide owns wins over everything, the screen the person is on comes before the counts.

**2. A lag in one source must not flip the step.** While the five clips land, the clips list and To tag's stream are two sources, and the stream can be a moment behind. A `filming` fact, set before the first clip is inserted, keeps step 2 on until the landing is over (finding F9).

**3. The query never matters.** `?from=`, `?done=` and `?editor=` are cut off before the path is compared, so a page's beat does not depend on its flags.

### Where it lives

- `app/lib/features/practice_guide/view_models/practice_beats.dart`, `app/lib/router/routes.dart` (`practiceSend`, `practiceDone`).
- `app/test/features/practice_guide/practice_beats_test.dart`, `app/test/router/practice_routes_test.dart`.

### Try it yourself

```sh
cd app && ../tool/flutter test test/features/practice_guide/practice_beats_test.dart
```

Then break it: drop `!f.filming` from rule 5. The test with a lagging To tag stream notices.

### Decisions

- D-217 (R14-12; F4, F9).

## Task 6: The hand-off page and the done page

### What we built

Two pages the guide owns. The **hand-off page** (step 6) says what happens next in real use: CapCut and Edits open now with the reel, VN gets a copy of the clips, Other app… opens Android's share menu. It shows a dark card standing in for the editor, with the practice reel's four clips sliding in, numbered in filming order. The **done page** (step 7) shows the loop (On, Film, Off, Tag, Edit) and **Finish**. The page frame, the loop and four small providers, called the seams, came with them.

### Why TakeTray needs it

The guide must not open another app. The hand-off page is where a real send would have gone, and it tells the person so. The card is neutral: it does not look like CapCut, so the guide teaches the step without implying an endorsement.

### Key ideas

**1. The seams are the only places the practice differs.** `practiceMode` (false in the real app), `practiceReelId` and `practiceExit` (which throw in the real app, because only a practice has them) and `practiceHandOff` (null in the real app). A real screen reads one of them, and the rest of the screen does not know about the guide.

**2. An exit that runs once.** Skip guide, Finish and the Leave dialog all end the run through one `PracticeEnder` per container. While an exit is pending, and after it finished, any further call does nothing, and **Next** does nothing while the run is ending. A first version kept the guard on each page; a Skip followed by Next and Finish could start a second exit (the Task 6 review). An exit that fails is logged by type and can be tried again.

**3. The headline takes the focus.** Each page's headline is a heading and receives the screen reader's focus when the page appears.

### Where it lives

- `app/lib/features/practice_guide/practice_seams.dart` and, in `app/lib/features/practice_guide/views/`, `practice_handoff_screen.dart`, `practice_done_screen.dart`, `practice_loop.dart` and `practice_page.dart`.
- `app/test/features/practice_guide/practice_pages_test.dart` (58 tests), `practice_pages_golden_test.dart`.

### Try it yourself

```sh
cd app && ../tool/flutter test test/features/practice_guide/practice_pages_test.dart
```

Then break it: move the "ending" guard back onto one page. The test that taps Skip guide, then Next, then Finish gives two exits and fails.

### Decisions

- D-218 (R14-5, R14-14; F4).

## Task 7: The practice run

### What we built

The run itself. `PracticeRunner` starts one: it copies the samples, opens an in-memory database with the practice reel, builds the practice container, router and stand-ins, and swaps them into the app. `PracticeRunner.end` undoes it all: the real router comes back, the memory database is closed and the sample folder is deleted. The run has seven stand-ins for the phone's bridges, a router with its own Back handling, a Leave dialog and a sweep at app start.

### Why TakeTray needs it

This is the isolation promise of D-211: the person's own reels, clips and Shooting mode are never read or changed, and the practice data is dropped when the guide ends.

### Key ideas

**1. A separate container, not a nested scope.** The handoff said "a nested `ProviderScope`". The next deep dive explains why that would have leaked; the run's container has no parent at all (R14-1).

**2. The router swap.** While a run is on, the app's `MaterialApp.router` is given the practice router's delegates, and a `_PracticeScope` wraps the router in the practice container (see "Running real screens on fake data").

**3. Every Back asks.** The practice router gets a Back-button dispatcher that opens the Leave dialog (or closes it when it is open), and its root page is wrapped in `PopScope(canPop: false)`, so Android 16's predictive Back always hands Back to Flutter and never closes the app on the practice Home (R14-10).

**4. A kill mid-guide.** The memory database dies with the process; the next app start deletes `<cache>/practice/` before anything else reads the cache (R14-18).

### Where it lives

- In `app/lib/features/practice_guide/`: `view_models/practice_run.dart`, `practice_scope.dart`, `practice_stand_ins.dart`, `practice_router.dart` and `views/leave_practice_dialog.dart`; and `app/lib/app.dart`.
- `app/test/features/practice_guide/practice_run_test.dart` (19), `practice_stand_ins_test.dart`, `practice_support.dart` (`PracticeHarness`).

### Try it yourself

```sh
cd app && ../tool/flutter test test/features/practice_guide/practice_run_test.dart
```

Then break it: give the container `parent: real`. The override-table test and the isolation test fail ("a practice write reached the real db"). Or drop one row of `practiceOverrides`: the 20-row table test names the row.

### Decisions

- D-219 (R14-1, R14-2, R14-10, R14-15, R14-18; F5, F10, F16, F19).

## Task 8: The lit controls on the real screens

### What we built

Each control the guide lights became a `TtCoachTarget` on the person's own screen: the Shooting mode switch and card, the To tag tab, a reel card, **Start tagging**, **Edit video**, a reel chip and **Skip** in the tag player, **See your reels**, and the editor sheet's list of rows. Two practice behaviours were added to real screens: the tag player reel chip's long-press (Pick several) is switched off while the practice is on, and the editor sheet, when it has a hand-off, sends a row tap to the hand-off page and never to a send, a share or a VN copy.

### Why TakeTray needs it

The guide shows the real app. Real screens must keep working exactly as before when no guide runs, and each lit control must be one the overlay can find and a screen reader can use.

### Key ideas

**1. A target with no scope is nothing.** `TtCoachTarget` with no `TtCoachScope` above it builds only a keyed subtree, so the seven screens that gained one behave as before in the real app. Each target carries a proxy with the control's own label, role and state, so TalkBack gets the real control's words.

**2. Characterize before you change.** Before touching any screen, tests recorded what a screen reader sees there (bounds, labels, flags, child counts) on the old code. They stayed green after the change. One change would have broken them: the editor sheet's rows wrapped in a `Column`, which makes TalkBack see 3 children instead of 6. So the wrapper exists only while a coach scope is above the sheet.

**3. Keys carry the reel id.** Two reel chips in one dock with the same `ValueKey` would throw. Keys are `guide.reelChip.<id>`, `guide.reelCard.<id>` (R14-13).

**4. The editor seam is one place.** The sheet checks the hand-off before any send, share or VN route, so CapCut, Edits, VN and Other app… are all covered by one `if`. The stand-in bridges refuse every launch as a second wall (R14-5).

### Where it lives

- `PracticeTargets` (the ids) in `app/lib/features/practice_guide/view_models/practice_beats.dart`, and the screens' files under `app/lib/features/{shooting_mode,shell,reels,tagging,editors}/`.
- `app/test/support/characterizations.dart`, and each screen's tests.

### Try it yourself

```sh
cd app && ../tool/flutter test test/features/editors/editor_sheet_test.dart
```

Then break it: always wrap the editor rows in a `Column`. The recorded child count (6) fails.

### Decisions

- D-220 (R14-4, R14-5, R14-13, R14-14).

## Task 9: The coach layer and step 2's clips

### What we built

`PracticeCoachLayer`, the widget that puts the overlay over the practice run and feeds it the beat. With it, `PracticeGuideController` (the nudges and the sample clips that land) and `PracticeFilmControl` (step 2's **Add 5 sample clips** button, which turns into five dashed slots that fill with the clips' pictures).

### Why TakeTray needs it

Task 5 knows the beat, Task 4 can draw a hole, Task 7 has the run. This task joins them: it reads the facts from the practice container and router, asks `beatOf` which beat it is, finds the lit control, and tells the overlay.

### Key ideas

**1. The facts, not the clicks.** The layer watches the practice router's top page (a delegate listener) and whether a popup is open, plus the clips and Shooting mode. It never listens for "the person tapped Skip".

**2. The location is the top page's.** `routerDelegate.currentConfiguration.uri` stays on `/to-tag` after a **push** (go_router 18). The layer reads `GoRouter.state.uri`, which follows the top route. Without this, **Start tagging** and the editor rows seemed to do nothing.

**3. Clips land one at a time.** Sample *k*'s time shot is the moment **Add 5 sample clips** was tapped, plus *k* seconds (R14-19), and one clip lands every 450 ms from 300 ms, with "Adding clips… 3 of 5". At reduced motion all five land at once, with no timer: the order is the same, only the movement is gone.

**4. Skip on the bad take.** On the bad clip only **Skip** is lit, and the reel chips are blocked.

**5. Bring it into view.** A lit control that is off screen is scrolled into view before it is lit, with `Scrollable.ensureVisible`, found through the registered target's element.

**6. Everything but the lit control is absorbed.** Settings (Send error log) and the New reel sheet (clipboard paste) are therefore unreachable during a run.

### Where it lives

- `app/lib/features/practice_guide/view_models/practice_guide_controller.dart`, `views/practice_coach_layer.dart`, `views/practice_film_control.dart`.
- `app/test/features/practice_guide/practice_guide_test.dart` (23 tests).

### Try it yourself

```sh
cd app && ../tool/flutter test test/features/practice_guide/practice_guide_test.dart
```

Then break it: mark `filming` after the first insert instead of before. "Add 5 sample clips: one clip every 450 ms" fails.

### Decisions

- D-221 (R14-19, R14-21; F9, F12).

## Task 10: The start card and Replay

### What we built

The **start card**: a sheet on Home when setup ends, "Take a 2-minute practice run?", with **Start** and **Skip**. **Settings › Help › Replay the guide** starts the run again. A new phone-state flag, `practiceGuideOffered`, decides whether Home shows the card or the old "Going out to shoot?" tip.

### Why TakeTray needs it

The guide is offered once, at the moment the person has just set up and is about to shoot, and can be started again from Settings whenever they want.

### Key ideas

**1. Two derived answers, one rule.** `OnboardingFlags` has `startCardDue` and `homeTipDue`:

- the card is due when setup is done, the tip was not seen and the guide was not offered;
- the tip is due when setup is done, the tip was not seen and the guide *was* offered.

So the two never show together and one is never skipped. Someone who dismissed the tip before this phase never sees the card (R14-3).

**2. The flag is marked on an answer, not on showing.** A kill with the card open would otherwise lose it for ever. `start` marks the flag itself, for both origins, so a person who replays from Settings before ever seeing the card is not offered it later.

**3. A failed start says so.** If the samples cannot be copied, a snack says "Couldn't start the practice run. Try again." (R14-22), nothing is marked and the card asks again at the next Home. Both callers (the card and Replay) catch a throwing `start`, log its type only and show the snack.

**4. Two quick taps start one run.** Replay goes through `OpenOnce.openSlow`, because the samples are copied first and the window stays shut until `start` answers.

### Where it lives

- `app/lib/features/practice_guide/views/practice_start_sheet.dart`, `practice_start_host.dart`, `app/lib/features/settings/views/settings_rows/help_group.dart`, `app/lib/data/repositories/phone_state_repository.dart`, `app/lib/features/onboarding/view_models/onboarding_controller.dart`.
- `app/test/features/practice_guide/practice_start_test.dart` (28 tests) and its goldens.

### Try it yourself

```sh
cd app && ../tool/flutter test test/features/practice_guide/practice_start_test.dart
```

Then break it: mark the flag when the card shows. "The card shows again after a kill while it was open" fails.

### Decisions

- D-222 (amends D-135 and D-142; R14-3, R14-22; F11, F21).

## Task 11: Proving nothing leaked

### What we built

Tests only; no change to the app was needed. Twelve isolation tests run the whole guide over a **real database file** with a person's own data in it, and then compare. Fifty goldens (screens 47 to 53 of the hub, light and dark, with 2× text and reduced motion states) show every beat.

### Why TakeTray needs it

"Nothing real is touched" is the promise people will rely on. A promise like this is only worth what its test is worth, so the test is built to fail loudly if any real write or read ever appears (see the deep dive "Proving nothing leaked").

### Key ideas

**1. A seeded phone.** The test app starts on a database file in a temporary folder with 3 reels, 12 clips, a CapCut edit session, 3 references and Shooting mode on, with thumbnails written. The test first checks that the seed is what it thinks it is.

**2. Compare the file, not just the rows.** After the run, the database's WAL is checkpointed and the main file's bytes are compared with the bytes before, and so are the `-wal` file, every table in row order, and the cache folder's listing.

**3. Mutation checks that mean something.** Eight mutants were applied (seven ideas, one of them in two forms), each a way a leak could really happen: the practice reads the real database, a stand-in forwards a call to the real bridge, the real phone-state repository is added to the overrides, the end does not delete the sample folder, the sweep is missing, the thumbnail cache is the real one. Each one fails a named test. One literal mutant survived and is explained, not hidden: calling `super.setOn` in the practice's Shooting mode stand-in is not a leak, because inside the practice container it reaches only the stand-ins and the memory database.

**4. The tests are characterization tests.** They cannot be written red first, because they describe code that already exists; they are recorded green and then proved by the mutants.

### Where it lives

- `app/test/features/practice_guide/practice_isolation_test.dart` (12 tests), `practice_golden_test.dart` (50 goldens), `practice_support.dart` (`PracticeHarness.withRealData`).

### Try it yourself

```sh
cd app && ../tool/flutter test --timeout 60s test/features/practice_guide/practice_isolation_test.dart
```

Then break it: remove the line in `PracticeRunner.end` that deletes the sample folder. "Leave at step 5 over real data" fails because the folder is still there.

### Decisions

- D-223 (amends D-211's "Built by" line).

## Task 12: The Patrol flows

### What we built

Patrol is the tool that drives the real app on a real phone. Task 12 wrote its flows without a phone: `practice_guide_test.dart` (setup to Finish, Replay with Back and Leave, and every installed editor's hand-off), the D-212 flows in `editors_test.dart` and `photos_test.dart`, and the start card in `onboarding_test.dart`. A small helper, `simulateEditorRoundTrip`, sends the lifecycle messages of an editor's round trip (inactive, hidden, paused, then back) so a flow can test the Ready question without really opening an editor.

### Why TakeTray needs it

The widget tests prove each part; only the phone proves the whole on Android. The guide needs the phone for Back and the gesture, the system bars, TalkBack and 120 Hz. Writing the flows first means the phone run only has to run them.

### Key ideas

**1. The editor never takes the screen.** The test's editors hook records intents, so no editor, store or share sheet opens. The round trip is simulated through `SystemChannels.lifecycle`, inside the 2 second window.

**2. "Absent" is checked frame by frame.** `expectNoReadyQuestion` pumps one frame at a time for 3 seconds and then checks that no dialog of any kind is up. A single check after a long wait could miss a question that came and went.

**3. Guards for what cannot run on the host.** A host test (`practice_guide_source_test.dart`, 17 tests) checks the flows' names (no `/`, which Patrol cannot use in a title), their tear-down, and that the editors flows assert the absence of the question.

**4. A merge, not a cherry-pick.** The Phase 13 branch's slash-free titles were brought in by merging that branch (R14-23). Phase 13's own phone check and PR are still pending.

### Where it lives

- `app/patrol_test/practice_guide_test.dart`, `support/practice_finders.dart`, `support/ready_question.dart`, `support/lifecycle.dart`, and `app/test/patrol_support/practice_guide_source_test.dart`.

### Try it yourself

```sh
cd app && ../tool/flutter test test/patrol_support
```

Then break it: put a `/` in a flow's name. "Has the three flows, named with no /" fails. The flows themselves run on the S24 in Task 14 (`tool/patrol test -d RZCY80PHWCZ -t patrol_test/practice_guide_test.dart`).

### Decisions

- D-224 (amends D-143, D-197 and D-209; R14-17, R14-23).

## A question that waits for you to come back

An app often needs to ask something "after the person has done X". The simple way is a timer: do X, wait a second, ask. Phase 8 did that, and it went wrong in three ways: the question appeared while the person was still in CapCut, or on top of a copy screen, or while they were already tapping something else. No delay is right for all three, because none of them is about time.

The better question is "is the person back, and are they somewhere the question makes sense?". That asks about the state, not about time. Task 1 splits the answer into three parts.

1. **Arm.** When the send happens, the question is armed with what is needed later (the reel, its status, where the person was and which copy job belongs to the send).
2. **Wait for the return.** Android tells a Flutter app when it is `paused` and when it is `resumed`. The editor coming to the front is a pause; the person coming back is the next resume. If no pause comes in 2 seconds, the editor never opened and the question is dropped.
3. **Judge.** On the return, a pure function (`judgeOffer`) looks at the scene and says ask, hold or drop.

The **hold** answer is the interesting one. After a CapCut send that also copied photos, TakeTray's own copy screens open on the return. They belong to the send, so the question must not be dropped, but it must not be shown over them either. The question stays, and is judged again at each change of the router or the popups, until the person is back on the reel's page (ask) or goes anywhere else (drop).

Three details make this work in practice.

- **Order must not decide.** On the return, the copy screens' opener and the question both read the copy job. If the question judged before the copy screen had opened, it would ask over a screen that was about to appear. The fix is that the two share one read, and the question waits one frame after it, so the push of the copy screen is already applied when it judges.
- **A question ends cleanly.** Each question owns a lifecycle listener, a timer, a router listener, a popup listener and a choosing subscription. All of them are removed when it ends, whatever way it ends (asked, dropped, replaced by a newer one, or the container disposed). Tests count the listeners.
- **The same idea guards the guide.** The practice run has its own `StatusOffers` (it is in the practice container), so a question armed in the real app never fires over the guide, and the guide's own sends arm nothing.

## Two containers, one app

Riverpod keeps every provider's state in a **container**. The obvious way to run "the app, but on fake data" is a child scope: wrap the practice screens in a nested `ProviderScope` that overrides the database provider. That is what the first version of the handoff said, and it is wrong in this app.

In Riverpod 3, a provider is built again inside a child scope only if it declares `dependencies` on something the scope overrides. In TakeTray, no provider declares any. So a child scope that overrides `appDatabaseProvider` overrides that one provider and nothing that reads it. `reelsRepositoryProvider`, the clock, every controller and every other provider would still be resolved by the **parent**, with the parent's state, and the parent's repositories hold the real database. A practice reel would be written through the real repository into the real database. This was found in the plan's review and recorded as R14-1.

The fix is to make a second container with **no parent**:

```dart
List<Override> practiceOverrides({ … }) => [
  appDatabaseProvider.overrideWithValue(db),
  clockProvider.overrideWithValue(real.read(clockProvider)),
  mediaBridgeProvider.overrideWithValue(PracticeMediaBridge(…)),
  editorsBridgeProvider.overrideWithValue(PracticeEditorsBridge(…)),
  copyBridgeProvider.overrideWithValue(PracticeCopyBridge()),
  …
  appRouterProvider.overrideWith(buildPracticeRouter),
  practiceModeProvider.overrideWithValue(true),
];
```

With no parent, every provider is built fresh in the practice, and every one that reaches outside the app (a bridge) is one of the overrides. A provider that was forgotten would build the real thing, but the real thing needs the phone, and a test fails loudly. A test even checks each of the 20 rows by removing it.

This is the same pattern the test harness uses for view-model tests (`ProviderContainer.test(overrides: …)`), so the practice container is not a new idea, only a use of one that the project already trusted.

The cost is that two containers are alive at once. The real app is still under the practice (a notification tap, a finished copy job and the real router all still work), and "the practice is on top" is only what is shown. A copy result that arrives mid-guide waits on the real router, and shows when the guide ends (R14-2, tested). `later.md` records that a notification tap during the guide is the same.

## Running real screens on fake data

The guide is not a recording or a mock-up. The person taps the app's real Home, real To tag, real tag player and real editor sheet. They run on fake data because of three swaps.

**1. The data.** The practice container's database is `AppDatabase(NativeDatabase.memory())`, with one reel, "My first reel". It lives in memory and is closed when the run ends.

**2. The router.** While a run is on, the app's `MaterialApp.router` is handed the practice router instead of the real one:

```dart
MaterialApp.router(
  routerConfig: run == null ? router : null,
  routerDelegate: run?.router.routerDelegate,
  routeInformationParser: run?.router.routeInformationParser,
  routeInformationProvider: run?.router.routeInformationProvider,
  backButtonDispatcher: run?.back,
  builder: (context, child) => LaunchActionsListener(
    child: CopyResultOpener(
      child: run == null ? child! : _PracticeScope(run: run, child: child!),
    ),
  ),
  …
)
```

The practice router builds the same tab shell as the real one (`tabShellRoute`, factored out of `appRouter`), with its own two pages added. `LaunchActionsListener` and `CopyResultOpener` stay *above* the swap, in the real container, because they belong to the real app.

**3. The stand-ins.** Every bridge that touches the phone has a practice version that answers like a phone with nothing in it. The editors bridge is the instructive one:

```dart
class PracticeEditorsBridge with PracticeRefusals implements EditorsBridge {
  @override
  Future<List<InstalledApp>> apps(…) => _real.apps(…);   // read only: which editors exist

  @override
  Future<SendResult> sendTo(String packageName, List<ClipRef> clipsInOrder) =>
      refuse('sendTo', SendResult.failed);
  …
}
```

Reading which editors are installed is passed through to the real bridge, because the editor sheet needs it and it changes nothing. Everything that would launch, write or post is *refused*: the stand-in logs the method's name (never an argument) and answers a harmless value. A refusal is a **second wall**: the editor sheet already sends a row tap to the hand-off page before any bridge call, so a normal run refuses nothing, and a test checks that. If the first wall ever breaks, the second one holds and a test sees a refusal.

Two more swaps keep the screens quiet. The messenger is silent (each snack is removed the moment it shows: "each note already says what happened"), and the onboarding controller says "everything is done" and writes nothing.

The real screens needed only one provider read each to know about the practice: for example, the editor sheet reads `practiceHandOffProvider`. Nothing in the real app's behaviour changes when there is no run.

## A spotlight that follows a widget

The dim has a hole, and the hole must be exactly over the control, on every frame, on every screen, at every text size. Four ideas make that work.

**1. Find the control by id, not by position.** A screen wraps a control in `TtCoachTarget(id: …, child: …)`. It adds nothing visible, only a keyed subtree and a place in a registry (`TtCoachTargets`), so the overlay can ask "where is `skip` now?".

**2. Read the position after every frame.** The overlay schedules a post-frame callback that asks the registry, maps the control's box into the overlay's own space with `getTransformTo`, and calls `setState` only if the rectangle changed. A scroll, an animation or a keyboard moves the control; the next frame's callback moves the hole. The callback never schedules a frame by itself, so an idle screen costs nothing.

**3. Hit testing: who gets the tap.** Flutter decides which widget receives a touch by walking the render tree from the top and asking each box "is this point yours?". The dim is a custom render box. It paints with an even-odd path (the full area minus the hole's rounded rectangle), and it answers the hit test like this: outside the control's own bounds, the dim claims the point (the tap stops there and nudges the note); inside the bounds, it records the pointer (so a drag can be held) but says "not mine", so the walk continues to the real control under the overlay.

The control's *own* bounds, not the hole. The hole has a margin, and a tap in the margin over a neighbour must not reach the neighbour (finding F6). The hole is also only for taps: a drag that starts on the control is held, so the page cannot be scrolled away from under the hole (R14-21).

**4. Semantics: what a screen reader sees.** The overlay is a `BlockSemantics`, so everything below it is out of the accessibility tree. That would leave the lit control unreachable. So the overlay adds a **proxy**: a semantics node at the control's rectangle with the control's own label, role, state (for a switch, whether it is on) and action. A double-tap on the proxy calls the control's real callback. The reading order is the note, the proxy, Skip guide (a sort key puts the proxy between them).

The pieces are separate on purpose: the glow (Task 3) knows how to look, the overlay (Task 4) knows where the hole is and who takes a tap, and the coach layer in the app (Task 9) knows *which* control is lit. A test of one needs none of the others.

## Deriving the step from the state

There are two designs for a guided flow.

- **A stored step.** The guide keeps `step = 4`. A tap on the lit control adds one. This is short, and it is wrong whenever anything else moves the person: Back, a second tap, a dialog, the app being paused and restored.
- **A derived step.** The guide stores nothing. The step is a function of the real state: the screen the person is on, the number of clips, whether Shooting mode is on.

TakeTray's guide uses the second. `beatOf` takes a `PracticeFacts` and returns a `PracticeBeat`. The facts are read from the practice container and router, so the guide cannot disagree with the screen. The consequences are all good.

- **Back works for free.** Back from the tag player goes to To tag, and the beat becomes `startTagging` without any code that says so.
- **A pause and resume work for free.** An app paused and brought back mid-guide is on the same screen with the same clips, so it is on the same beat and the same clip. (A kill is different: it ends the run, and the next start sweeps the sample folder.)
- **It is a table to test.** `beatOf` has no state of its own, so a test builds facts and asserts the beat. The rule order is the same as the prototype's `beatOf`, rule for rule.

The cost is that the function has to be correct when the state is *between* two beats. Two real cases show it.

- **The five clips are landing.** Shooting mode is on and `recorded` goes 1, 2, 3, 4, 5, but To tag's stream can be a beat behind the clips list. Without a guard, the rule "everything filmed is tagged" (`recorded > 0 && pending == 0`) would hold for a moment while the stream says 0 pending, and the guide would jump to the reel step. A `filming` fact, set before the first insert and kept 1.6 seconds past the fifth clip, makes the rule wait.
- **The location of a page that was pushed.** go_router's `currentConfiguration.uri` does not change on a `push`. The first version read it, so **Start tagging** (a push) never reached the tag beat. The facts now read the top route's location.

The one thing that is stored is what cannot be derived: that the clips landed (the clips are the state), and how long the landing is still going (`filming`).

## Proving nothing leaked

A promise of isolation is easy to write and easy to break. A test that runs the guide and checks "the reel count is the same" would pass for a guide that wrote a row and deleted it. A test that checks the screen would pass for a guide that wrote to the database in the background. So the test compares the thing itself.

The setup is a real database **file**, not a memory one, with a person's own data in it:

```dart
Future<Uint8List> realDatabaseBytes() async {
  await _checkpoint();               // PRAGMA wal_checkpoint(TRUNCATE), asserted not busy
  return await realFile!.readAsBytes();
}
```

Before the guide starts, the test takes a snapshot: every table in row order, the schema and version, the main file's bytes, the `-wal` file's bytes and a listing of the cache folder. Then it runs the guide from the start card to Finish, and takes the same snapshot. They must be equal. In the middle of the run, at the done page, the one allowed difference is checked too: only `practice/` and `practice/thumbs/` are new in the cache.

This catches both kinds of leak. A change in a table is caught by the dump. A write that left the rows the same (a rewritten page, a stray index) is caught by the bytes.

Then the same test is run **picking each of the four editors**, and again **leaving at step 5**, and again **after a kill**. Each is a different way out of the run, and each has its own easy-to-forget clean-up. The kill test also checks that the folder is *still there* after the kill (so the test is real) and gone after the next start's sweep.

Two more tests check from the other side.

- **Only two flags are written.** The run asks for `practiceGuideOffered` and `homeTipSeen`, and a plain test shows each writes exactly its own `settings` row and nothing else.
- **Nothing reaches the phone.** The seven real fakes are inspected: no send, no share, no copy, no notification, no editor intent. The only calls are the read-only ones (the time zone and which editors are installed).

How do we know the test can fail? The mutants. Each one is a real leak (the real database in the practice, the real editors bridge, the real thumbnail cache, a missing delete), and each fails with a message that names what leaked. A test that cannot be broken is a decoration; these were broken on purpose.

One last honesty point. The tests could not be written red first: there was no leak to see. F22 of the pre-flight said so, and the tests are marked as characterization tests. Their proof is the mutants.

## What the phase leaves you with

- **A guide on the real screens.** Two minutes, seven steps, the person's own data never read or written, and the practice dropped when it ends or when the app is killed.
- **A question that waits.** "Mark as Ready to edit?" shows when the person is back from the editor and calm, and never over a copy screen, a sheet or a tap in progress.
- **A spotlight you can reuse.** `TtCoachNote`, `TtCoachGlow` and `TtCoachOverlay` are package components with goldens and a catalogue; the app's `PracticeCoachLayer` is the one place that knows what to light.
- **Seams that are only a read.** Each real screen the guide lights knows about it by one provider read or one target id, and behaves exactly as before with no run.
- **A start card and a Replay.** Offered once at the end of setup, and again from Settings › Help › Replay the guide, with a snack when it cannot start.
- **A proof you can run.** The isolation test, with the mutants that show it can fail.
- **Flows for a phone nobody had yet.** The Patrol flows are written and guarded; their first real run is Task 14.
- **What is left for a person to judge** is a numbered list, "Phase 14 check" in `docs/dev-setup.md`, to be answered by number on the S24, and the parked items in `docs/later.md` ("Phase 14").
