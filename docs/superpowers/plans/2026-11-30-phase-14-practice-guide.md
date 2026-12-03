# Phase 14: the first-run practice guide Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** After setup, a new person gets a 2-minute practice run on the real screens (Shooting mode on → film → off → tag → send to the editor) with 5 sample clips and a practice reel, and nothing of theirs is read or changed (D-211). The "Mark as Ready to edit?" question also stops stealing taps: it is asked when the person comes back from the editor, on that reel's page with nothing open (D-212).

**Architecture:**
- **D-212 first (Task 1).** One app-wide `StatusOffers` holds at most one pending "Mark as …?" question. It listens to the app lifecycle, the router, the popup tracker and the choosing dock, and asks, holds or drops the question by one pure rule (`judgeOffer`). The editor sheet and Done editing arm it instead of `Future.delayed`.
- **The pieces with no app wiring (Tasks 2–6):**
  - the 5 sample clips and their posters, made by a repo script;
  - `TtCoachNote` and `TtCoachOverlay` in `taketray_ui` (the dim with a rounded hole, the ring and halo, hit testing, the TalkBack proxy, the note and its placement);
  - the pure beat rule `beatOf()` (a port of `guide.js`), and the hand-off and done pages.
- **The practice run (Task 7):**
  - a parentless `ProviderContainer` (in-memory database seeded with "My first reel", the sample files, a stand-in for every provider that reaches outside the app) under an `UncontrolledProviderScope`;
  - its own `GoRouter` built from the real tab routes plus the two guide pages;
  - while it runs, `TakeTrayApp` hands `MaterialApp.router` the practice router and wraps the navigator in the practice scope. The real router, container and database sit untouched underneath.
- **On the real screens (Tasks 8–9):** finder-keyed `TtCoachTarget`s on the ten lit controls, two practice seams (the editor sheet's rows, the reel chip's long-press), then the coach layer that turns the practice state into the beat, the lit control and the note.
- **Last:**
  - the start card, Settings › Replay the guide, and the `practiceGuideOffered` flag (Task 10);
  - the isolation test and the whole run with goldens (Task 11);
  - Patrol with no device (Task 12), docs (Task 13), then the S24 (Task 14).

**Tech Stack:** Flutter 3.47.7 via `tool/flutter`; Riverpod 3 codegen (`flutter_riverpod` 3.4, `riverpod_annotation` 4); go_router 18; drift 2.35 (`NativeDatabase.memory()` for practice, no schema change); gen-l10n; alchemist goldens (package CI set by the "update goldens" workflow, macOS set locally, D-61; app goldens macOS-only, D-97); Patrol 4.10; ffmpeg, Node and headless Chrome on the Mac for the one-off sample render.

**Spec:**
- `design/handoff/practice-guide.md` (authority for D-211);
- D-211 and D-212 in `docs/decisions.md`;
- `design/handoff/edit-flow.md`, "After picking an editor";
- the prototype `design/prototype/assets/guide.js` and `guide.css` (hub screens 46–53), above all `beatOf()`.

## Global Constraints

- **Branch:**
  - `phase-14-practice-guide` in worktree `.claude/worktrees/phase-14`;
  - stacked on `phase-13-photos` (60be165, CI goldens 78c2d80), which is stacked on `phase-12-ui-refresh`; the owner's design is ff60bf5;
  - push the branch, CI runs on it, and it merges through a green PR after the owner approves.
- **Dependencies:** no new pub package, Gradle dependency or plugin. `NativeDatabase.memory()` comes from drift, which the app already has.
- **No permission, ever:**
  - the guide never asks Android for anything: no media access, no notification permission, no camera;
  - `tool/check_release_permissions` ends `RELEASE PERMISSIONS OK` with the list unchanged from 78c2d80.
- **Practice isolation (D-211 decision 3):**
  - "The person's own reels, clips and Shooting mode are never read or changed, and the practice data is dropped when the guide ends."
  - Practice code never reads `appDatabaseProvider` of the real container, the real thumbnail cache, the real `lastEditor`, or any real bridge method that writes, launches or posts.
  - The real database is byte-identical before and after a whole guide (Task 11).
- **Sample assets stay in the guide:**
  - `assets/practice/` is read only by `practice_samples.dart`;
  - copies live in `<cache>/practice/` and are deleted when the guide ends (and swept at the next start after a kill);
  - they are never written to MediaStore, the gallery, a backup or the real thumbnail cache.
- **No snackbars in practice.** "Each note already says what happened."
- **Logs (D-10):** beat names, step numbers, counts, ids and error types only; never a reel name (not even "My first reel"), a path or a URI.
- **Phone rules:**
  - the phone is used **only in Task 14**, by the controller with the owner;
  - S24 `-s RZCY80PHWCZ`, TakeTray Dev (`app.taketray.dev`) only; never uninstall or clear `app.taketray`;
  - logcat with `--pid=` only, no screenshots, never read shared storage or other apps' data;
  - Patrol uses only `Movies/TakeTray Test/`, `Pictures/TakeTray Test/` and TakeTray Dev's own folders;
  - after every Patrol run: debug build, `install -r`, `pm clear app.taketray.dev`. Each Patrol file runs once per round.
- **Never:**
  - modify `~/flutter`;
  - commit keystores, `key.properties`, `local.properties`, secrets, build output or golden failure images (`**/failures/`).
- **Disk:** the disk is nearly full. Run tests and `tool/check`; no APK build before Task 12's Patrol build and Task 14.
- **Commits:**
  - each commit ends `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`;
  - the PR ends `🤖 Generated with [Claude Code](https://claude.com/claude-code)`.
- **Strict TDD:**
  - every edge-case test of a task is written red first and the RED is recorded; then the code is written once;
  - characterization tests are marked as such and recorded green first;
  - each task names mutation checks (a key line broken, and the test that kills it);
  - never weaken a test.
- **Docs in the same task:** each task writes its D-number in `docs/decisions.md` and its `docs/flow.md` lines in the same commit:
  - Task 1 D-213, Task 2 D-214, Task 3 D-215, Task 4 D-216, Task 5 D-217, Task 6 D-218, Task 7 D-219, Task 8 D-220, Task 9 D-221, Task 10 D-222, Task 11 D-223, Task 12 D-224;
  - an amended decision gets an "Amended by D-…" line. D-211 gets "Built by D-214 to D-224", D-212 "Built by D-213".
- **Values:**
  - every new number is a `TtMetrics` constant (colours in `TtColors`), with its source quoted above it: a `guide.css` line, a `guide.js` line or a handoff line;
  - the style rules (D-19: no raw colour, inset, size, radius or duration in `app/lib/features` or `components`) hold.
- **Glass (Phase 12 rules):**
  - the coach overlay is a sibling painted **above** the navigator. It never wraps the route stack, so no `Opacity` or `FadeTransition` ever sits above the nav pill's, the rail's or the dock's `BackdropFilter`;
  - the overlay and the note use no `BackdropFilter`;
  - the glass pieces it lights (the nav pill, the rail button, the reel chip) keep their `expectGlassStructure` tests green.
- **Access:**
  - text is AA (the handoff's measured table is the floor: light 17.1, 9.4 and 6.4:1; dark 10.2, 5.6 and 5.0:1), and the ring is ≥ 3:1 against the dim;
  - every control has a 48 dp target and a name;
  - light and dark; text 1× and 2×; 360 dp wide;
  - reduced motion (`MediaQuery.disableAnimations`, `tt.motion.isReduced`) removes movement only: the halo, the glide, the pop, the nudge's scale and the clips' one-by-one landing; fades and the nudge's outline remain.
- **Copy:** strings are verbatim in each task, through `app/lib/l10n/app_en.arb`, then `cd app && ../tool/flutter gen-l10n`.
- **Commands:**
  - package: `cd packages/taketray_ui && ../../tool/flutter test <file>`;
  - app: `cd app && ../tool/flutter test <file>`;
  - codegen: `cd app && ../tool/dart run build_runner build --delete-conflicting-outputs`;
  - format only with `tool/dart format`;
  - all checks: `tool/check` from the repo root, which ends `ALL CHECKS PASSED`;
  - Patrol: `tool/patrol` (Task 12 builds only; Task 14 runs);
  - Kotlin: `cd app && ../tool/test_android`. No Kotlin changes are planned; run it only if one appears;
  - no drift schema change and no Pigeon change are planned. If one appears, stop and ask.
- **Goldens:**
  - app goldens are macOS-only (`--update-goldens` locally); package macOS goldens are updated in the task;
  - package CI goldens come once, at the end, from the "update goldens" workflow, pulled with `tool/pull_ci_goldens`;
  - every changed golden is looked at by eye before the commit.
- **Models (never Haiku; always pass the model):**
  - Opus: the implementers of Tasks 1, 4, 7, 9 and 11;
  - Sonnet: Tasks 2, 3, 5, 6, 8, 10, 12, 13 and 14, every fix and every task review;
  - Opus: the whole-phase review and its re-review (resume the same reviewer).
- **Reviews:**
  - Critical and Important findings are fixed now; Minors are parked for one batch before the final review;
  - a per-step fixer reviews its own fix, and the final review's fix wave gets a separate re-review;
  - the step review may be skipped for Task 13 (docs only), never for code, phone safety, privacy (Tasks 7 and 11) or the final review.

## Rulings on the spec's gaps

The spec wins wherever it speaks. These rulings fill its silences or settle its conflicts, and each one is recorded in the named decision.

- **R14-1 (D-219), a separate container, not a child scope.**
  - The handoff says "a nested `ProviderScope`" overriding `appDatabaseProvider`. No provider in the app declares `dependencies`, so in Riverpod 3 a child scope would override only the database. `reelsRepositoryProvider` and every other provider would still resolve in the real container, against the real database.
  - The practice therefore uses its own **parentless** `ProviderContainer` under an `UncontrolledProviderScope`, nested in the widget tree where the handoff puts the scope. Every provider is fresh in it, and the overrides reach all of them. This is the `VmHarness` pattern (`ProviderContainer.test(overrides: …)`).
- **R14-2 (D-219), where the guide runs.**
  - While a run lasts, `TakeTrayApp` gives `MaterialApp.router` the practice `GoRouter`'s delegates and wraps the router (the `builder`'s child) in the practice scope.
  - The coach layer sits in that `builder`, above the router. This equals "the root Navigator's overlay": it covers the practice sheets, dialogs and nav pill.
  - The real router, container and database stay alive underneath. Anything pushed onto the real router meanwhile (a copy result, a notification tap) shows when the guide ends. The guide is not interrupted; `later.md` records this.
- **R14-3 (D-222), the offer flag and the tip.**
  - `practiceGuideOffered` lives in `PhoneStateRepository` beside `homeTipSeen`, not in `SettingsRepository`: it is phone state, and no backup holds it.
  - The start card is due when `done && !homeTipSeen && !practiceGuideOffered`. The D-142 tip is due when `done && !homeTipSeen && practiceGuideOffered`.
  - So anyone who dismissed the tip before this phase never sees the card. `reels_step_screen.dart` needs no change: the flags decide what Home shows.
  - Finish also marks `homeTipSeen` ("no tip: they have just learned it").
- **R14-4 (D-220), hit testing.**
  - Pointers inside the hole reach the control, as the handoff says, so its ripple and feel are real.
  - The one gesture in a hole that would do something else, the tag player reel chip's long-press (Pick several), is switched off while `practiceModeProvider` is true. No other lit control has a long-press (checked: Home's reel card, To tag's Start tagging, the rail's Skip, the nav pill and the switch have none).
- **R14-5 (D-220), one editor seam.** In practice the editor sheet's rows go to the hand-off page before any send, share or VN route. That covers CapCut, Edits, VN and Other app…, so `open_share.dart` and `open_camera.dart` are unchanged (Open camera is never lit). The stand-in bridges refuse every launch as a second wall.
- **R14-6 (D-214), the sample clips.**
  - Each sample is the prototype's own still, `RH.thumb(theme, seed, 'v')`, rendered by the D-138 method (Node, headless Chrome, ImageMagick) at 540 × 960. ffmpeg turns it into a moving H.264 clip: a slow push-in and pan.
  - The bad take is the `night` still with ffmpeg making it dark, desaturated, blurred, tilted and shaking, so "the app adds no effect".
  - `tool/make_practice_clips` makes all of them and checks their size, so they can be redone. Each clip also gets a poster JPEG (a frame of the clip), which the practice media stand-in serves as its thumbnail.
- **R14-7 (D-213), D-212 and the CapCut photo copies (D-207).**
  - When a CapCut send also started a photo copy job, the copy screens that `CopyResultOpener` opens on return are the app's own. They **hold** the question rather than drop it.
  - The question is asked once that reel's page is back on top and calm. It is dropped as soon as the person goes anywhere else.
  - On resume the question waits for the copy job's engine read and one frame (`CopyJobController.onResume`, then `endOfFrame`) before it judges. So it never shows under a copy screen that is about to open.
- **R14-8 (D-213), what "moved on" means.** Before the question is asked:
  - the router's location leaves that reel's page (other than R14-7's copy screens);
  - or any popup route opens (`PopupRouteTracker`);
  - or choosing starts (`ChoosingReel` names a reel).

  Taps that change none of these do not count.
- **R14-9 (D-213), the Published question.**
  - It is armed with the location (path and query) at the end of Done editing, and keeps the 900 ms.
  - It is asked only if that location is still current, with no popup and no choosing. Any change before then drops it.
- **R14-10 (D-219), Back.**
  - The practice router gets a `PracticeBackButtonDispatcher`: every Back opens the Leave dialog, or closes it when it is open.
  - Its root page wraps everything in `PopScope(canPop: false)`, so Android 16's predictive Back always hands Back to Flutter and never closes the app on the practice Home (D-143's trap).
- **R14-11 (D-215), the note and the system bars.** The note stays 8 dp clear of the status and navigation bars (`MediaQuery.viewPadding`), and at least 40 dp from the top on video screens. The prototype's phone frame had no bars.
- **R14-12 (D-217), string keys.**
  - The beats' keys are named after the beat (`guideOnTitle`, `guideTabBody` …), since one step can hold several beats. The handoff's own keys are kept wherever it names them.
  - `guideSendTitleAny` is not added: the step table and the prototype use the share wording for Other app.
  - Three strings the handoff implies are added: `guideNoteSemantics` ("Practice guide, step {n} of 7"), `guideSendYourEditor` ("Your editor", the prototype's card head for Other app) and `guideSendArtLabel`.
- **R14-13 (D-220), the lit-control keys.** Keys on repeated controls carry the reel id (`guide.reelChip.<id>`, `guide.reelCard.<id>`): two sibling chips with one `ValueKey` would throw in the real app's dock.
- **R14-14 (D-220), no editor installed.** Other app… is always enabled, so step 6 can always finish. With no editor at all, the hand-off is the share one.
- **R14-15 (D-219), no subscription gate yet.** The handoff's "always unlocked in practice" has nothing to override today. Phase 11 must keep it unlocked inside the practice container (`later.md`).
- **R14-16 (D-223), goldens.**
  - The goldens mirror the hub's state list for screens 46–53, each light and dark at 1×.
  - The hub's own "2× text" states get 2× goldens, light and dark. Reduced motion is golden on step 1 (the still ring) and step 2 (the button's still ring), light and dark.
  - This is the hub's list, not a full cross-product.
- **R14-17 (D-224), "with CapCut uninstalled".** Patrol cannot uninstall an app. The greyed-out row is a widget test with the editors fake (Task 9), and a hand check in Task 14 only if the owner chooses to uninstall CapCut.
- **R14-18 (D-219), a kill mid-guide.** The memory database dies with the process. The next app start deletes `<cache>/practice/` before anything else reads the cache.
- **R14-19 (D-221), when the samples were "filmed".** Sample k's `dateTaken` is the moment **Add 5 sample clips** was tapped, plus k seconds. They keep their order in reduced motion (all land at once) and share one To tag scene.
- **R14-20 (controller), the PR's base.** The PR targets `phase-13-photos` while that PR is open, and is retargeted when it merges.

## Review Focus

1. **Back on the practice Home.**
   - The practice Home is the practice router's root route, so nothing can pop. On Android 16 (predictive Back, target SDK 36) the system would close the app instead of asking.
   - Expected: Back always opens "Leave the practice run?", on every screen and over the editor sheet, and Back again closes it.
   - (Task 7 `'Back on the practice Home opens Leave and Android is told Flutter handles Back'`, `'Back over the editor sheet opens Leave; the sheet stays'`.)
2. **The app goes to the background mid-guide and comes back.** A call, a notification, the recent-apps switcher.
   - The real `MediaLifecycle` scan and `CopyResultOpener` run on the real container and router. They must push nothing into the practice router or the practice database.
   - The beat must be the same after the resume, and the tag player's clip must not be skipped.
   - (Task 9 `'a pause and resume mid-guide keeps the beat and the clip'`; Task 11 `'a copy result arriving mid-guide waits on the real router and shows after the guide ends'`.)
3. **Practice clip ids are the real ids too.**
   - The memory database numbers its clips 1–5, like a real install's first clips.
   - The thumbnail cache is keyed by clip id. A shared cache would show the person's own thumbnails in the guide, or overwrite theirs with sample frames.
   - (Task 7 `'practice thumbnails are written only under the practice folder; the real cache folder is untouched'`.)
4. **Fast or repeated taps.**
   - **Add 5 sample clips** tapped twice must add 5 clips, not 10.
   - The switch tapped twice quickly ends where the beat expects.
   - The reel chip tapped twice on one clip tags it once, and the second tap does not tag the next clip early.
   - Skip guide tapped twice ends the run once.
   - (Task 9 `'Add 5 sample clips twice: 5 clips'`, `'a double tap on the reel chip tags one clip'`; Task 7 `'end twice: one snack, one dispose'`.)
5. **A kill or a crash mid-guide.**
   - Nothing practice-made may survive: no `<cache>/practice/` files, no flag that says the guide is running, nothing in the real database.
   - The next start shows the real Home, and the start card again only if Start or Skip was never chosen.
   - (Task 7 `'app start sweeps a leftover practice folder'`; Task 10 `'the card shows again after a kill while it was open'`.)

---

## File map

| Area | Create | Modify |
|---|---|---|
| D-212 | `features/editors/view_models/status_offers.dart` | `editor_sheet.dart`, `done_editing_dialog.dart`, `mark_status_dialog.dart` (docs) |
| Samples | `tool/make_practice_clips`, `assets/practice/*.mp4`, `*.jpg`, `features/practice_guide/practice_samples.dart` | `app/pubspec.yaml` |
| Package | `components/coach_note.dart`, `components/coach_overlay.dart`, `widgetbook/lib/components/coach.dart` | `tt_metrics.dart`, `tt_colors.dart`, `shooting_mode_card.dart`, `nav_pill.dart`, `tag_done.dart`, `taketray_ui.dart`, `widgetbook/lib/catalog.dart` |
| Beats | `features/practice_guide/practice_beats.dart` | `app_en.arb` |
| Pages | `practice_seams.dart`, `practice_handoff_screen.dart`, `practice_done_screen.dart`, `practice_loop.dart` | `router/routes.dart` |
| Run | `practice_run.dart`, `practice_scope.dart`, `practice_stand_ins.dart`, `practice_router.dart`, `leave_practice_dialog.dart` | `app.dart`, `router/app_router.dart` (route factory) |
| Lit controls | — | `shooting_mode_section.dart`, `app_shell.dart`, `reels_screen.dart`, `to_tag_screen.dart`, `tag_player_screen.dart`, `tag_done_view.dart`, `reel_detail_screen.dart`, `editor_sheet.dart` |
| Coach layer | `practice_guide_controller.dart`, `practice_coach_layer.dart`, `practice_film_control.dart` | — |
| Start | `practice_start_sheet.dart`, `practice_start_host.dart` | `onboarding_controller.dart`, `phone_state_repository.dart`, `onboarding_redirect.dart`, `shooting_mode_section.dart`, `reels_screen.dart`, `help_group.dart` |
| Patrol | `patrol_test/practice_guide_test.dart`, `patrol_test/support/practice_finders.dart` | `patrol_test/support/lifecycle.dart`, `editors_test.dart`, `photos_test.dart` |

App paths are under `app/lib/` unless written in full; `practice_*` files are in `app/lib/features/practice_guide/` (views in `views/`, view models in `view_models/`, as the other features). Component paths are under `packages/taketray_ui/lib/src/`.

---

### Task 1: D-212, the status questions wait for the person's return

**Model:** Opus. **D-213** (builds D-212; amends D-126's and D-128's offers).

**Files:**
- Create:
  - `app/lib/features/editors/view_models/status_offers.dart`
  - `app/test/features/editors/status_offers_test.dart`
  - `app/test/support/lifecycle_steps.dart` (the round-trip helper)
- Modify:
  - `app/lib/features/editors/views/editor_sheet.dart` (`_readyOfferDelay` and `_offerReady` go)
  - `app/lib/features/editors/views/done_editing_dialog.dart`
  - `app/lib/features/editors/views/mark_status_dialog.dart` (doc comment only)
- Test: `editor_sheet_test.dart`, `done_editing_dialog_test.dart`, `reel_selection_screen_test.dart` (its send flow).

**Interfaces:**
- Consumes:
  - `PopupRouteTracker.isOpen` and its listeners;
  - `appRouterProvider`, its `routerDelegate` (a listenable, with `currentConfiguration.uri`);
  - `choosingReelProvider`;
  - `copyJobControllerProvider.notifier.onResume()`;
  - `showMarkStatusDialogIn`.
- Produces:
  ```dart
  // status_offers.dart
  /// How long after a send the editor has to take the front (D-212).
  const Duration editorFrontWindow = Duration(seconds: 2);

  enum OfferVerdict { ask, hold, drop }

  /// Where the person is, as D-212 reads it.
  @immutable
  class OfferScene {
    const OfferScene({required this.location, required this.popupOpen, required this.choosingReelId});
    final Uri location; final bool popupOpen; final int? choosingReelId;
  }

  @immutable
  class PendingStatusOffer {
    final int reelId;
    final ReelStatus status;      // ready or published
    final Uri armedAt;            // the location when armed
    final String? copyJobId;      // R14-7: the photo copy job of this send
    final bool editorInFront;     // a paused came within editorFrontWindow
  }

  /// Ready: ask on the reel's page, calm; hold on this send's copy screens
  /// (copyProgress with job == copyJobId, copyReady with reel == reelId);
  /// drop anywhere else. Published: ask only at armedAt, calm.
  OfferVerdict judgeOffer(PendingStatusOffer offer, OfferScene scene);

  @Riverpod(keepAlive: true)
  StatusOffers statusOffers(Ref ref);

  class StatusOffers {
    /// After CapCut or Instagram Edits got reel [reelId]'s clips. Replaces any pending question.
    void offerReadyOnReturn(int reelId, {required NavigatorState navigator, String? copyJobId});
    /// After Done editing; asked after publishedOfferDelay (900 ms) if nothing moved.
    void offerPublished(int reelId, {required NavigatorState navigator});
    /// The question waiting, or null (tests and logs).
    PendingStatusOffer? get pending;
  }

  // test/support/lifecycle_steps.dart
  /// inactive, hidden, paused; pump(away); hidden, inactive, resumed.
  Future<void> roundTripToEditor(WidgetTester tester, {Duration leaveAfter = Duration.zero, Duration away = const Duration(seconds: 5)});
  ```
- **Rules:**
  - **Ready (CapCut, Edits; never VN or Other app):**
    1. Armed in `showEditorSheet`'s `_Sent` case with `outcome.photoCopyJobId`.
    2. No `paused` within `editorFrontWindow` → dropped, with the log "Ready offer dropped: the editor never came to the front".
    3. Before the pause, R14-8 → dropped.
    4. On the next `resumed`: await the copy job read (R14-7), then `endOfFrame`, then `judgeOffer`.
       - `ask`: re-read the reel; if it is still `collecting`, `showMarkStatusDialogIn(navigator.overlay.context, …, ReelStatus.ready)`.
       - `hold`: judge again at each router change.
       - `drop`: forget the question.
    5. While holding, a popup on a copy screen does not drop it (the copy screens' own dialogs). A popup on the reel page does.
  - **Published:** armed at the end of a successful Done editing when `suggestPublished` is true. At 900 ms → `judgeOffer`; R14-8 or a location change before then drops it.
  - **General:**
    - one question at a time: arming replaces the pending one, and a dropped question is never asked later;
    - `StatusOffers` disposes its `AppLifecycleListener`, timers and listeners when the question ends;
    - it never throws (log the type, as `_offerReady` did).
- **Strings:** none new.

- [ ] **Step 1: Write the failing tests.**
  - `status_offers_test.dart`, the pure rule:
    ```dart
    test('ready on /reels/7, no popup, not choosing: ask', …)
    test('ready on /reels/7 with a popup open: drop; choosing 7: drop', …)
    test('ready on /edit/copying?job=j1 with copyJobId j1: hold; job j2: drop', …)
    test('ready on /edit/ready?reel=7 with a copy job: hold; reel 8: drop; no copy job: drop', …)
    test('ready on /reels/8 or /reels: drop', …)
    test('published at the armed location /reels/7?done=1, calm: ask; at /reels/7: drop', …)
    ```
  - `status_offers_test.dart`, widget tests over a test app with a reel page (VmHarness, `roundTripToEditor`):
    ```dart
    testWidgets('paused within 2 s, resumed on the reel page: "Mark Goa as Ready to edit?"', …)
    testWidgets('no paused within 2 s (the editor never came): nothing on resume, pending null', …)
    testWidgets('paused at 2.1 s: dropped', …)                       // the window's edge
    testWidgets('navigated to Home before the pause: nothing on return', …)
    testWidgets('returned on the reel page with a sheet open: nothing', …)
    testWidgets('the reel became Ready to edit meanwhile: nothing', …)
    testWidgets('a second send replaces the first question: one dialog, for the second reel', …)
    testWidgets('CapCut split: on resume the copy screen opens and no question is over or under it', …)
    testWidgets('then back from the copy screen to the reel page: the question shows', …)
    testWidgets('from the copy screen to Home: dropped', …)
    testWidgets('published: still on the page at 900 ms: asked; a sheet opened at 500 ms: never asked', …)
    testWidgets('published: the page changed at 500 ms: never asked', …)
    ```
  - `editor_sheet_test.dart`: the tests that waited 1.3 s for the question are rewritten to `roundTripToEditor` (recorded as a characterization change in D-213). Add `'VN and Other app… never arm a question'`.
  - `done_editing_dialog_test.dart`: `'Done editing arms Published; suggestPublished false arms nothing'`.
- [ ] **Step 2: Run** `cd app && ../tool/flutter test test/features/editors test/features/reels/views/reel_selection_screen_test.dart`. Expected: the new tests FAIL (undefined names).
- [ ] **Step 3: Implement** `status_offers.dart`, then switch the sheet's `_Sent` and Done editing to it, delete `_readyOfferDelay` and `_offerReady`, and run `build_runner`.
- [ ] **Step 4: Run** the same command, then `tool/check`. Expected: PASS; `ALL CHECKS PASSED`.
- [ ] **Step 5: Mutation checks:**
  - `editorFrontWindow` of 3 s: `'paused at 2.1 s: dropped'` fails;
  - `judgeOffer` ignoring `popupOpen`: `'… with a sheet open: nothing'` fails;
  - hold on any copy screen whatever its job: `'… job j2: drop'` fails;
  - no wait for the copy read on resume: `'… no question is over or under it'` fails;
  - Published judged at its location's path only: `'… at /reels/7: drop'` fails.
- [ ] **Step 6: Docs and commit** `feat(editors): ask Ready to edit on the return from the editor (D-212)`.
  - **D-213:** the rule, R14-7, R14-8, R14-9, the 2 s window, and why the copy screens hold the question.
  - D-212: "Built by D-213". D-126 and D-128: "Amended by D-213".
  - `flow.md`: "Picking clips and the editor sheet" step 3 and "Opening a reel" step 4 (the Published offer) are replaced by a new "Status questions after an editor (`status_offers.dart`, D-213)" section.

---

### Task 2: The sample clips, their tool and the sample list

**Model:** Sonnet. **D-214** (amends D-138's "the app's assets").

**Files:**
- Create:
  - `tool/make_practice_clips` (bash, executable)
  - `app/assets/practice/{street,food,bad_take,river,sunset}.mp4` and `{…}.jpg`
  - `app/lib/features/practice_guide/practice_samples.dart`
  - `app/test/features/practice_guide/practice_samples_test.dart`
- Modify: `app/pubspec.yaml` (`assets: - assets/practice/`).

**Interfaces:**
- Produces:
  ```dart
  // practice_samples.dart
  /// The folder under the app's cache that holds a run's sample copies.
  const String practiceFolderName = 'practice';

  @immutable
  class PracticeSample {
    final String name;        // file stem: street, food, bad_take, river, sunset
    final int durationMs;     // 4000, 5000, 2000, 4000, 6000
    final bool bad;           // only bad_take
    String get videoAsset;    // 'assets/practice/$name.mp4'
    String get posterAsset;   // 'assets/practice/$name.jpg'
  }

  /// In filming order (`guide.js` SAMPLES).
  const List<PracticeSample> practiceSamples;

  /// A run's copies of the samples, in `<cache>/practice/`.
  class PracticeSampleFiles {
    /// Copies the five clips from [bundle] into a fresh `<cacheDir>/practice/`.
    static Future<PracticeSampleFiles> copy({required Directory cacheDir, AssetBundle? bundle});
    /// Deletes a `<cacheDir>/practice/` a killed run left behind.
    static Future<void> sweep(Directory cacheDir);
    Directory get folder;
    /// `file://` address of [sample]'s copy.
    Uri uriOf(PracticeSample sample);
    /// The sample whose copy is at [uri], or null.
    PracticeSample? sampleOf(String uri);
    /// [uri]'s poster JPEG bytes, or null when [uri] is not a sample's.
    Future<Uint8List?> posterOf(String uri);
    Future<void> delete();
  }

  /// The samples could not be copied (a missing asset, a full disk).
  class PracticeSamplesUnavailable implements Exception { const new(this.cause); final Object cause; }
  ```
- **The tool** (`tool/make_practice_clips`, in the shape of `tool/make_test_video`):
  1. Renders `RH.thumb(theme, seed, 'v')` for street 41, food 42, night 45, river 43, sunset 44 (`guide.js:19-25`) at 540 × 960. Node with a stub `window = {RH: {}}` loads `design/prototype/assets/thumbs.js`; headless Chrome takes the screenshot; ImageMagick crops it and drops the alpha (D-138 point 11).
  2. Encodes with ffmpeg: H.264 (libx264, High, yuv420p), 30 fps, no audio stream, `-fflags +bitexact`, `-map_metadata -1`, `+faststart`. Lengths 4, 5, 2, 4 and 6 s.
     - Good takes: `zoompan` from 1.00 to 1.08 with a small pan.
     - Bad take: `eq=brightness=-0.28:saturation=0.45`, `gblur=sigma=6`, a rotation of −9° plus a 5 Hz wobble of ±2.5°, scaled 1.35 to hide the corners (`guide.css` `.gd-bad`: blur 4px, brightness .55, rotate −9deg, scale 1.35).
     - CRF starts at 30 and goes up by 2 until the file is ≤ 400 KB.
  3. Writes each poster from the encoded clip at 0.5 s: 360 × 640 JPEG, q 4.
  4. Builds beside the old files and moves them in only when all ten exist.
  5. `--check` writes nothing. It fails unless each clip is 540 × 960, h264, has no audio stream, lasts its length ±0.1 s and is ≤ 400 KB, and the five together are ≤ 1.9 MB (ffprobe).
  6. It tells which tool is missing and touches nothing then.
- **Rules:**
  - `practiceSamples` order and flags are the prototype's.
  - **The bad take is chosen by its flag, never by its place:** a test reorders the list and checks the flag still names it.
  - `copy` fails cleanly: a missing asset or a full disk throws `PracticeSamplesUnavailable` after deleting what it wrote.
  - Nothing outside `practice_samples.dart` names `assets/practice/`.

- [ ] **Step 1: Write the failing tests** (`practice_samples_test.dart`):
  ```dart
  test('five samples in filming order: street, food, bad_take, river, sunset; only bad_take is bad', …)
  test('every asset exists in the bundle; each mp4 ≤ 400 KB, all five ≤ 1.9 MB; each starts with an ftyp box', …)
  test('each poster decodes to 360 x 640', …)
  test('copy writes five files under <cache>/practice/ and uriOf is file:// to them', …)
  test('sampleOf maps each copy\'s uri back; another uri is null', …)
  test('posterOf a sample uri is its poster bytes; content://… is null', …)
  test('a missing asset: PracticeSamplesUnavailable, and no practice folder is left', …)
  test('sweep deletes a leftover practice folder and leaves its siblings', …)
  test('delete removes the folder; a second delete is harmless', …)
  test('no file under lib/ but practice_samples.dart names assets/practice/', …)  // a grep over lib
  ```
- [ ] **Step 2: Run** `cd app && ../tool/flutter test test/features/practice_guide/practice_samples_test.dart`. Expected: FAIL.
- [ ] **Step 3: Write and run** `tool/make_practice_clips`, then `tool/make_practice_clips --check`. Expected: `practice clips OK` with the five sizes printed.
- [ ] **Step 4: Look at the clips by eye** (QuickTime on the Mac). Each good take moves gently. The bad take reads at once as an accidental pocket shot: dark, tilted, shaking, blurred.
- [ ] **Step 5: Implement** `practice_samples.dart` and add the pubspec entry.
- [ ] **Step 6: Run** the test, then `tool/check`. Expected: PASS; `ALL CHECKS PASSED`.
- [ ] **Step 7: Mutation checks:**
  - `bad: true` moved to `river`: `'… only bad_take is bad'` fails;
  - `sweep` deleting the cache folder itself: `'… leaves its siblings'` fails;
  - `copy` not cleaning up on failure: `'… no practice folder is left'` fails.
- [ ] **Step 8: Docs and commit** `feat(practice): the five sample clips and their tool`.
  - **D-214:** R14-6, the sizes, the APK growth (about 1.9 MB), and the redo command.
  - D-138: "Amended by D-214".
  - `flow.md`: a new "The practice guide (`lib/features/practice_guide/`, Phase 14)" section, starting with the samples.
  - `dev-setup.md`: one line on `tool/make_practice_clips` and its tools.

---

### Task 3: `TtCoachNote` and its placement

**Model:** Sonnet. **D-215**.

**Files:**
- Create:
  - `packages/taketray_ui/lib/src/components/coach_note.dart`
  - `packages/taketray_ui/test/components/coach_note_test.dart`, `coach_note_golden_test.dart`
  - `widgetbook/lib/components/coach.dart`
- Modify: `tt_metrics.dart`, `tt_colors.dart`, `taketray_ui.dart` (export), `widgetbook/lib/catalog.dart`.

**Interfaces:**
- Produces:
  ```dart
  enum TtCoachSide { below, above }

  @immutable
  class TtCoachPlacement {
    final TtCoachSide side;
    final double top;        // the note's top in the area
    final double maxHeight;  // the room on that side
    final double arrowX;     // the arrow's left, from the note's left
  }

  /// The hole for a control at [control]: 6 dp out on each side, left at
  /// least 4, width at most area.width - 4 - left (`guide.js:278-280`).
  Rect coachHoleOf(Rect control, Size area);

  /// min(controlRadius + 6, hole.height / 2, hole.width / 2) (`guide.js:282`).
  double coachHoleRadius(double controlRadius, Size hole);

  /// `guide.js:283-295`: below if the note fits, else above if it fits, else
  /// the larger side, capped. [insets] are the system bars (R14-11).
  TtCoachPlacement placeCoachNote({
    required Rect hole, required Size area, required double noteHeight,
    required EdgeInsets insets, bool video = false,
  });

  /// The note: top row (step, dots, Skip guide), title, body, an optional control.
  class TtCoachNote extends StatelessWidget {
    const new({
      required this.stepLabel,       // "Step 2 of 7"
      required this.step,            // 1-based
      this.stepCount = 7,
      required this.title,
      required this.body,
      required this.skipLabel,
      required this.onSkip,
      this.control,                  // step 2's button or slots
      this.side,                     // where the arrow is; null: no arrow
      this.arrowX = 0,
      this.outlined = false,         // the nudge's outline
      this.semanticsLabel,           // "Practice guide, step n of 7"
      super.key,
    });
  }

  /// The top row alone ("Step n of 7", the dots, Skip guide when [onSkip] is
  /// given), for the guide's full pages. [onPage]: the page colours
  /// (`guide.css` `.gd-page`: step onSurfaceVariant, Skip guide primary, dots
  /// onSurface 18 % and 50 %, the current one tertiary) and a 48 dp row.
  class TtCoachStepRow extends StatelessWidget {
    const new({required this.stepLabel, required this.step, this.stepCount = 7,
      this.skipLabel, this.onSkip, this.onPage = false, super.key});
  }

  /// The marigold ring and breathing halo of a lit control, for a widget
  /// inside the note (step 2's button). Still ring at reduced motion.
  class TtCoachGlow extends StatefulWidget {
    const new({required this.child, required this.radius, super.key});
  }
  ```
- **Rules:**
  - **The box:** full width minus 16 dp on each side; radius 20 (24 at text ≥ `largeTextScale`); elevation 3.
    - Light: `surfaceContainerLowest` with `onSurface` and `onSurfaceVariant`.
    - Dark: `inverseSurface` with `inverseOnSurface`, the body at 78 %.
  - **The arrow:** 14 dp square turned 45°, 6 dp over the edge facing the hole, radius 2. Its left is `clamp(holeCentreX - 16 - 7, 18, noteWidth - 32 - 32)` (`guide.js:295`).
  - **The top row:** at least 40 dp tall, gap 8, and it wraps.
    - "Step n of 7": labelMedium, the muted colour, tabular figures.
    - Seven dots: 6 dp, gap 4; the current one a 16 dp pill in `TtColors.coachStepInk` (#825500 in both themes); done dots at 55 % of the note's text colour, others at 20 %.
    - **Skip guide:** labelLarge, `primary` (light) or `inversePrimary` (dark), drawn 40 dp tall with 10 dp sides, inside a 48 dp target, at the end.
    - At text ≥ 1.5 the dots hide and "Step n of 7" stays.
  - **Title** titleMedium w700; **body** bodyMedium muted; padding 6 / 16 / 14 and gap 4 (`guide.css` `.gd-in`).
  - **Semantics:**
    - the step, title and body are one node, labelled `semanticsLabel`, sorted first (`OrdinalSortKey(0)`);
    - the body is a polite live region;
    - the dots are excluded;
    - **Skip guide** is its own button, sorted last (`OrdinalSortKey(2)`, R: note → lit control → Skip guide).
  - `outlined` draws a 3 dp `coachGlow` outline (the nudge).
  - **Placement:** the room above is `hole.top - 14 - minTop`, and below is `area.height - hole.bottom - 14 - (insets.bottom + 8)`. `minTop` is `insets.top + 8`, or `max(40, insets.top + 8)` with `video`.
  - `TtCoachGlow`: a 3 dp ring plus the halo 0 → 12 dp, 75 % → 0 %, peak at 70 % of 1.6 s. At reduced motion it is a still 3 dp ring plus a 4 dp ring at 38 %.
- **Metrics** (`tt_metrics.dart`, each with its source line):
  ```dart
  // guide.js:278: const pad = 6
  static const double coachHolePad = 6;
  // guide.js:280: x = Math.max(4, x)
  static const double coachHoleMinLeft = 4;
  // guide.js:285: gap = 14
  static const double coachNoteGap = 14;
  // guide.js:285: minTop = video ? 40 : 8
  static const double coachNoteMinTop = 8;
  static const double coachNoteMinTopVideo = 40;
  // guide.css: .gd-note { left: 16px; width: calc(100% - 32px) }
  static const double coachNoteSide = 16;
  // guide.css: .gd-note { border-radius: 20px }; .fs2 .gd-note { 24px }
  static const double coachNoteRadius = 20;
  static const double coachNoteRadiusLarge = 24;
  // guide.css: .gd-in { padding: 6px 16px 14px; gap: 4px }
  static const double coachNotePadTop = 6, coachNotePadSide = 16, coachNotePadBottom = 14, coachNoteRowGap = 4;
  // guide.css: .gd-arrow { width: 14px }, top: -6px, border-radius: 2px
  static const double coachArrowSize = 14, coachArrowOverlap = 6, coachArrowRadius = 2;
  // guide.js:295: Math.max(18, …)
  static const double coachArrowMinInset = 18;
  // guide.css: .gd-top { min-height: 40px; gap: 8px }
  static const double coachTopRowHeight = 40, coachTopRowGap = 8;
  // guide.css: .gd-dots i { width: 6px } gap: 4px; .on { width: 16px }
  static const double coachDotSize = 6, coachDotGap = 4, coachDotCurrentWidth = 16;
  // guide.css: .gd-dots i.done 55%; i 20%
  static const double coachDotDoneOpacity = 0.55, coachDotOpacity = 0.20;
  // guide.css: .gd-skip { min-height: 40px; padding: 0 10px }
  static const double coachSkipHeight = 40, coachSkipPadSide = 10;
  // guide.css: .rh-dark .gd { --gd-note-mute: … inverse-on-surface 78% }
  static const double coachNoteMutedOpacityDark = 0.78;
  // guide.css: .gd-hole { box-shadow: 0 0 0 3px var(--gd-glow) }
  static const double coachRingWidth = 3;
  // guide.css: @keyframes gdGlow { 0% … 75%; 70%, 100% { 12px … 0% } }
  static const double coachHaloSpread = 12, coachHaloStartOpacity = 0.75, coachHaloPeakAt = 0.7;
  // guide.css: .gd-hole::after { animation: gdGlow 1.6s }: the REC dot's rhythm
  static const double coachHaloMillis = 1600;
  // guide.css: .gd.rm .gd-hole { 0 0 0 7px … 38% }
  static const double coachStillRingSpread = 7, coachStillRingOpacity = 0.38;
  ```
  - `TtColors`:
    - `coachGlow`: light `#FFB952`, dark `#FAA800` (`guide.css` `--gd-glow`). It is `ttDarkScheme.tertiary` and `ttDarkScheme.tertiaryContainer`, so it is read from the scheme constants, not a raw colour;
    - `coachStepInk`: `ttLightScheme.tertiary` (#825500) in both themes.

- [ ] **Step 1: Write the failing tests** (`coach_note_test.dart`):
  ```dart
  test('coachHoleOf: 6 dp out; left clamped to 4; width clamped to the area', …)  // Rect(0,100,50,40) in 360 → left 4, width 56
  test('coachHoleRadius: 12+6 = 18; capped at half the height (26/2 = 13)', …)
  test('placeCoachNote: room below → below, top = hole.bottom + 14', …)
  test('placeCoachNote: no room below, room above → above, top = hole.top - 14 - height', …)
  test('placeCoachNote: neither fits → the larger side, maxHeight = its room', …)
  test('placeCoachNote: video keeps 40 dp from the top; insets.top 32 keeps 40 (normal) and 40 (video)', …)
  test('placeCoachNote: arrowX clamps to 18 at the left edge and to width-64 at the right', …)
  testWidgets('light: white box, radius 20, step/title/body/Skip guide in order', …)
  testWidgets('dark: inverseSurface box, inverseOnSurface title, body at 78 %', …)
  testWidgets('dots: 7, the current one 16 dp wide in #825500, earlier ones 55 %', …)
  testWidgets('text 1.5: no dots, "Step 3 of 7" stays, the row wraps, no overflow at 360 dp', …)
  testWidgets('Skip guide: a 48 dp target, read "Skip guide", calls onSkip', …)
  testWidgets('semantics: one note node "Practice guide, step 1 of 7" with title and body, then Skip guide last', …)
  testWidgets('the body is a live region', …)
  testWidgets('outlined: a 3 dp coachGlow outline', …)
  testWidgets('TtCoachStepRow(onPage: true): 48 dp, page colours; no Skip guide without onSkip', …)
  testWidgets('TtCoachGlow: halo 0 → 12 dp over 1.6 s; reduced motion: still 3 dp + 4 dp at 38 %', …)
  for (final b in Brightness.values) testWidgets('${b.name}: accessible (expectTtAccessible)', …)
  ```
  - Goldens (`coach_note_golden_test.dart`): `coach_note_{light,dark}`, `coach_note_control_{light,dark}` (with a `TtCoachGlow` button), `coach_note_2x_{light,dark}`, `coach_note_above_light` (arrow at the bottom).
- [ ] **Step 2: Run** `cd packages/taketray_ui && ../../tool/flutter test test/components/coach_note_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement** `coach_note.dart`, the metrics, the colours, the export, and the Widgetbook use cases (note, note with control, 2×, above, dark).
- [ ] **Step 4: Run** the tests with `--update-goldens` for the macOS set, look at every golden, then `tool/check`. Expected: PASS; `ALL CHECKS PASSED` (including the catalogue coverage test).
- [ ] **Step 5: Mutation checks:**
  - prefer above over below: `'… room below → below …'` fails;
  - drop the cap: `'… maxHeight = its room'` fails;
  - Skip guide sorted first: `'semantics: … Skip guide last'` fails;
  - dots shown at 1.5: `'text 1.5: no dots …'` fails.
- [ ] **Step 6: Docs and commit** `feat(ui): TtCoachNote, its placement and the coach glow`.
  - **D-215:** the note, R14-11, the semantics order, the colours.
  - `flow.md`: "Design-system pieces for the practice guide (`coach_note.dart`, `coach_overlay.dart`, D-215, D-216)".

---

### Task 4: `TtCoachOverlay`: targets, dim, hole, glow, hit testing and the TalkBack proxy

**Model:** Opus. **D-216**.

**Files:**
- Create:
  - `packages/taketray_ui/lib/src/components/coach_overlay.dart`
  - `packages/taketray_ui/test/components/coach_overlay_test.dart`, `coach_overlay_golden_test.dart`
- Modify:
  - `shooting_mode_card.dart` (`switchCoachId`), `nav_pill.dart` (`TtNavItem.coachId`), `tag_done.dart` (`primaryCoachId`)
  - `tt_metrics.dart`, `tt_colors.dart`, `taketray_ui.dart`
  - `widgetbook/lib/components/coach.dart`
- Test: `shooting_mode_card_test.dart`, `nav_pill_test.dart`, `tag_done_test.dart` (each `coachId` registers; none changes a golden).

**Interfaces:**
- Consumes: Task 3 (`coachHoleOf`, `coachHoleRadius`, `placeCoachNote`, `TtCoachGlow`, the metrics).
- Produces:
  ```dart
  /// How a lit control is lit.
  enum TtCoachLight {
    tap,    // ring + halo; pointers in the hole reach the control
    look,   // no ring, no halo; a tap in the hole nudges (step 2's card)
    group,  // ring round a group; pointers reach whichever row is tapped
  }

  /// How the hole reaches a new control.
  enum TtCoachMove { glide, pop }

  /// What TalkBack hears and does for the lit control, re-exposed over the hole.
  @immutable
  class TtCoachProxy {
    const new({required this.label, this.toggled, this.enabled = true, this.onActivate, this.items = const []});
    final String label; final bool? toggled; final bool enabled;
    final VoidCallback? onActivate;
    final List<TtCoachProxy> items; // a group's rows, top to bottom
  }

  /// The lit-able controls on screen, by id. A ChangeNotifier: it notifies when one comes or goes.
  class TtCoachTargets extends ChangeNotifier {
    /// The control's bounds in [ancestor]'s space, its corner radius and proxy; null when absent.
    ({Rect rect, double radius, TtCoachProxy? proxy})? find(String id, RenderBox ancestor);
  }

  class TtCoachScope extends InheritedWidget {
    const new({required this.targets, required super.child, super.key});
    static TtCoachTargets? maybeOf(BuildContext context);
  }

  /// Registers [child] as [id] with the nearest TtCoachScope. With none it is
  /// [child] in a KeyedSubtree(ValueKey(id)): nothing changes in the real app.
  class TtCoachTarget extends StatefulWidget {
    const new({required this.id, required this.child, this.radius = 0, this.proxy, super.key});
  }

  class TtCoachOverlay extends StatefulWidget {
    const new({
      required this.targets,
      required this.litId,          // null: dim only (a route is settling)
      required this.light,
      required this.move,
      required this.scrimOpacity,   // 0.62 / 0.70 / 0.38
      required this.note,           // a TtCoachNote, placed by the overlay
      required this.onBlockedTap,   // a tap outside the hole (or in a look hole)
      this.nudge = 0,               // bump to play the nudge
      this.video = false,
      this.visible = true,          // false under the Leave dialog
      super.key,
    });
  }

  // shooting_mode_card.dart:  final String? switchCoachId;  // the switch, proxy "Shooting mode", toggled: on
  // nav_pill.dart, TtNavItem: final String? coachId;        // that destination, proxy its label + badge label
  // tag_done.dart:            final String? primaryCoachId; // the primary button
  ```
- **Rules:**
  - **Dim:** black at `scrimOpacity`, painted everywhere but the hole (an even-odd path). The overlay is never an `Opacity` over the app (Glass rule).
  - **Hole:** `coachHoleOf(target rect)`, radius `coachHoleRadius(target radius)`. The rect is re-read after each frame that the app draws anyway (a post-frame callback re-added each frame, which never schedules frames itself), so scrolling, the keyboard, 2× text and route transitions move it. When the rect changes it calls `setState`.
  - **Ring and halo:**
    - `tap` and `group`: a 3 dp `coachGlow` ring just outside the hole, and the halo as `TtCoachGlow`;
    - `look`: neither;
    - reduced motion: the still ring.
  - **Hit testing:**
    - inside the hole, `tap` and `group` return false from `hitTest`, so the control under it gets the pointer;
    - `look` absorbs it and calls `onBlockedTap`;
    - outside the hole every pointer is absorbed; a tap calls `onBlockedTap`;
    - the note is hit-testable (Skip guide, the step 2 button).
  - **Motion** (`tt.motion`):
    - first show: the dim fades in over `medium2` (standard), and the note fades in and moves 8 dp toward the hole over `short4` (emphasizedDecelerate);
    - `glide`: the hole moves its rect and radius together over `medium2` (emphasized), and the note crossfades to its new place over `short4`;
    - `pop`: the dim stays, and when the new target appears the halo starts at 10 dp and settles to the ring over `medium1` (emphasizedDecelerate). Then the note comes in;
    - **nudge:** the note scales 1 → 1.03 → 1 over 240 ms, with a 3 dp outline for 600 ms, and the halo flashes once to 8 dp at 70 %;
    - **reduced motion:** the hole jumps, the notes only fade (150 ms), and a nudge shows only the outline.
  - **The note** is laid out once with `maxWidth: area.width - 32` and `maxHeight: max(room above, room below)`, in a `SingleChildScrollView` that shrink-wraps. It is then placed by `placeCoachNote` with its laid-out height. It never covers the hole.
  - **No target** (`litId` null, or not registered yet): the dim with no hole and no note.
  - **TalkBack:**
    - the overlay's semantics are wrapped in `BlockSemantics`;
    - the note comes first (`OrdinalSortKey(0)`), then a proxy node over the hole, then Skip guide;
    - the proxy carries the target's `TtCoachProxy`: its label, a button or a toggle (`toggled`), `onTap: onActivate`. A group gets one child node per item in order, a disabled item `enabled: false`;
    - each new `litId`, or a new note title on the same target, sends `SemanticsService.sendAnnouncement` with the note's label, title and body.
  - **The three package components:** with no coach id they build exactly as today, and their goldens do not change.
- **Metrics:**
  ```dart
  // guide.css: --gd-scrim: rgba(0,0,0,.62); .rh-dark .gd .70; .gd.light .38
  static const double coachScrimLight = 0.62, coachScrimDark = 0.70, coachScrimVideo = 0.38;
  // guide.css: @keyframes gdPop { from { 0 0 0 10px … } }
  static const double coachPopSpread = 10;
  // guide.css: @keyframes gdNudge { 40% { scale(1.03) } } 240ms
  static const double coachNudgeScale = 1.03, coachNudgeMillis = 240;
  // practice-guide.md Motion: "a 3 dp marigold outline for 600 ms"
  static const double coachNudgeOutlineMillis = 600;
  // guide.css: @keyframes gdFlash { 35% { 0 0 0 8px … 70% } }
  static const double coachFlashSpread = 8, coachFlashOpacity = 0.7;
  // guide.css: @keyframes gdIn { from { translateY(-8px) } }
  static const double coachNoteEnterOffset = 8;
  // practice-guide.md Motion: "Notes: fade only, 150 ms"
  static const double coachReducedFadeMillis = 150;
  ```
  - `TtColors.coachScrim`: black, the base colour of the dim (the opacity comes from the metric).

- [ ] **Step 1: Write the failing tests** (`coach_overlay_test.dart`, over a small test screen with three registered targets):
  ```dart
  testWidgets('TtCoachTarget with no scope builds its child in a KeyedSubtree, nothing else', …)
  testWidgets('the hole is the target + 6 dp; the dim is 62 % light, 70 % dark, 38 % when asked', …)
  testWidgets('a tap in a tap hole reaches the control; outside it calls onBlockedTap only', …)
  testWidgets('a look hole: the tap is absorbed and nudges; the control is not called', …)
  testWidgets('a group hole: a tap on row 2 reaches row 2', …)
  testWidgets('a long-press outside the hole reaches nothing', …)
  testWidgets('the hole follows a target that scrolls 80 dp: rect after the frame', …)
  testWidgets('the note never overlaps the hole at 360 x 640 and 2x text, for targets at the top, middle and bottom', …)
  testWidgets('glide: halfway through medium2 the hole is between the two rects; reduced motion: at the new rect at once', …)
  testWidgets('pop: no hole until the new target is registered, then the 10 dp halo settles', …)
  testWidgets('nudge: scale 1.03 at 40 %; reduced motion: no scale, the outline only', …)
  testWidgets('visible false: nothing drawn and nothing absorbed', …)
  testWidgets('semantics: the screen under is blocked; note, proxy, Skip guide in that order', …)
  testWidgets('proxy: label, toggled state; a semantics tap runs onActivate', …)
  testWidgets('a group proxy: one node per row, a disabled row not tappable', …)
  testWidgets('a new litId sends one announcement with the note\'s text', …)
  testWidgets('glass: an overlay over a TtNavPill leaves its expectGlassStructure intact', …)
  ```
  - `shooting_mode_card_test.dart`: `'switchCoachId registers the switch, proxy "Shooting mode", toggled'`; `'no coach id: unchanged (characterization)'`.
  - `nav_pill_test.dart`: `'TtNavItem.coachId registers that destination; its proxy reads its label and badge'`.
  - `tag_done_test.dart`: `'primaryCoachId registers the primary button'`.
  - Goldens: `coach_overlay_tap_{light,dark}`, `coach_overlay_look_light`, `coach_overlay_group_light`, `coach_overlay_still_{light,dark}` (reduced motion), `coach_overlay_video_dark` (38 %). Halo goldens are taken at a fixed time (`pump(800 ms)`).
- [ ] **Step 2: Run** `cd packages/taketray_ui && ../../tool/flutter test test/components/coach_overlay_test.dart test/components/shooting_mode_card_test.dart test/components/nav_pill_test.dart test/components/tag_done_test.dart`. Expected: the new tests FAIL; the characterization ones PASS.
- [ ] **Step 3: Implement** `coach_overlay.dart`, the three coach ids, the metrics, the export and the Widgetbook use cases (tap, look, group, still, dark, video).
- [ ] **Step 4: Run** the tests with `--update-goldens`, look at every golden (including the three components' existing ones, which must be unchanged), then `tool/check`. Expected: PASS; `ALL CHECKS PASSED`.
- [ ] **Step 5: Mutation checks:**
  - hit test true inside a tap hole: `'a tap in a tap hole reaches the control …'` fails;
  - `look` passing through: `'a look hole …'` fails;
  - the rect read once: `'the hole follows a target that scrolls …'` fails;
  - no `BlockSemantics`: `'semantics: the screen under is blocked …'` fails;
  - the glide ignoring reduced motion: `'… reduced motion: at the new rect at once'` fails.
- [ ] **Step 6: Docs and commit** `feat(ui): TtCoachOverlay, coach targets and the TalkBack proxy`.
  - **D-216:** the overlay as a sibling above the navigator (Glass), hit testing (R14-4's half), the frame-by-frame rect, the proxy, and the motion table with its reduced-motion column.
  - `flow.md`: the Task 3 section continues.

---

### Task 5: The beats, worked out from the practice state

**Model:** Sonnet. **D-217**.

**Files:**
- Create:
  - `app/lib/features/practice_guide/view_models/practice_beats.dart`
  - `app/test/features/practice_guide/practice_beats_test.dart`
- Modify: `app/lib/l10n/app_en.arb`.

**Interfaces:**
- Consumes: Task 4 (`TtCoachLight`).
- Produces:
  ```dart
  enum PracticeBeat { on, film, off, tab, startTagging, tag, skip, sorted, reel, edit, editor, send, done }

  /// The tag player's clip showing, as the beat needs it; null while the session loads.
  @immutable
  class PracticeTagView { const new({required this.done, required this.currentIsBad}); final bool done; final bool currentIsBad; }

  @immutable
  class PracticeFacts {
    const new({required this.path, required this.reelId, required this.sheetOpen, required this.recorded,
      required this.pending, required this.shootingOn, required this.filming, required this.tag,
      required this.kept, required this.skipped});
    final String path;        // the practice router's location path
    final int reelId;         // "My first reel"
    final bool sheetOpen;     // a popup is open (the editor sheet)
    final int recorded;       // sample clips landed, 0..5
    final int pending;        // practice To tag
    final bool shootingOn;
    final bool filming;       // step 2's clips landing, or the 1.6 s after
    final PracticeTagView? tag;
    final int kept;           // clips in the practice reel
    final int skipped;        // practice Skipped
  }

  const int practiceStepCount = 7;
  const int practiceSampleCount = 5;

  /// `guide.js` beatOf(), line for line.
  PracticeBeat beatOf(PracticeFacts f);
  int stepOf(PracticeBeat beat);                   // on 1, film 2, off 3, tab/startTagging 4, tag/skip/sorted 5, reel/edit/editor/send 6, done 7
  ({String title, String body}) noteOf(PracticeBeat beat, PracticeFacts f, AppLocalizations l10n);
  String? litTargetOf(PracticeBeat beat, {required int reelId}); // null for send and done (pages)
  TtCoachLight lightOf(PracticeBeat beat);         // film: look; editor: group; else tap
  bool isVideoBeat(PracticeBeat beat);             // tag, skip, sorted: the 38 % dim and the 40 dp top

  /// The finder keys on the lit controls (R14-13).
  abstract final class PracticeTargets {
    static const shootingSwitch = 'guide.shootingSwitch';
    static const shootingCard = 'guide.shootingCard';
    static const addSamples = 'guide.addSamples';
    static const toTagTab = 'guide.toTagTab';
    static const startTagging = 'guide.startTagging';
    static const skip = 'guide.skip';
    static const seeReels = 'guide.seeReels';
    static const editVideo = 'guide.editVideo';
    static const editorList = 'guide.editorList';
    static String reelChip(int reelId) => 'guide.reelChip.$reelId';
    static String reelCard(int reelId) => 'guide.reelCard.$reelId';
  }
  ```
- **Rules:** `beatOf`, in order (`guide.js:142-158`):
  1. path `Routes.practiceDone` → `done`; `Routes.practiceSend` → `send`.
  2. path `Routes.tagPlayer`: tag null → `tag` (loading); `tag.done` → `sorted`; `currentIsBad` → `skip`; else `tag`.
  3. path `Routes.reel(reelId)` → `sheetOpen ? editor : edit`.
  4. path `Routes.toTag` → `startTagging`.
  5. `recorded > 0 && pending == 0` → `reel`.
  6. `shootingOn` → `recorded >= 5 && !filming ? off : film`.
  7. Otherwise `recorded >= 5 ? tab : on`.

  `noteOf`:
  - `film`:
    - `recorded >= 5` → `guideFilmedTitle` / `guideFilmedBody`;
    - `filming` → `guideFilmTitle` / `guideAdding(recorded)`;
    - else `guideFilmTitle` / `guideFilmBody`.
  - `tag`:
    - `kept == 0` → `guideTagTitle` / `guideTagBody`;
    - `skipped > 0 && kept == 2` → `guideBackToTagging` / `guideTagNextBody`;
    - else `guideTagNextTitle` / `guideTagNextBody`.
  - `sorted` → `guideSortedTitle` / `guideSortedBody(kept, skipped)`.

  `litTargetOf`:

  | Beat | Lit control |
  |---|---|
  | `on`, `off` | shootingSwitch |
  | `film` | shootingCard |
  | `tab` | toTagTab |
  | `startTagging` | startTagging |
  | `tag` | reelChip(reelId) |
  | `skip` | skip |
  | `sorted` | seeReels |
  | `reel` | reelCard(reelId) |
  | `edit` | editVideo |
  | `editor` | editorList |
- **Strings** (`app_en.arb`, verbatim; R14-12):
  - `guideStep` `"Step {n} of 7"` · `guideNoteSemantics` `"Practice guide, step {n} of 7"` · `guideSkipGuide` `"Skip guide"`
  - `guideOnTitle` `"Going out to film? Turn on Shooting mode first."` · `guideOnBody` `"While it's on, every new video you record waits for you in To tag."`
  - `guideFilmTitle` `"Now film like you normally do."` · `guideFilmBody` `"For practice, TakeTray adds 5 sample clips, as if you'd just filmed them."` · `guideAddSamples` `"Add 5 sample clips"` · `guideAdding` `"Adding clips… {n} of 5"` · `guideFilmedTitle` `"Done: 5 clips filmed."` · `guideFilmedBody` `"In real use, they land in To tag by themselves while you film."`
  - `guideOffTitle` `"Done filming? Turn Shooting mode off."` · `guideOffBody` `"Then the videos you take later don't land in To tag."`
  - `guideTabTitle` `"Your clips went straight to To tag."` · `guideTabBody` `"The 5 on the tab are the clips you just filmed. Tap To tag."`
  - `guideStartTaggingTitle` `"Your 5 clips are already here."` · `guideStartTaggingBody` `"No digging through your gallery. Tap Start tagging."`
  - `guideTagTitle` `"Watch the clip, then tap the reel it belongs to."` · `guideTagBody` `"For now, that's My first reel. In real use, you'll see your own reels here."` · `guideTagNextTitle` `"One tap per clip."` · `guideTagNextBody` `"The next one comes up on its own."`
  - `guideSkipTitle` `"Not every take is a keeper. Tap Skip."` · `guideSkipBody` `"Skip takes it out of To tag. The video stays in your gallery, and you can bring it back from Skipped."` · `guideBackToTagging` `"Good. Back to one tap per clip."`
  - `guideSortedTitle` `"All 5 clips are sorted."` · `guideSortedBody` `"{kept} in My first reel, {skipped} skipped. Next, send them to your editor: tap See your reels."`
  - `guideReelTitle` `"Open your reel."` · `guideReelBody` `"Every reel you plan lives here, on Reels."`
  - `guideEditTitle` `"Your reel has the 4 clips you kept, in the order you filmed them."` · `guideEditBody` `"When you're ready to edit, tap Edit video."`
  - `guideEditorTitle` `"Pick the app you edit in."` · `guideEditorBody` `"Tap the one you use. A practice run sends nothing."`

- [ ] **Step 1: Write the failing tests** (`practice_beats_test.dart`). One test per row of the prototype's gallery states (hub 47–53), with the facts `prep()` builds:
  ```dart
  test('fresh: on', …)                                                // recorded 0, off
  test('shooting on, 0 clips: film; 3 landing: film "Adding clips… 3 of 5"', …)
  test('shooting on, 5 clips, still filming: film "Done: 5 clips filmed."', …)
  test('shooting on, 5 clips, not filming: off', …)
  test('off, 5 pending on Home: tab', …)
  test('on /to-tag whatever the clips: startTagging', …)
  test('player loading: tag; clip 1 (kept 0): tag "Watch the clip…"', …)
  test('clip 2 (kept 1): "One tap per clip."', …)
  test('clip 3, the bad take: skip', …)
  test('clip 4 (kept 2, skipped 1): "Good. Back to one tap per clip."; clip 5 (kept 3): "One tap per clip."', …)
  test('player done: sorted, "4 in My first reel, 1 skipped. …"', …)
  test('Home, 5 recorded, 0 pending: reel', …)
  test('reel page: edit; with a popup: editor', …)
  test('/practice/send: send; /practice/done: done', …)
  test('steps: 1,2,3,4,4,5,5,5,6,6,6,6,7 for the beats in enum order', …)
  test('lit targets: film → shootingCard (look); editor → editorList (group); send and done → null', …)
  test('video beats: tag, skip, sorted only', …)
  ```
- [ ] **Step 2: Run** `cd app && ../tool/flutter test test/features/practice_guide/practice_beats_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement** `practice_beats.dart` and the strings, then `gen-l10n`.
- [ ] **Step 4: Run** the test, then `tool/check`. Expected: PASS; `ALL CHECKS PASSED`.
- [ ] **Step 5: Mutation checks:**
  - the `toTag` rule after the `reel` rule: `'on /to-tag whatever the clips …'` fails;
  - `kept == 2` without `skipped > 0`: `'clip 4 …'` fails;
  - `filming` ignored in rule 6: `'… still filming: film …'` fails.
- [ ] **Step 6: Docs and commit** `feat(practice): the beats, from the practice state`.
  - **D-217:** the port of `beatOf`, the loading row, R14-12, the targets.
  - `flow.md`: the practice section, "The beat".

---

### Task 6: The practice seams, the hand-off page and the done page

**Model:** Sonnet. **D-218**.

**Files:**
- Create:
  - `app/lib/features/practice_guide/practice_seams.dart`
  - `app/lib/features/practice_guide/views/practice_handoff_screen.dart`, `practice_done_screen.dart`, `practice_loop.dart`
  - tests `practice_pages_test.dart`, `practice_pages_golden_test.dart`
- Modify: `router/routes.dart`, `app_en.arb`, `tt_metrics.dart`, `tt_colors.dart`.

**Interfaces:**
- Consumes: Task 5 (`stepOf`, `practiceStepCount`), Task 3 (`TtCoachStepRow(onPage: true)` for the pages' top row).
- Produces:
  ```dart
  // practice_seams.dart: the providers the practice container overrides.
  enum PracticeEnd { finish, skip }
  typedef PracticeExit = Future<void> Function(PracticeEnd how);
  typedef PracticeHandOff = void Function(EditorPick pick);

  @Riverpod(keepAlive: true) bool practiceMode(Ref ref) => false;
  @Riverpod(keepAlive: true) int practiceReelId(Ref ref) => throw UnimplementedError('practice only');
  @Riverpod(keepAlive: true) PracticeExit practiceExit(Ref ref) => throw UnimplementedError('practice only');
  @Riverpod(keepAlive: true) PracticeHandOff? practiceHandOff(Ref ref) => null;

  // routes.dart
  static const practiceSend = '/practice/send';
  static const practiceEditorParameter = 'editor';
  static String practiceSendOf(EditorPick pick);   // '/practice/send?editor=capcut'
  static const practiceDone = '/practice/done';

  class PracticeHandoffScreen extends ConsumerWidget { const new({required this.editor, super.key}); final EditorPick editor; }
  class PracticeDoneScreen extends ConsumerWidget { const new({super.key}); }
  class PracticeLoop extends StatelessWidget { const new({this.mini = false, super.key}); }
  ```
- **Rules:**
  - **Hand-off** (hub 52 "send"):
    - the top row: Step 6 of 7, the dots and Skip guide (`practiceExit(skip)`);
    - the dark card, radius 24, padding 12, gap 10:
      - the head: `TtAppIcon(fallbackLetters:)` with no PNG (the sheet's letters; never the app's own icon), the name (`editorName`, or `guideSendYourEditor` for Other app), and a "Practice preview" pill;
      - a 150 dp preview with clip 1's thumbnail at 85 % and a 40 dp play mark;
      - the timeline: the practice reel's clips in shooting order, numbered 1–4 in marigold badges, sliding in from 28 dp to the right, 110 ms apart after 200 ms, `medium2` each (all at once at reduced motion);
    - the copy, by editor:
      - CapCut and Edits: `guideSendTitle(name)` and `guideSendBody`;
      - VN: `guideSendTitleVn` and `guideSendBodyVn`;
      - Other app: `guideSendTitleShare` and `guideSendBodyShare`;
    - **Next** (filled, large) is pinned to the bottom and goes to `Routes.practiceDone`.
    - The card is one image node, `guideSendArtLabel(name)`. The headline gets focus when the page appears.
  - **Done** (hub 53):
    - "Step 7 of 7", dots, no Skip guide;
    - the loop (52 dp tiles: On secondaryContainer, Film a `TtColors.record` dot, Off plain, Tag tertiaryContainer, Edit primary; chevrons between; a list at text ≥ 1.5);
    - "That's TakeTray" (headlineSmall), `guideDoneLine` (bodyLarge, onSurface, w600), `guideDoneReplay`, and the safety line (`verified_user`, bodySmall);
    - **Finish** (filled, large) is pinned and calls `practiceExit(finish)`;
    - the body scrolls at 2×, and the heading gets focus when the page appears.
  - `PracticeLoop(mini: true)`: 40 dp tiles, labelMedium. The loop is one node, `guideLoopLabel`.
- **Strings:**
  - `guideSendTitle` `"In real use, {editor} opens now with your 4 clips in order."` · `guideSendBody` `"You edit there as usual. A practice run sends nothing."`
  - `guideSendTitleVn` `"In real use, TakeTray copies your 4 clips for VN, then VN opens."` · `guideSendBodyVn` `"VN needs its own copies. TakeTray deletes them when you tap Done editing."`
  - `guideSendTitleShare` `"In real use, Android's share menu opens with your 4 clips in order."` · `guideSendBodyShare` `"Pick any app there. A practice run sends nothing."`
  - `guideSendTag` `"Practice preview"` · `guideSendYourEditor` `"Your editor"` · `guideSendArtLabel` `"{editor} with clips 1, 2, 3 and 4 in filming order"` · `guideNext` `"Next"`
  - `guideDoneTitle` `"That's TakeTray"` · `guideDoneLine` `"Shooting mode on → film → off → tag → edit."` · `guideDoneReplay` `"You can replay this guide from Settings."` · `guideDoneSafe` `"Finish clears the practice reel and clips. Your own reels stay as they are."` · `guideFinish` `"Finish"`
  - `guideLoopOn` `"On"` · `guideLoopFilm` `"Film"` · `guideLoopOff` `"Off"` · `guideLoopTag` `"Tag"` · `guideLoopEdit` `"Edit"` · `guideLoopLabel` `"Shooting mode on, film, off, tag, edit"`
- **Metrics** (each quoting `guide.css`): `practicePagePadTop 4`, `practicePagePadSide 24`, `practicePagePadBottom 8`, `practicePageGap 16` (`.gd-pbody`); `practiceFootPadTop 8`, `practiceFootPadBottom 24` (`.gd-pfoot`); `practicePageTopRow 48` (`.gd-page .gd-top`); `practiceArtRadius 24`, `practiceArtPad 12`, `practiceArtGap 10` (`.gd-art`); `practiceArtHeadHeight 36`, `practiceArtIcon 32`, `practiceArtIconRadius 10`; `practiceArtTagPadV 3`, `practiceArtTagPadH 8`, `practiceArtTagOpacity 0.12`, `practiceArtTagTextOpacity 0.8`; `practicePreviewHeight 150`, `practicePreviewHeightLarge 110`, `practicePreviewRadius 14`, `practicePreviewOpacity 0.85`, `practicePlaySize 40`; `practiceTimelinePad 8`, `practiceTimelineGap 6`, `practiceTimelineRadius 12`, `practiceTimelineOpacity 0.08`, `practiceThumbRadius 8`; `practiceBadgeSize 20`, `practiceBadgeRadius 10`, `practiceBadgeInset 4`; `practiceSlideDx 28`, `practiceSlideStaggerMillis 110`, `practiceSlideDelayMillis 200`; `practiceLoopTile 52`, `practiceLoopTileRadius 18`, `practiceLoopIcon 26`, `practiceLoopTileMini 40`, `practiceLoopTileMiniRadius 14`, `practiceLoopIconMini 20`, `practiceLoopChevron 8`, `practiceLoopChevronStroke 2`; `practiceSafeIcon 18`.
  - `TtColors`: `practiceArt` `#15171A` and `practiceBadge` `#FFB952` on `onPracticeBadge` `#291800` (`.gd-art`, `.gd-ed-tl b`), each marked `style-check: allow` with its source.

- [ ] **Step 1: Write the failing tests** (`practice_pages_test.dart`, over a VmHarness container with a reel of 4 clips and the seams overridden):
  ```dart
  testWidgets('CapCut: "In real use, CapCut opens now with your 4 clips in order.", the name, Practice preview', …)
  testWidgets('Edits: the same with "Instagram Edits"', …)
  testWidgets('VN: the copies title and body', …)
  testWidgets('Other app: the share title and body, "Your editor" on the card', …)
  testWidgets('the timeline shows the 4 clips in shooting order, numbered 1-4', …)
  testWidgets('the card reads "CapCut with clips 1, 2, 3 and 4 in filming order"; the headline is focused', …)
  testWidgets('Next goes to /practice/done; Skip guide calls practiceExit(skip) once', …)
  testWidgets('done: Step 7 of 7, no Skip guide; Finish calls practiceExit(finish)', …)
  testWidgets('done at 2x: the loop is a list, the body scrolls, Finish stays pinned and visible', …)
  testWidgets('hand-off at 2x: preview 110 dp, Next pinned and visible', …)
  testWidgets('reduced motion: the 4 timeline clips are in place at the first frame', …)
  testWidgets('the loop reads "Shooting mode on, film, off, tag, edit"', …)
  test('Routes.practiceSendOf(EditorPick.vn) is /practice/send?editor=vn', …)
  ```
  - Goldens (macOS): `practice_send_{capcut,vn,other}_{light,dark}`, `practice_done_{light,dark}`, `practice_done_2x_{light,dark}`.
- [ ] **Step 2: Run** `cd app && ../tool/flutter test test/features/practice_guide/practice_pages_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement** the seams (then `build_runner`), the routes, the three widgets, the strings, the metrics and the colours.
- [ ] **Step 4: Run** the tests, run the goldens with `--update-goldens` and look at each, then `tool/check`. Expected: PASS; `ALL CHECKS PASSED`.
- [ ] **Step 5: Mutation checks:**
  - VN given the CapCut copy: `'VN: the copies title …'` fails;
  - the timeline in add order rather than shooting order: `'… in shooting order …'` fails;
  - Finish not pinned: `'done at 2x: … Finish stays pinned …'` fails.
- [ ] **Step 6: Docs and commit** `feat(practice): the hand-off and done pages`.
  - **D-218:** the seams, the two pages, the neutral card.
  - `flow.md`: the practice section, "The pages".

---

### Task 7: The practice run: its container, stand-ins, router, Back and leaving

**Model:** Opus. **D-219**.

**Files:**
- Create:
  - `app/lib/features/practice_guide/view_models/practice_run.dart`
  - `app/lib/features/practice_guide/practice_scope.dart`, `practice_stand_ins.dart`, `practice_router.dart`
  - `app/lib/features/practice_guide/views/leave_practice_dialog.dart`
  - tests `practice_run_test.dart`, `practice_stand_ins_test.dart`, and `app/test/features/practice_guide/practice_support.dart` (a `PracticeHarness`)
- Modify:
  - `app/lib/app.dart` (the router swap, the builder, the sweep at start)
  - `app/lib/router/app_router.dart` (factor the tab shell into `tabShellRoute(...)`, unchanged in behaviour)
  - `app_en.arb`
- Test: `app/test/router/app_router_test.dart` (characterization: green before and after the factoring), `app/test/app_test.dart`.

**Interfaces:**
- Consumes: Task 2 (`PracticeSampleFiles`), Task 4 (`TtCoachTargets`, `TtCoachScope`), Task 5 (`practiceSampleCount`), Task 6 (the seams, both pages, the routes).
- Produces:
  ```dart
  // app_router.dart: the real router uses it as before.
  StatefulShellRoute tabShellRoute({required GlobalKey<NavigatorState> rootNavigatorKey, required PopupRouteTracker popups});

  // practice_router.dart
  /// The tab shell plus /practice/send and /practice/done; starts at /reels;
  /// no onboarding redirect; an unknown location goes to /reels.
  GoRouter buildPracticeRouter(Ref ref);

  // practice_stand_ins.dart: every one records what it refused (method names only).
  mixin PracticeRefusals { List<String> get refused; }
  class PracticeMediaBridge with PracticeRefusals implements MediaBridge { new(this._real, this._files); }
  class PracticeEditorsBridge with PracticeRefusals implements EditorsBridge { new(this._real); }
  class PracticeBackgroundBridge with PracticeRefusals implements BackgroundBridge { const new(); }
  class PracticeCopyBridge with PracticeRefusals implements CopyBridge {}
  class PracticeFilesBridge with PracticeRefusals implements FilesBridge {}
  class PracticeLinksBridge with PracticeRefusals implements LinksBridge {}
  class PracticeShareBridge with PracticeRefusals implements ShareBridge {}
  /// The switch only flips the memory database's Shooting mode: no access, no notification ask, no scan.
  class PracticeShootingModeController extends ShootingModeController {}
  /// A ScaffoldMessenger that removes every snack the moment it is shown.
  class PracticeSilentMessenger extends ScaffoldMessenger {}
  /// Every Back opens Leave, or closes it when open (R14-10).
  class PracticeBackButtonDispatcher extends RootBackButtonDispatcher { new(this.onBack); final Future<void> Function() onBack; }

  // practice_scope.dart
  /// The overrides of the practice container (R14-1).
  List<Override> practiceOverrides({
    required ProviderContainer real, required AppDatabase db, required int reelId,
    required PracticeSampleFiles files, required Directory thumbnailDir,
    required GlobalKey<ScaffoldMessengerState> messengerKey, required PracticeExit exit,
  });

  // practice_run.dart
  enum PracticeFrom { setup, settings }

  @immutable
  class PracticeRun {
    final PracticeFrom from;
    final ProviderContainer container;     // parentless
    final GoRouter router;                 // container.read(appRouterProvider)
    final PracticeBackButtonDispatcher back;
    final TtCoachTargets targets;
    final GlobalKey<ScaffoldMessengerState> messengerKey;
  }

  @Riverpod(keepAlive: true)
  class PracticeRunner extends _$PracticeRunner {
    PracticeRun? build() => null;
    /// Copies the samples, opens NativeDatabase.memory() with "My first reel"
    /// (Collecting) and nothing else, builds the container and the router.
    /// False, with nothing left behind, when a run is on or it cannot start.
    Future<bool> start(PracticeFrom from);
    /// Ends the run once: the app shows the real router at once; after that
    /// frame the container (and its database) and the router are disposed
    /// and the sample folder deleted. skip: "Guide closed…" on the real root
    /// messenger. finish: markHomeTipSeen, then go(Routes.reels).
    Future<void> end(PracticeEnd how);
  }
  @Riverpod(keepAlive: true)
  class PracticeLeaving extends _$PracticeLeaving { bool build() => false; }  // in the practice container

  // practice_scope.dart, overridden with the run's copies
  @Riverpod(keepAlive: true)
  PracticeSampleFiles practiceSampleFiles(Ref ref) => throw UnimplementedError('practice only');

  // leave_practice_dialog.dart
  /// "Leave the practice run?", Keep going / Leave. True for Leave.
  Future<bool> showLeavePracticeDialog(BuildContext context);
  ```
- **Rules:**
  - **The container** (`ProviderContainer(overrides: practiceOverrides(...))`, with no parent) overrides:

    | Provider | Practice value |
    |---|---|
    | `appDatabaseProvider` | the memory database |
    | `clockProvider` | the real container's clock |
    | `mediaBridgeProvider` | `PracticeMediaBridge` |
    | `editorsBridgeProvider` | `PracticeEditorsBridge` |
    | `backgroundBridgeProvider` | `PracticeBackgroundBridge` |
    | `copyBridgeProvider` | `PracticeCopyBridge` |
    | `filesBridgeProvider` | `PracticeFilesBridge` |
    | `linksBridgeProvider` | `PracticeLinksBridge` |
    | `shareBridgeProvider` | `PracticeShareBridge` |
    | `thumbnailCacheProvider` | a `ThumbnailCache` on `<cache>/practice/thumbs` (Review Focus 3) |
    | `shootingModeControllerProvider` | `PracticeShootingModeController` |
    | `onboardingControllerProvider` | fixed flags: all true, offered true |
    | `rootMessengerKeyProvider` | the silent messenger's key |
    | `appRouterProvider` | `buildPracticeRouter` |
    | `practiceModeProvider` | true |
    | `practiceReelIdProvider` | the seeded reel's id |
    | `practiceExitProvider` | the runner's `end` |
    | `practiceSampleFilesProvider` | the run's sample copies |
    | `practiceHandOffProvider` | `(pick) => router.push(Routes.practiceSendOf(pick))` |
  - **The stand-ins' answers:**
    - `PracticeMediaBridge`:
      - `accessReport` and `requestAccess` → full (never asks Android);
      - `volumes` and every list → [];
      - `thumbnail` → null; `thumbnailOfUri` → `files.posterOf(uri)`; `photoStill` → null;
      - `currentZoneId` and `zoneOffsetsMs` → the real bridge's (read-only); `pendingZoneChanges` → []; `clearZoneChangesUpTo` → nothing;
      - `readableUris` → the sample URIs whose copies exist; `persistedUris` → the sample URIs; `releaseUris` → nothing;
      - `openVideoCamera`, `pickVideos`, `pickPhotos` and `openAppSettings` → refused (false or []).
    - `PracticeEditorsBridge`: `apps` → the real bridge's (read-only, so uninstalled editors stay greyed out); everything else refused.
    - `PracticeBackgroundBridge`: writes do nothing; `notificationAccess` → granted; `requestNotificationAccess` refused; `launchActions` → an empty stream.
    - `PracticeCopyBridge`: `current` → null; everything else refused.
    - The files, links and share bridges: everything refused.
    - A refusal logs "Practice refused <method>" and returns the "nothing happened" answer. It never throws into a screen.
  - **The app** (`TakeTrayApp.build`, watching `practiceRunnerProvider`):
    - with a run, `MaterialApp.router` gets the run's `routerDelegate`, `routeInformationParser`, `routeInformationProvider` and `back`, in place of `routerConfig`;
    - `builder` becomes `LaunchActionsListener(CopyResultOpener(run == null ? child : UncontrolledProviderScope(container: run.container, child: PracticeSilentMessenger(key: run.messengerKey, child: TtCoachScope(targets: run.targets, child: Stack([child, const PracticeCoachSlot()]))))))`. `PracticeCoachSlot` is an empty `SizedBox` until Task 9;
    - `LaunchActionsListener` and `CopyResultOpener` stay on the real container (R14-2);
    - `initState` sweeps `<cache>/practice/` (R14-18) before the thumbnail prune runs.
  - **Back:** the practice shell's root page is wrapped in `PopScope(canPop: false)`. `back.onBack`:
    - when the Leave dialog is open → pops it (and `PracticeLeaving` false);
    - otherwise sets `PracticeLeaving` true and shows `showLeavePracticeDialog` on the practice root navigator: Leave → `end(skip)`, Keep going or a tap outside → `PracticeLeaving` false.
  - **Ends:**
    - `end` twice does one end;
    - `skip` from setup: the real Home, where the D-142 tip is due by the flags (Task 10);
    - `skip` from settings: the real router is still on Settings;
    - `finish`: `markHomeTipSeen()`, then the real router `go(Routes.reels)`, with no snack.
  - **Starting:**
    - the reel is created with `guideReelName` through the practice `ReelsRepository`;
    - `start` while a run is on returns false;
    - a failed copy or open leaves no folder, no container and no state, and logs the type.
- **Strings:**
  - `guideReelName` `"My first reel"`
  - `guideLeaveTitle` `"Leave the practice run?"` · `guideLeaveBody` `"The practice reel and clips will be cleared. You can replay the guide from Settings."` · `guideKeepGoing` `"Keep going"` · `guideLeave` `"Leave"`
  - `guideClosed` `"Guide closed. Replay it any time from Settings."`

- [ ] **Step 1: Characterization first.** Run `app_router_test.dart` and `app_test.dart`, and record them green. They must stay green, unchanged, after `tabShellRoute` is factored out.
- [ ] **Step 2: Write the failing tests.**
  - `practice_stand_ins_test.dart`:
    ```dart
    test('media: access full without asking; camera, pickers and settings refused and recorded', …)
    test('media: thumbnailOfUri of a sample is its poster; readableUris keeps only existing sample copies', …)
    test('editors: apps is the real bridge\'s answer; sendTo and shareWithChooser refused, nothing reaches the real bridge', …)
    test('background: writeState and clearNewClipsNotification reach nothing; requestNotificationAccess refused', …)
    test('a refusal logs the method name only and never throws', …)
    ```
  - `practice_run_test.dart` (`PracticeHarness`: the whole app over VmHarness with a temp cache folder):
    ```dart
    testApp('start: the practice Home with "My first reel" and no other reel; the real reels are not shown', …)
    testApp('the practice container has no parent: reelsRepositoryProvider reads the memory database', …)
    testApp('practice Shooting mode on: the memory database is on; the real one is unchanged; no access or notification ask', …)
    testApp('practice thumbnails are written only under the practice folder; the real cache folder is untouched', …)  // Review Focus 3
    testApp('a snack shown in practice is gone at once: no SnackBar in the tree', …)
    testApp('Back on the practice Home opens Leave and Android is told Flutter handles Back', …)   // Review Focus 1
    testApp('Back over the editor sheet opens Leave; the sheet stays', …)
    testApp('Back again closes Leave; Keep going closes it; the beat is unchanged', …)
    testApp('Leave from setup: the real Home, "Guide closed. Replay it any time from Settings."', …)
    testApp('skip from settings: the real Settings again, with the snack', …)
    testApp('finish: the real Home, no snack, homeTipSeen marked', …)
    testApp('end: the container and router are disposed after the swap frame; the practice folder is gone', …)
    testApp('end twice: one snack, one dispose', …)                                                  // Review Focus 4
    testApp('start while a run is on: false, nothing new', …)
    testApp('a sample copy that fails: start is false; no folder, no container, the real Home stays', …)
    testApp('app start sweeps a leftover practice folder', …)                                        // Review Focus 5
    testApp('a push onto the real router during the guide shows after the guide ends', …)          // R14-2
    ```
- [ ] **Step 3: Run** `cd app && ../tool/flutter test test/features/practice_guide test/router test/app_test.dart`. Expected: the new tests FAIL; the characterization tests PASS.
- [ ] **Step 4: Implement** the route factoring, the stand-ins, the scope, the router, the runner, the dialog, the `app.dart` changes and the strings; then `build_runner`.
- [ ] **Step 5: Run** the same command, then `tool/check`. Expected: PASS; `ALL CHECKS PASSED`.
- [ ] **Step 6: Mutation checks:**
  - the container given `parent: real`: `'the practice container has no parent …'` fails;
  - the thumbnail cache not overridden: `'practice thumbnails are written only …'` fails;
  - no `PopScope(canPop: false)`: `'Back on the practice Home …'` fails;
  - the container disposed before the swap frame: `'end: … disposed after the swap frame …'` fails (a use-after-dispose error);
  - `end` without the once-guard: `'end twice …'` fails.
- [ ] **Step 7: Docs and commit** `feat(practice): the practice run, its container, router and stand-ins`.
  - **D-219:** R14-1, R14-2, R14-10, R14-15, R14-18, the override table, and the stand-ins' answers.
  - D-211: "Built by D-214 to D-224" (added here, completed in Task 12).
  - `flow.md`: the practice section, "The run" (start, swap, Back, end), and "App start" (the sweep).

---

### Task 8: The lit controls on the real screens, and the two practice seams

**Model:** Sonnet. **D-220**.

**Files:**
- Modify:
  - `features/shooting_mode/views/shooting_mode_section.dart` (the card: `shootingCard`, look; `switchCoachId: shootingSwitch`)
  - `features/shell/views/app_shell.dart` (To tag item `coachId: toTagTab`)
  - `features/reels/views/reels_screen.dart` (`reelCard(id)` round each card)
  - `features/tagging/views/to_tag_screen.dart` (`startTagging`)
  - `features/tagging/views/tag_player_screen.dart` (`reelChip(id)`; `skip` on the rail's Skip; the long-press off in practice)
  - `features/tagging/views/tag_done_view.dart` (`primaryCoachId: seeReels`)
  - `features/reels/views/reel_detail_screen.dart` (`editVideo`)
  - `features/editors/views/editor_sheet.dart` (`editorList` round the rows; the practice seam; `EditorSheetOutcome.practiced`)
- Test: `shooting_mode_section_test.dart`, `app_shell_test.dart`, `reels_screen_test.dart`, `to_tag_screen_test.dart`, `tag_player_screen_test.dart`, `reel_detail_screen_test.dart`, `editor_sheet_test.dart`.

**Interfaces:**
- Consumes:
  - Task 4 (`TtCoachTarget`, `TtCoachProxy`, the three coach ids);
  - Task 5 (`PracticeTargets`);
  - Task 6 (`practiceModeProvider`, `practiceHandOffProvider`).
- Produces:
  ```dart
  // editor_sheet.dart
  enum EditorSheetOutcome { dismissed, sent, openedVn, shared, chooseInstead, practiced } // practiced: isPicked false
  ```
- **Rules:**
  - Every target's proxy is the control's own label, role and state, and its `onActivate` is the control's own callback. The reel chip's proxy reads the reel name; Skip's reads "Skip this clip".
  - **The editor list** is one `group` target. Its proxy items are the rows in order: an uninstalled row has `enabled: false`; Other app… is always enabled (R14-14). "Choose clips instead" is outside it.
  - **The editor seam (R14-5):**
    - when `practiceHandOffProvider` is non-null, a row tap pops the sheet with the pick before any send, share or VN route;
    - `showEditorSheet` then calls the hand-off, stores no `lastEditor`, arms no question, shows no snack, and returns `practiced`;
    - an uninstalled row does nothing, as today (its `onTap` is null).
  - **The long-press (R14-4):** the reel chip's `onLongPress` is null while `practiceModeProvider` is true.
  - **The real app is unchanged:** with no `TtCoachScope` every target is a `KeyedSubtree`, and every existing golden of these screens is unchanged (re-run them; none is updated).
- **Strings:** none new.

- [ ] **Step 1: Characterization first.** Run the seven screen tests and their goldens (`home_golden_test.dart`, `to_tag_golden_test.dart`, the tag player, reel page and editors goldens). Record them PASS. They stay unchanged.
- [ ] **Step 2: Write the failing tests** (each under a test `TtCoachScope` whose `TtCoachTargets` the test reads):
  ```dart
  testWidgets('shooting card: shootingCard and shootingSwitch register; the switch proxy toggles Shooting mode', …)
  testWidgets('app shell: toTagTab registers; its proxy reads "To tag" and the badge, and goes to To tag', …)
  testWidgets('reels: each card registers as guide.reelCard.<id>; three reels build (unique keys)', …)  // R14-13
  testWidgets('to tag: startTagging registers and opens the player', …)
  testWidgets('tag player: guide.reelChip.<id> per reel chip and guide.skip; three reels in the dock build', …)
  testWidgets('tag player in practice mode: a long-press on a reel chip does not start Pick several', …)
  testWidgets('tag player outside practice: the long-press still starts Pick several (characterization)', …)
  testWidgets('tag done: seeReels registers the See your reels button', …)
  testWidgets('reel page: editVideo registers on Edit video', …)
  testWidgets('editor sheet: editorList registers the rows; proxy items in row order, an uninstalled one disabled', …)
  testWidgets('editor sheet in practice: CapCut → the hand-off gets capcut; nothing sent, no lastEditor, no question, practiced', …)
  testWidgets('editor sheet in practice: VN and Other app… → their hand-offs; no route pushed, no share', …)
  testWidgets('editor sheet in practice: no editor installed → Other app… still works', …)          // R14-14
  testWidgets('editor sheet outside practice: every row behaves as before (characterization)', …)
  ```
- [ ] **Step 3: Run** `cd app && ../tool/flutter test test/features/shooting_mode test/features/shell test/features/reels test/features/tagging test/features/editors/editor_sheet_test.dart`. Expected: the new tests FAIL.
- [ ] **Step 4: Implement** the targets, the seam and `practiced`.
- [ ] **Step 5: Run** the tests and the goldens (no `--update-goldens`), then `tool/check`. Expected: PASS, with no golden changed; `ALL CHECKS PASSED`.
- [ ] **Step 6: Mutation checks:**
  - the seam after `_send`: `'… nothing sent …'` fails;
  - `onLongPress` kept in practice: `'… does not start Pick several'` fails;
  - `guide.reelChip` without the id: `'… three reels in the dock build'` fails;
  - Other app… disabled when nothing is installed: `'… Other app… still works'` fails.
- [ ] **Step 7: Docs and commit** `feat(practice): the lit controls and the practice seams on the real screens`.
  - **D-220:** R14-4, R14-5, R14-13, R14-14, and the target table.
  - `flow.md`: "Picking clips and the editor sheet" (practice), "The tag player screen" (practice long-press), and the practice section's "Lit controls".

---

### Task 9: The coach layer: the beat on screen, the nudge, step 2's clips and Skip on the bad take

**Model:** Opus. **D-221**.

**Files:**
- Create:
  - `app/lib/features/practice_guide/view_models/practice_guide_controller.dart`
  - `app/lib/features/practice_guide/views/practice_coach_layer.dart`, `practice_film_control.dart`
  - test `practice_guide_test.dart` (beat by beat, on `PracticeHarness`)
- Modify:
  - `app.dart` (`PracticeCoachSlot` becomes `PracticeCoachLayer`)
  - `tt_metrics.dart`

**Interfaces:**
- Consumes:
  - Task 4 (`TtCoachOverlay`, `TtCoachMove`);
  - Task 5 (`beatOf`, `noteOf`, `litTargetOf`, `lightOf`, `isVideoBeat`, `stepOf`);
  - Task 7 (`PracticeLeaving`, `PracticeSampleFiles` via a `practiceSampleFilesProvider` override, the router);
  - `tagSessionControllerProvider(null)`, `pendingClipsProvider`, `skippedCountProvider`, `reelClipsProvider`, `shootingModeControllerProvider`, `popupRouteTrackerProvider`.
- Produces:
  ```dart
  // practice_guide_controller.dart (in the practice container)
  @immutable
  class PracticeGuideState { final bool filming; final int nudges; final Map<int, PracticeSample> samples; }

  @Riverpod(keepAlive: true)
  class PracticeGuideController extends _$PracticeGuideController {
    /// Step 2: lands the 5 samples (addCheckedClips, picker source, file:// URIs,
    /// dateTaken = tap time + k s), one every 450 ms after 300 ms, or all at
    /// once at reduced motion; filming stays true 1.6 s after the fifth. A
    /// second call while filming or after 5 does nothing.
    Future<void> addSamples({required bool reducedMotion});
    void nudge();
    bool isBad(int clipId);
  }

  /// The facts, from the practice container's streams and the router.
  @riverpod
  PracticeFacts practiceFacts(Ref ref);
  @riverpod
  PracticeBeat practiceBeat(Ref ref);

  class PracticeCoachLayer extends ConsumerWidget { const new({super.key}); }
  class PracticeFilmControl extends ConsumerWidget { const new({super.key}); }  // the button, then the slots
  ```
- **Rules:**
  - **Facts:**
    - `path` comes from the practice router's `routerDelegate.currentConfiguration.uri.path`, through a listener;
    - `sheetOpen` is the practice `PopupRouteTracker.isOpen`;
    - `tag` is watched only while `path == Routes.tagPlayer`: `currentIsBad` is `isBad(session[index])`, and `done` comes from the session;
    - `recorded` is the size of `samples`;
    - `kept` is the practice reel's clip count, and `skipped` is `skippedCountProvider`.
  - **The layer** shows `TtCoachOverlay` with:
    - `litId: litTargetOf(beat)`;
    - `light: lightOf(beat)`;
    - `scrimOpacity`: `coachScrimVideo` for video beats, else light 0.62 or dark 0.70;
    - `move`: `glide` when the path is unchanged, `pop` when it changed;
    - `video: isVideoBeat(beat)`;
    - `visible`: `!leaving && beat is not send or done`;
    - `onBlockedTap: nudge`;
    - `note`: a `TtCoachNote` with `stepLabel: guideStep(stepOf)`, `semanticsLabel: guideNoteSemantics(stepOf)`, `noteOf`'s title and body, `onSkip: practiceExit(skip)`, and `control: PracticeFilmControl()` on `film`.
  - **The film control:**
    - before the tap: **Add 5 sample clips** in a `TtCoachGlow`, filled, 40 dp tall, `videocam` plus labelLarge, key `guide.addSamples`;
    - while filming: five 40 × 53 dp slots, radius 8, dashed 1.5 dp outlines; a landed slot shows its poster and pops over `short4`;
    - the slots are excluded from semantics; the body's live line says the count.
  - **Bad take (the handoff):** on the bad clip the lit control is Skip, and the dock's chips are under the dim, so a tap on the reel only nudges. The clip itself carries the look; the app adds no effect.
  - **Order of TalkBack:** note → lit control → Skip guide, from Task 4.
- **Metrics:**
  ```dart
  // guide.js:486: setTimeout(land, 450); :490: quick ? 0 : 300; :487: 1600
  static const double practiceLandMillis = 450, practiceFirstLandMillis = 300, practiceFilmedHoldMillis = 1600;
  // practice-guide.md: "a filled button (40 dp, videocam + labelLarge)"; guide.css: .gd-film { margin-top: 10px }
  static const double practiceFilmButtonHeight = 40, practiceFilmGap = 10;
  // practice-guide.md: "five 40 × 53 dp slots (radius 8, dashed outlines)"; guide.css: .gd-slots { gap: 6px }; i { outline: 1.5px dashed … 25%; background … 10% }
  static const double practiceSlotWidth = 40, practiceSlotHeight = 53, practiceSlotRadius = 8, practiceSlotGap = 6,
      practiceSlotDash = 1.5, practiceSlotOutlineOpacity = 0.25, practiceSlotFillOpacity = 0.10;
  // guide.css: .fs2 .gd-slots i { width: 32px }
  static const double practiceSlotWidthLarge = 32;
  ```

- [ ] **Step 1: Write the failing tests** (`practice_guide_test.dart`, each on `PracticeHarness` started from setup):
  ```dart
  testApp('step 1: the switch is lit, 62 % dim; the note "Going out to film? …", Step 1 of 7', …)
  testApp('only the lit control acts: a tap on New reel, a card, To tag or Settings changes nothing and nudges', …)
  testApp('step 2: the card is lit with no ring; a tap on it nudges; Add 5 sample clips glows in the note', …)
  testApp('Add 5 sample clips: one clip every 450 ms, "Adding clips… 3 of 5", the badge counts up behind the dim, the card shows the newest clip', …)
  testApp('then "Done: 5 clips filmed."; 1.6 s later step 3 by itself', …)
  testApp('Add 5 sample clips twice: 5 clips', …)                                         // Review Focus 4
  testApp('reduced motion: all 5 land at once, in sample order', …)
  testApp('step 3: off; step 4: To tag tab (badge 5), then Start tagging', …)
  testApp('step 5: clip 1 lit reel chip, 38 % dim, "Watch the clip…"; a tap tags it', …)
  testApp('a double tap on the reel chip tags one clip', …)                               // Review Focus 4
  testApp('the bad take: Skip lit; a tap on the reel nudges and tags nothing; Skip moves it to Skipped', …)
  testApp('the bad take is found by its flag: with the list reordered, Skip still comes on bad_take', …)
  testApp('clip 4: "Good. Back to one tap per clip."; clip 5: "One tap per clip."', …)
  testApp('All done: "4 in My first reel, 1 skipped. …"; See your reels lit', …)
  testApp('step 6: the reel card, then Edit video ("…4 clips you kept…"), then the editor list lit as a group', …)
  testApp('every installed editor opens its own hand-off; an uninstalled one and Choose clips instead do nothing', …)
  testApp('a pause and resume mid-guide keeps the beat and the clip', …)                   // Review Focus 2
  testApp('no snack in the whole run', …)
  testApp('TalkBack: on each beat the semantics order is note, lit control, Skip guide; one announcement per beat', …)
  testApp('2x text at 360: on every beat the note does not overlap the hole and Skip guide is reachable', …)
  testApp('Skip guide on any note ends the run (practiceExit(skip) once)', …)
  ```
- [ ] **Step 2: Run** `cd app && ../tool/flutter test test/features/practice_guide/practice_guide_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement** the controller, the facts and the beat providers, the layer and the film control; replace the slot in `app.dart`; run `build_runner`.
- [ ] **Step 4: Run** the tests, then `tool/check`. Expected: PASS; `ALL CHECKS PASSED`.
- [ ] **Step 5: Mutation checks:**
  - `isBad` by index 2 instead of the flag: `'… found by its flag …'` fails;
  - no filming guard: `'Add 5 sample clips twice: 5 clips'` fails;
  - the scrim not 38 % on the player: `'step 5: … 38 % dim …'` fails;
  - `move` always `glide`: the pop assertion in `'step 3: off; step 4: …'` fails;
  - the tag watched on every path: `'a pause and resume …'` fails (the session is rebuilt and the clip moves).
- [ ] **Step 6: Docs and commit** `feat(practice): the coach layer, step 2's sample clips and the bad take`.
  - **D-221:** the facts, the layer, the film control, the timings and R14-19.
  - `flow.md`: the practice section, "The coach layer".

---

### Task 10: The start card, Settings › Replay the guide, and `practiceGuideOffered`

**Model:** Sonnet. **D-222** (amends D-135 and D-142).

**Files:**
- Create:
  - `app/lib/features/practice_guide/views/practice_start_sheet.dart`, `practice_start_host.dart`
  - tests `practice_start_test.dart`, `practice_start_golden_test.dart`
- Modify:
  - `data/repositories/phone_state_repository.dart`, `features/onboarding/view_models/onboarding_controller.dart`, `router/onboarding_redirect.dart` (its default flags)
  - `features/shooting_mode/views/shooting_mode_section.dart` (the tip rule), `features/reels/views/reels_screen.dart` (the host)
  - `features/settings/views/settings_rows/help_group.dart`
  - `app/test/support/fixed_onboarding.dart`, `app_en.arb`, `tt_metrics.dart`
- Test: `phone_state_repository_test.dart`, `onboarding_controller_test.dart`, `shooting_mode_section_test.dart`, `settings_screen_test.dart`, `backup_service_test.dart` (the key is never exported).

**Interfaces:**
- Consumes: Task 6 (`PracticeLoop(mini: true)`), Task 7 (`practiceRunnerProvider.notifier.start(PracticeFrom)`).
- Produces:
  ```dart
  // PhoneStateRepository
  static const practiceGuideOfferedKey = 'practiceGuideOffered';
  Future<bool> practiceGuideOffered();
  Future<void> markPracticeGuideOffered();
  // OnboardingFlags gains `required this.practiceGuideOffered`; OnboardingController gains
  Future<void> markPracticeGuideOffered();
  bool get startCardDue;   // done && !homeTipSeen && !practiceGuideOffered (R14-3)
  bool get homeTipDue;     // done && !homeTipSeen && practiceGuideOffered

  /// The start card: true for Start, false for Skip, null for a swipe, Back or a tap outside.
  Future<bool?> showPracticeStartSheet(BuildContext context);
  /// On Reels: shows the card once when startCardDue, Reels in front and no popup open.
  class PracticeStartHost extends ConsumerStatefulWidget { const new({super.key}); }
  ```
- **Rules:**
  - **The card** (hub 46): a standard `showTtSheet` (surfaceContainerLow, 28 dp top radius), padding 12 / 24 / 20, gap 10.
    - The mini loop (hidden at text ≥ 1.5), the title (headlineSmall), the body (bodyLarge);
    - **Start** (filled, large, full width) and **Skip** (text, full width), pinned at the bottom of the sheet at large text;
    - the footnote (bodySmall, hidden at text ≥ 1.5).
  - **Answers:**
    - Start → `markPracticeGuideOffered`, then `start(PracticeFrom.setup)`;
    - Skip, a swipe, Back or a tap outside → `markPracticeGuideOffered` only, so the D-142 tip shows;
    - a kill while the card is open marks nothing, and the card shows again at the next Home.
  - `PracticeStartHost` follows `StillShootingPromptHost`'s "in front" checks (tickers on, its route current, no popup).
  - **The tip:** `ShootingModeSection` uses `homeTipDue` for `tipDue`.
  - **Settings › Help:** the first row, `school` icon, `settingsReplayGuide` over `settingsReplayGuideSub`, chevron. A tap goes through `OpenOnce` to `start(PracticeFrom.settings)`.
  - `practiceGuideOffered` is phone state, never in a backup's `exportedKeys`. An import keeps it.
- **Strings:**
  - `guideStartTitle` `"Take a 2-minute practice run?"` · `guideStartBody` `"Film, tag and send to your editor, with 5 sample clips. Your own videos and reels aren't touched."` · `guideStart` `"Start"` · `guideSkip` `"Skip"` · `guideStartFoot` `"You can replay it any time from Settings."`
  - `settingsReplayGuide` `"Replay the guide"` · `settingsReplayGuideSub` `"A 2-minute practice run with sample clips"`
- **Metrics:**
  ```dart
  // guide.css: .gd-start .sh-body { padding: 12px 24px 20px; gap: 10px }
  static const double practiceStartPadTop = 12, practiceStartPadSide = 24, practiceStartPadBottom = 20, practiceStartGap = 10;
  // guide.css: .gd-start .gd-acts { gap: 4px; margin-top: 10px }; .gd-loop { margin: 4px 0 8px }
  static const double practiceStartActionsGap = 4, practiceStartActionsTop = 10, practiceStartLoopTop = 4, practiceStartLoopBottom = 8;
  ```

- [ ] **Step 1: Write the failing tests:**
  ```dart
  // phone_state_repository_test.dart / onboarding_controller_test.dart
  test('practiceGuideOffered: false until marked; unreadable counts as false; not in exportedKeys', …)
  test('startCardDue and homeTipDue for every combination of done, homeTipSeen and offered', …)  // 8 rows
  // practice_start_test.dart
  testApp('setup ends: Home shows the start card, not the tip', …)
  testApp('Start: offered marked, the guide starts at step 1', …)
  testApp('Skip: offered marked, the card closes, the tip shows', …)
  testApp('a swipe down or a tap outside: as Skip', …)
  testApp('the card shows again after a kill while it was open', …)                    // Review Focus 5
  testApp('someone who dismissed the tip before this phase never sees the card', …)       // R14-3
  testApp('the card never opens over a sheet or a dialog; it waits', …)
  testApp('at 2x: the loop and footnote are hidden; Start and Skip are visible and pinned', …)
  testApp('Settings › Help › Replay the guide: starts at step 1; Skip guide returns to Settings', …)
  testApp('Replay twice fast: one run', …)
  ```
  - Goldens: `practice_start_{light,dark}`, `practice_start_2x_{light,dark}`, `settings_replay_{light,dark}` (the Help group), `home_tip_after_skip_light`.
- [ ] **Step 2: Run** `cd app && ../tool/flutter test test/features/practice_guide/practice_start_test.dart test/data/repositories test/features/onboarding test/features/settings test/features/shooting_mode`. Expected: FAIL.
- [ ] **Step 3: Implement** the flag, the controller, the redirect defaults, the sheet, the host, the tip rule, the Settings row and the strings; then `build_runner`.
- [ ] **Step 4: Run** the tests, the goldens with `--update-goldens` (look at each), then `tool/check`. Expected: PASS; `ALL CHECKS PASSED`.
- [ ] **Step 5: Mutation checks:**
  - `startCardDue` without `!homeTipSeen`: `'someone who dismissed the tip …'` fails;
  - the flag marked when the card shows: `'the card shows again after a kill …'` fails;
  - the tip rule left as before: `'setup ends: … not the tip'` fails.
- [ ] **Step 6: Docs and commit** `feat(practice): the start card, Replay the guide and the offer flag`.
  - **D-222:** R14-3, the card, the row.
  - D-135 and D-142: "Amended by D-222".
  - `flow.md`: "Onboarding flags" (the fourth flag) and the practice section's "Start and replay".

---

### Task 11: The whole guide: isolation, the full run, and the goldens of 46–53

**Model:** Opus. **D-223**.

**Files:**
- Create:
  - `app/test/features/practice_guide/practice_isolation_test.dart`
  - `app/test/features/practice_guide/practice_golden_test.dart`
- Modify: `practice_support.dart` (a file-backed real database in a temp folder).

**Interfaces:**
- Consumes: everything above.
- Produces:
  ```dart
  // practice_support.dart
  /// The whole app over a real AppDatabase(NativeDatabase(File)) in a temp
  /// folder, seeded with 3 reels, 12 clips (2 in To tag, 1 skipped), an edit
  /// session, references and real Shooting mode on.
  Future<PracticeHarness> PracticeHarness.withRealData(WidgetTester tester);
  Future<Uint8List> realDatabaseBytes();            // the file's bytes
  Future<Map<String, List<Map<String, Object?>>>> realDump();   // every table, ordered by rowid
  /// Taps through all 14 beats with the lit controls' finders, picking [editor].
  Future<void> runWholeGuide(WidgetTester tester, {EditorPick editor = EditorPick.capcut});
  ```
- **Rules:**
  - "Byte-identical" means the database file's bytes are equal, and every table's dump is equal, between the moment before Start and the moment after Finish has settled.
  - All of these hold across the run:
    - the real fakes record nothing new: `RecordingBridge` (no camera, no pick), `FakeEditorsBridge` (no `sendTo`, no `shareWithChooser`), `FakeBackgroundBridge` (no `writeState`, no notification), `FakeCopyBridge` (only `current`);
    - every stand-in's `refused` list is empty after a normal run;
    - the real thumbnail cache folder's listing is equal;
    - `<cache>/practice/` is gone.

- [ ] **Step 1: Write the failing tests:**
  - `practice_isolation_test.dart`:
    ```dart
    testApp('the whole guide over real data: the database file is byte-identical, every table equal', …)
    testApp('nothing to MediaStore, no notification, no editor intent, no copy, no backup during the run', …)
    testApp('every stand-in refused nothing in a normal run', …)
    testApp('Leave at step 5 over real data: byte-identical; practice folder gone', …)
    testApp('real Shooting mode stays on and real To tag keeps its 2 clips; the guide never shows them', …)
    testApp('a copy result arriving mid-guide waits on the real router and shows after the guide ends', …)  // Review Focus 2
    for (final e in EditorPick.values) testApp('the whole guide picking ${e.name}: byte-identical', …)
    ```
  - `practice_golden_test.dart` (macOS; R14-16). The hub's states, each `_light` and `_dark` at 360 × 800:
    - 46: Task 10's goldens (`practice_start_*`, `settings_replay_*`, `home_tip_after_skip_light`);
    - 47: `on`, `leave`; `on_2x`; `on_still` (reduced motion);
    - 48: `film`, `adding` (3 of 5), `filmed`; `film_2x`; `film_still`;
    - 49: `off`; `off_2x`;
    - 50: `tab`, `start`; `start_2x`;
    - 51: `first`, `next`, `skip`, `after`, `done`; `skip_2x`;
    - 52: `reel`, `edit`, `editor`, `nocap` (CapCut greyed out); the send pages are Task 6's;
    - 53: `after` (the real Home after Finish); the done page is Task 6's.
- [ ] **Step 2: Run** `cd app && ../tool/flutter test test/features/practice_guide/practice_isolation_test.dart`. Expected: PASS where earlier tasks hold; any FAIL is a leak. Fix it in the owning task's code here, with its own red test first.
- [ ] **Step 3: Make the goldens** with `--update-goldens`. Look at each against hub screens 46–53 (the dim, the hole on the right control, the ring, the note's side and arrow, nothing clipped at 2×).
- [ ] **Step 4: Run** `tool/check`. Expected: `ALL CHECKS PASSED`.
- [ ] **Step 5: Mutation checks** (each a one-line break, killed here):
  - `appDatabaseProvider` not overridden: `'… byte-identical …'` fails;
  - `PracticeEditorsBridge.sendTo` delegating to the real bridge, together with the seam removed: `'… no editor intent …'` fails;
  - `PracticeShootingModeController` calling the real `setOn`: `'… real Shooting mode stays on …'` fails.
- [ ] **Step 6: Docs and commit** `test(practice): isolation over real data, the whole run, and the hub goldens`.
  - **D-223:** what "byte-identical" checks, R14-16, the golden list.
  - `flow.md`: the practice section, "Proving isolation".

---

### Task 12: Patrol: the guide and D-212's flows (no device)

**Model:** Sonnet. **D-224** (amends D-197's and D-209's flow lists).

**Files:**
- Create: `app/patrol_test/practice_guide_test.dart`, `app/patrol_test/support/practice_finders.dart`.
- Modify:
  - `app/patrol_test/support/lifecycle.dart` (`simulateEditorRoundTrip`)
  - `app/patrol_test/editors_test.dart`, `app/patrol_test/photos_test.dart` (the Ready question under D-212)
  - `docs/dev-setup.md`, `docs/flow.md` ("On-device test (Patrol)")
- Check only: the other Patrol files compile (`analyze`).

**Interfaces:**
- Produces:
  ```dart
  // lifecycle.dart
  /// Sends inactive, hidden, paused through the lifecycle channel within
  /// [after] (< 2 s), waits [away], then hidden, inactive, resumed: as Android
  /// does when an editor takes the front and the person comes back.
  Future<void> simulateEditorRoundTrip(PatrolIntegrationTester $, {Duration after = const Duration(milliseconds: 300), Duration away = const Duration(seconds: 2)});
  // practice_finders.dart: finders by PracticeTargets keys, and waitForBeat($, PracticeBeat).
  ```
- **The flows** (`practice_guide_test.dart`). Each uses `pm clear` state and tears down on failure:
  1. `'From setup to Finish'`:
     - the onboarding steps (Manual mode, as `onboarding_test` does), then the start card, then Start;
     - every beat by its lit finder (switch, Add 5 sample clips, switch, To tag, Start tagging, the reel chip ×2, Skip, the reel chip ×2, See your reels, the reel card, Edit video, the first installed editor, Next, Finish);
     - then the real Home with no tip and no snack, and the real database unchanged (`ReelsRepository` counts before and after);
     - no file added to `Movies/TakeTray Test/` or `Pictures/TakeTray Test/`, and no intent recorded (`takeRecordedIntents()` empty).
  2. `'Replay from Settings, Back, Keep going, then Skip guide'`: Leave opens on Back; Keep going keeps the beat; Skip guide returns to Settings with "Guide closed. Replay it any time from Settings."
  3. `'Every installed editor opens its hand-off'`:
     - the phone's own `apps` answer decides which rows are enabled;
     - each enabled row is checked in its own replay, and a greyed-out row does nothing (R14-17).
  4. `editors_test.dart` and `photos_test.dart`:
     - the CapCut and Edits sends now assert **no** Ready question within 3 s with the recorder on (the editor never came to the front);
     - then, on a second send, `simulateEditorRoundTrip` brings the question on the reel page;
     - the Published question flow keeps its 900 ms;
     - the photos split flow asserts that the copy screen opens on the simulated return, and that the question comes after it closes (R14-7).
- **Safety:** positive waits before every absent check, tear-downs that run on failure, only the test folders, and raw taps without settling while the halo runs.

- [ ] **Step 1: Write** the support, the flows and the edits.
- [ ] **Step 2: Run** `cd app && ../tool/flutter analyze patrol_test` and `../tool/patrol build android`. Expected: no issues; the build succeeds. **Do not run on a device.** Delete the build output afterwards (disk).
- [ ] **Step 3: Docs and commit** `test(patrol): the practice guide and the Ready question on return`.
  - **D-224:** the three flows, R14-17, why the round trip is simulated.
  - D-211: "Built by D-214 to D-224" completed.
  - `dev-setup.md`: `tool/patrol test -d RZCY80PHWCZ -t patrol_test/practice_guide_test.dart`.

---

### Task 13: Docs: the learning guide, README, later.md and the Phase 14 check

**Model:** Sonnet. No new decision. The step review may be skipped (docs only).

**Files:**
- Create: `docs/learn/phase-14-practice-guide.md`.
- Modify: `README.md`, `docs/later.md`, `docs/dev-setup.md` (a new "Phase 14 check"), `docs/flow.md` (consistency pass only).

- [ ] **Step 1: The learning guide,** in the style of `docs/learn/phase-12b-edit-flow-calm-home.md`:
  - How to read;
  - one section per task;
  - "A question that waits for you to come back" (lifecycle and the copy screens);
  - "Two containers, one app" (why a child scope would leak, R14-1);
  - "Running real screens on fake data" (the router swap, the stand-ins);
  - "A spotlight that follows a widget" (the hole, hit testing, semantics);
  - "Deriving the step from the state";
  - "Proving nothing leaked" (the byte-identical test);
  - a closing summary.
- [ ] **Step 2: README:**
  - a new row `| 14 | First-run practice guide, and Ready to edit asked on the return | Built, phone check pending |`, and "**Next: Phase 11**" moves to this row;
  - a "Phase 14: Practice guide" section with one plain line per task (the readme-progress rule), "Phone tests: pending (Task 14)", and the learning guide's link.
- [ ] **Step 3: `later.md`:**
  - "Next: the first-run practice guide" and "Fix: Mark as Ready to edit? steals a tap" move to a "Built in Phase 14" note;
  - a "Phase 14" section:
    - R14-2's waiting pushes (a notification tap during the guide);
    - R14-15 (keep practice unlocked when Phase 11 adds the gate);
    - the snackbar alternative of D-212 if the dialog still feels pushy;
    - the parked Minors that are not fixed in the batch.
- [ ] **Step 4: `dev-setup.md` "Phase 14 check":** Task 14 Step 4's hand checks, numbered, each with what to look at and what passes.
- [ ] **Step 5:** Run `tool/check`. Expected: `ALL CHECKS PASSED`.
- [ ] **Step 6: Commit** `docs: Phase 14 learning guide, README, later.md and the phone check`.

---

### After Task 13 (controller)

1. The Minors batch (Sonnet), one commit, recorded as **D-225** if it changes behaviour.
2. The whole-phase review (Opus) with the handoff, D-211, D-212, this plan and D-213 to D-224 in hand. Then one fix wave (Sonnet), and the re-review (the same Opus reviewer, resumed).
3. `cd app && ../tool/check_release_permissions`: it ends `RELEASE PERMISSIONS OK`, with the list unchanged from 78c2d80. A new permission is a Critical finding.
4. Push `phase-14-practice-guide` with `git -c credential.helper= -c credential.helper='!gh auth git-credential' push`. Never force-push.
5. Run the "update goldens" workflow on the branch for the package CI goldens (`coach_note`, `coach_overlay`), then `tool/pull_ci_goldens`. Look at them, commit, push, and wait for CI to go green on the branch.

---

### Task 14: The S24: Patrol, then the owner's hand checks

**Model:** Sonnet (controller with the owner). Results go into D-213 (D-212 on the phone), D-219 (Back, isolation), D-221 (motion), D-224 and the README.

**Safety (repeat before each command):**
- `-s RZCY80PHWCZ`, `app.taketray.dev` only;
- logcat `--pid=` only, no screenshots;
- no reading of shared storage or other apps;
- Patrol only in the test folders and TakeTray Dev's own.

- [ ] **Step 1: Patrol, each file once.** Run `tool/patrol test -d RZCY80PHWCZ -t patrol_test/<file>.dart` for:
  - `practice_guide_test.dart` first, then `editors_test.dart`, `photos_test.dart` and `onboarding_test.dart`;
  - then `reels_test.dart`, `tagging_test.dart`, `settings_test.dart`, `app_shell_test.dart`, `add_videos_test.dart`, `references_test.dart`, `background_test.dart`, `media_access_test.dart`, `media_scan_test.dart` and `database_test.dart`.

  (`share_test.dart` stays skipped, D-169.)
- [ ] **Step 2: After every Patrol run**, from the repo root:
  ```
  (cd app && ../tool/flutter build apk --debug)
  tool/adb -s RZCY80PHWCZ install -r app/build/app/outputs/flutter-apk/app-debug.apk
  tool/adb -s RZCY80PHWCZ shell pm clear app.taketray.dev
  ```
  A failure is reported to the owner with its step. A test fault is fixed (and reviewed) before the next round; an app fault goes back to its task.
- [ ] **Step 3: Install for the hand checks.**
  - Build and `install -r` this branch, then pm clear for the setup checks.
  - For check 12, the owner keeps a TakeTray Dev with real reels: a second install without pm clear, after making 2 reels with clips.
- [ ] **Step 4: The hand checks** (owner, TakeTray Dev, light and dark). Write the verdict per number.
  1. **Start card:**
     - after setup, Home shows "Take a 2-minute practice run?" with the loop;
     - Skip shows the "Going out to shoot?" tip;
     - force-stop with the card open, reopen: the card is back.
  2. **The glow at 120 Hz:** the halo breathes calmly, the hole glides between controls on one screen and pops after a screen change, and nothing stutters.
  3. **Only the glow works:** taps elsewhere nudge the note, with no haptic. The reel chip's long-press does nothing.
  4. **Step 2:** the clips land one by one on the card; the To tag badge counts behind the dim; step 3 follows by itself.
  5. **The sample clips play** in the tag player (smooth, no sound). The bad take reads as an accidental pocket shot, and Skip is lit on it.
  6. **Step 6:** every installed editor opens its own hand-off page with the right words. Optional, if the owner uninstalls CapCut: its row is greyed out and the rest work (R14-17).
  7. **Back:**
     - on the practice Home, on the tag player and over the editor sheet, Back (button and gesture) asks "Leave the practice run?";
     - Back again closes it;
     - the app never closes.
  8. **Finish:** the real Home, no tip, no snack, and the person's reels as they were.
  9. **Replay from Settings, then Skip guide:** back on Settings with "Guide closed. Replay it any time from Settings."
  10. **TalkBack:**
      - each beat reads the note first ("Practice guide, step 1 of 7. …") and then lands on the lit control;
      - a double-tap on the control works;
      - Skip guide comes last;
      - nothing dimmed is reachable.
  11. **Font size max and Remove animations:**
      - the note never covers the lit control, and it scrolls if it must;
      - the start card's Start and Skip and the pages' Next and Finish stay visible;
      - with Remove animations: a still ring, no glide, and the clips land at once.
  12. **Isolation on a phone with real data:**
      - before: note the reel count, a reel's clip count and To tag's count, and turn real Shooting mode on;
      - run the whole guide;
      - after: the counts are equal, Shooting mode is still on, the gallery has no new video, and Settings › storage shows no new copies.
  13. **A kill mid-guide:** swipe TakeTray away at step 5, then reopen. The real Home shows; the guide is not resumed; Replay works.
  14. **D-212, Ready to edit:**
      - send to CapCut from a Collecting reel and come back: the question shows on the reel page;
      - send, then come back before CapCut appears (or cancel CapCut's start): no question if CapCut never came to the front within 2 s;
      - send, return and tap to another reel at once: no question.
  15. **D-212 with photos (D-207):** send a reel with videos and photos to CapCut and come back. The copy screen opens first, with no question over it. "Ready to add in CapCut" then Done brings the question on the reel page.
  16. **Published:** Done editing; the question comes 0.9 s later on the page. If a menu is opened at once, it never comes.
  17. **Release permissions:** `cd app && ../tool/check_release_permissions` ends `RELEASE PERMISSIONS OK`, with the list unchanged.
- [ ] **Step 5: Record** the results:
  - README Phase 14: "Phone tests …", with the run counts and any fault found and fixed;
  - `dev-setup.md`: the verdicts;
  - the D-numbers named above.

  Commit `docs: Phase 14 phone results`, push, and open (or update) the PR when CI is green: base `phase-13-photos` while its PR is open (R14-20). It merges only on the owner's go.
