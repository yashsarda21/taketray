# Parked work

Items that reviews found and parked for a later phase. When a phase is planned, read its section and put each item into a task (or say in the plan why it is dropped). Delete an item once it is done.

Sources: the Phase 1 task reviews and its final whole-branch review (2026-10-26), the Phase 2 task reviews and its final whole-branch review (2026-10-27), and the Phase 3 learning guide (2026-10-29).

## Next: the full-screen tag player (owner, 2026-11-24)

- **Build D-171.**
  - **Spec:** `design/handoff/tag-player-full-screen.md`.
  - **Reference:** hub screen 12 (its last state is the old design).
  - **Covers:** the full-screen stage (cover or contain, never blurred), the top and bottom scrims, the reel dock and the All reels sheet, `TtRailButton`, vertical swipes and slides, the large-text rules, and the goldens and widget tests listed in the handoff.
  - **Logic:** the session logic (D-96) does not change.

## Next: free week and subscription (owner, 2026-11-22)

- **Build D-170.**
  - **Spec:** `design/handoff/subscription.md`.
  - **Reference:** hub screens 41–45 and the prototype flow "Free week and subscription".
  - **Includes:**
    - Play Console products;
    - the `in_app_purchase` setup;
    - the entitlement state machine, with the clock and offline rules;
    - the read-only gate on the listed actions;
    - the five screens;
    - the reminder notification;
    - the Settings group;
    - the merged-manifest INTERNET check;
    - wording updates (README, Play listing, website, privacy policy).

## Next: sending clips to an editor in fewer taps (owner, 2026-11-25)

- **Build D-185.**
  - **Spec:** `design/handoff/edit-flow.md`.
  - **Reference:** hub screens 8 (choosing states), 19 (editor sheet) and 18 (add mode only).
  - **Covers:**
    - Edit video straight to the editor sheet with every clip, and Choose clips instead;
    - `TtSelectionDock` with Edit {n} clips;
    - Select all / Clear in the top bar, with the ⋮ removed;
    - the last-used editor first;
    - the picking screen kept for add mode only.
  - Independent of Phase 12's player work (no shared files).

## Next: the calm Home (owner, 2026-11-25)

- **Build D-186 and D-187 together.**
  - **Spec:** `design/handoff/home-calm-grid.md`.
  - **Reference:** hub screen 6 (its last state is the previous Home).
  - **Covers:**
    - the compact Shooting mode card (no strip, no separate To tag banner);
    - "+ New" in the header instead of the FAB;
    - quiet tabs;
    - the calm reel card (no overlays, no reference badge button);
    - the scroll and press motion;
    - goldens and widget tests.
  - **Phase 12:** its glass work (`TtGlassFill`) on `phase-12-ui-refresh` touches `TtShootingModeCard` and `TtReelCard`, so build this on top of Phase 12.

## Phase 4

- The reel page (D-87) verifies its clips when it opens, not when the app returns to the front while it stays open (To tag does both, D-75). Add the resume check to `ReelDetailController` if the owner wants it.

## Phase 10 (onboarding and settings)

- **A device with a wrong clock puts its clips on the wrong day** (owner's call, D-111: no date fix in Phase 7). Revisit when it bites: a batch date shift on Add, stored as TakeTray's date only, never the file's.
- **Two TakeTray notifications at once are grouped, and Still shooting? is folded even alone (product note, no change now).** When Still shooting? and the new-clips notification are both in the shade, the phone (seen on the S24, 2026-11-06) groups them and folds the older one away; the user expands the group to reach "Turn off". The S24 also showed Still shooting? collapsed when it was the app's only notification: its text showed and its buttons did not, until it was expanded (final review M-3). The body tap to Reels, where the dialog asks, always works. That is standard Android behaviour, so TakeTray does nothing about it. The Patrol flow for "Turn off" avoids it by tapping while Still shooting? is the app's only notification (D-109). Revisit only if the owner finds the folded Still shooting? question easy to miss (for example with a notification group key of our own, or a longer gap between the two).

- **Watched folders: an empty folder and a gone one read the same (Phase 10B Task 6, D-149).** Both say "No videos found here", because the phone's folder list names only folders that hold videos. Telling them apart needs an empty-folder probe (a directory check the bridge does not have). Do it if the S24 or a user shows it matters.
- **A VN copy started in the milliseconds of an import (Phase 10B final review M-3).** `BackupActions.importJson` reads the saved copy plan again inside its job on the media work queue and refuses while one is saved, but `EditSessionService._start` (the first step of a VN copy, before a plan is saved) is not on `MediaWorkQueue`, so a copy started in the moments the import's transaction runs could write its rows into data the import then replaces. The window is milliseconds and needs a tap on a reel's editor row at the same moment as the import's last step. Put `_start` on the queue if it ever shows.
- **Orphan copy folders from an earlier import do not trigger the import's copies sentence (Phase 10B final review M-5).** "VN copies already on this phone stay there" is shown from `BackupActions.hasCopies`, which reads the `edit_copies` rows. After an import the rows are gone, so a second import shows no sentence for the copy folders still on the phone from before the first. The VN copies screen still lists and deletes them. Make `hasCopies` also look for the folders (a `Movies/TakeTray/` listing through the bridge) if a user is surprised.
- `.ib.tonal` icon button.
- `TtListRow` disabled variant.
- The disabled-on `TtSwitch` tick is at full opacity.
- **A picked clip and its folder twin** (D-115, D-57). After full access comes back, a video added through the photo picker and the same video added from its folder are two clips (the address and the MediaStore number are different identities; the fingerprint is not one). The scan can make a twin too, with no second action by the user: Shooting mode on, access drops to limited, a camera video is picked into To tag, full access returns, and the next scan adds the same video past the baseline as a MediaStore clip (final review M-3). Both are undoable and removable. If it bites, offer to merge the two when a folder add finds a picked clip with the same fingerprint, asking the user first; never merge silently.

## Phase 11 (polish and release)

- **ShareActivity's library uri points at a file that no longer declares `shareMain`** (Phase 9B release fix review, D-163 item 12). `ShareActivity.getDartEntrypointLibraryUri()` returns `package:taketray/share_main.dart`, which now holds `runShareScreen`; `shareMain` is declared in `main.dart`. Flutter 3.47.7 drops the uri (FlutterEngineGroup looks the name up in the root library), so nothing breaks today; a Flutter that honours the uri would fail with "Could not resolve main entrypoint function". Fix: point the uri at `package:taketray/main.dart` (and `ShareActivityTest`), then prove a release share on the phone. Also update two stale comments that still say `main.dart` re-exports `shareMain`: `ShareActivity.kt` line 28 and `app/patrol_test/share_test.dart` line 90. Check after every Flutter upgrade that a release share still opens the sheet.

- **A backup save that fails while writing leaves its document behind** (D-147). `saveDocument` creates the document first, then writes it; a write that fails (the storage full, the provider gone) answers an error, and the user sees "Couldn't save the backup.", but the empty or partial file stays where they chose to save it. Importing it later is refused as not a TakeTray backup, so no data is at risk. Fix idea: on a failed write, `DocumentsContract.deleteDocument` the new document, best effort.
- **Name an SD card and a USB drive apart in Add videos** (D-114). A volume's name cannot tell them apart, so every volume but the phone's is "Other storage" (numbered when there are two). Android's `StorageVolume.getDescription` would give "SD card" or the drive's name, for one more bridge call. Only seen when two folders with one name are on two storages.
- **Add videos' grid pages by offset** (D-114). A video deleted from the folder between two page reads can be skipped until the next resume (a new one is kept once, not twice). Keyset paging (after the last date and id shown) would close it, for a new bridge call. Rare: the folder must change while the user scrolls it.

- **A shade Turn off is lost when listing the volumes fails** (Phase 6 final re-review M-7). `ShadeActionReceiver` names every mounted volume for the tap; if that MediaStore call throws, the Turn off is dropped silently: Shooting mode stays on and the Still shooting? notification is gone. No clip is lost (the session continues). Fix idea: record the tap with no generations and let the capped end treat every volume as "at the tap", or keep the notification so the user can tap again.
- **A clip trashed in a gallery and restored does not come back (M-6).** The queries leave out `IS_TRASHED` rows, so the verifier takes a trashed video for gone and removes an inbox-only clip. Restoring it does not give the row a newer generation, so the scan never adds it again. A clip in a reel recovers (the next verify un-flags it). Moved here from Phase 6 (D-108): rare, and the Phase 6 job only counts and never scans, so the background work does not make it more likely.
- **Undo plus a stuck pending row can add the videos again (M-7).** A crashed recording's pending row can hold the baseline below it for days. `undoEarlierAdd` deletes the clips, and a later scan sees the same rows again past the held baseline. Only videos shot after the stuck row are affected. Fix idea: Undo records a "do not add again" marker, or the scan skips clips that Undo removed. Moved here from Phase 6 (D-108): rare, and the Phase 6 job only counts and never scans.
- **An unfinished video at the first scan of a new volume is missed** (D-108). The first scan of a volume with no baseline never holds its baseline: it stores the captured generation. So a video that is still being recorded (pending; `videosShotSince` leaves it out) or that has no length or size yet at that scan is never added by a scan (Add earlier videos can bring it in). Holding below it is not the fix: the next scan is a plain `ScanAfter` with no date filter, and every pre-session video above the held row on the card would come in. Very rare: the camera is in front while it records, and a card is seldom first read mid-recording. The idea for the fix: remember the unfinished rows' MediaStore ids with the baseline and look them up by id (`videosByIds`) at the next scans until they finish or three hours pass.
- **What is left of the re-match cost** (D-108). The re-match reads a volume's whole video list (`allVideos`) only within 24 hours of a rebuild that left clips detached, and only when the volume's generation moved since the last match. MediaStore's generation moves with any change on the volume (a photo, an edit), so on a busy day after a rebuild each app open after such a change still pays one read, on the UI isolate, for up to a day. Check it on the S24 with a few thousand videos after a rebuild; if it shows, ask MediaStore for the videos added or changed since the last matched generation (with the fingerprint fields) instead of all of them. A clip re-indexed more than a day after its rebuild is not matched (it comes in as a new clip; the old one stays missing in its reel).
- **The new-clips job over-counts behind a held baseline** (D-104). While a pending or zero-length row holds a volume's stored baseline (`holdsBaseline`, D-72), the job counts every video after that baseline, including the clips the app has already scanned past the held row, so the shade can say "5 new clips" when 2 are new, until the row clears and the baseline moves. The evening reminder adds the same count to the waiting clips shot today, so it can over-count too (D-105). Accepted in Phase 6 (D-101's definition of the count; held rows are rare). The idea for the fix: Dart also mirrors the highest generation each scan saw, and the job counts only after that (for counting only; the scan still uses the held baseline).
- **The native copy mirrors the whole waiting list on every tag** (D-106, Phase 6 final review M-6). Each tag changes `pendingShotTimes`, and `BackgroundSync` then writes every waiting clip's shot time as JSON with `commit()` and re-arms both alarms and the channels. With a few thousand waiting clips that is tens of KB rewritten per tag, on the IO thread. The evening count and the evening reminder's removal need only the clips shot since the start of today, or of yesterday for a late delivery. Send only the shots after `now - 48 h` plus a margin for the zone, and say so in D-106 item 1.
- **Shooting card rows clamp to one line at 2× text.** "Add earlier vid…", "References · 4" and "3 clips… Tag now" are cut short. This was true of the on card since Phase 1/3, and is now true of the off card too (D-90). Let a row wrap to two lines at large text, or stack its trailing part, and check it with TalkBack.
- **Empty Reels at large text.** The off card is one row taller now (D-90), so on a short screen at a large font the empty Home's **New reel** button can sit below the fold. It can still be scrolled to. Check it on the S24 and one small screen.

- **Accessibility and the phone pass** (Phase 4 final review M-6; check each on the S24 with TalkBack):
  - the reel page's app bar has an empty title until it scrolls (the name is in the body): what TalkBack reads there;
  - focus order of the chips in Home's filter row;
  - a text field's error (the Reel details form) may be read twice;
  - the screen stays on while a long clip plays in the viewer;
  - the sound at the start of a swipe in the viewer (the outgoing clip now pauses at the middle of the swipe; check nothing is heard from both before that).

- Phase 5's minors batch left these:
  - **Cross-feature imports** (items 19 and 26). `tagging/views/time_range_text.dart` uses `shooting_mode/views/waiting_duration_text.dart` (and repeats `wallClockTimeText`'s `Hm` / `jm` choice in its cached formats), `tagging/views/clip_tile_row.dart` uses `shooting_mode/views/shooting_time_text.dart`, and `reels/view_models/clip_player.dart` uses `tagging/view_models/tag_player_muted.dart`. Move the shared time helpers and the player mute providers to `lib/core/` or a shared `features/media/` folder.
  - **Split the two big screens** (items 32 and 43). `tag_player_screen.dart` (stage widgets → `tag_stage.dart`) and `to_tag_screen.dart` (the leave motion and the scene rows) are both over 1,000 lines.
  - **To tag at 2x, contrast** (item 41). The 2x contrast case in `to_tag_screen_test` was avoided by a layout change in the test; check it with TalkBack and the contrast checker on the S24.
  - **`ClipsRepository.skipAllPending` has no caller in `lib/`.** Skip all now skips the ids its dialog counted (`skipClips`). Remove `skipAllPending` and its tests, or use it again if a "skip everything now" action comes back.
  - **Recheck on the phone (Task 10):** the transient third video controller during a clip change (going back), ruled acceptable in Task 7.
- Phase 5's final review left these:
  - **The tag player's preload polls** (`_openAhead` retries `ref.exists` on a 200 ms timer, D-97 point 4). Replace it with a deterministic signal (the left clip's provider's `onDispose`, then a post-frame callback) or one reusable pair of controllers. Repeated Skip or Same as previous (about 100 ms each) keep restarting the timer, so a clip can come up cold and three controllers can be alive. Check it with rapid Skips in the owner's 1080p / 4K hand check (performance pass).
  - **New reel from the player advances from the sheet's clip.** If an Undo moved the player to an earlier clip while the New reel sheet was open, the clip that was showing is passed over until the queue wraps.
  - **A slow predictive-back gesture can still let a chip's hold fire.** `PopScope` ends the hold only when the back gesture commits; a swipe started during the 400 ms hold and dragged longer than the time left lets the tag land and "Added to …" appears over To tag. Fix by listening to `Navigator.userGestureInProgressNotifier` and ending the hold when a gesture starts. Check predictive back during a hold on the S24.
  - **"{n} clips sorted" counts clips a verify removed or that were tagged elsewhere** (`sortedCount` is the session less what is still waiting). Check the copy.
  - **An Undo-after-switching-tabs widget test on To tag** (it needs the shell and a real database). The Patrol flow covers it now.
  - **Patrol `tagging_test.dart` tidy-ups:** the literal 'Manual mode' and 'Allow full access' strings (use l10n); `liveControllers()` called twice in the polling path; `docs/dev-setup.md` step 2 says "or tap a clip", to verify; and a note that full access and Shooting mode stay on in TakeTray Dev after the test (the after-run `pm clear` resets them).
- `packages/taketray_ui/test/components/buttons_test.dart` has four tests that fail when `flutter test` is run from the repo root but pass from the package folder, which is how `tool/check` runs them ("TtButton at large text a stacked TtButtonRow button wraps too", "... wraps to two lines from the large-text scale", "TtButton the dialog size has 12 dp sides and wraps to two lines", "TtButtonRow puts buttons side by side, equal widths, 8 dp apart"). They fail at HEAD too (before Task 3). The cause has not been diagnosed; find it, and make the tests independent of the working folder.

- The Play Console declaration for video access (`READ_MEDIA_VIDEO`). The Phase 3 research rates approval at about 50/50. The case to make: TakeTray's core feature is continuous detection of new camera clips as they are shot, which the one-off system photo picker cannot do. Say too that Manual mode (limited or denied access) already works without the permission, so a refusal costs the automatic detection and leaves the rest of the app working (spec: Play policy).

- `design/tools/build_tokens.py --check` scans only `design/tokens/colour-options/` and `design/handoff/compose/` for orphans. Add `packages/taketray_ui/lib/src/tokens/` (it holds only `tokens.g.dart`) to `GENERATED_DIRS`.
- Release as an app bundle or split per ABI (the APK is 48.9 MB for 3 ABIs).
- Build warnings: CupertinoIcons not bundled, and the Patrol plugin applies KGP.
- `TtGlass`: the shadow bleeds through the translucent fill.
- Wrapped two-line buttons need more vertical padding. The `TtSwitch` focus highlight is taller than the track.
- `TtThemeData` value equality; badge `TextPainter` re-measures on every build.
- Zone-id aliases after a tz data rename (D-83). `Europe/Kiev` and `Europe/Kyiv` are the same zone but compare unequal as strings. So a clip stored with the old id on a phone that now reports the new one gets `isPhoneZone` false, and the viewer would say "Kiev time". Fix it by canonicalising both ids on the native side in a batch like `zoneOffsetsMs` (`android.icu.util.TimeZone.getCanonicalID(id)`, which follows the tz data's links; `ZoneId.normalized()` only turns a fixed-offset id into a `ZoneOffset` and does not resolve aliases), or by comparing the zones' offset rules (`ZoneId.of(a).rules == ZoneId.of(b).rules`) instead of their ids.
- The theme doc should steer feature code to `Tt*` widgets, since stock Switch, Checkbox, TextField and AlertDialog are not themed.
- **A late native release can outlive its timeout** (D-112, Task 4 review m4). On a timeout `PickedGrants` gives up after 15 s but the Kotlin loop (`PickedVideos.release`) goes on releasing the addresses it already chose. If the user re-picks one of those videos in that window (the picker address is stable per video), the late release removes the new grant and the clip looks missing. Accepted: it needs a stall of more than 15 s plus a pick in the window, and the sweep runs before the UI. Revisit only if the S24 shows it.
- **A cancelled photo picker closes the sheet** (D-115). The prototype's sheet closes when **Open photo picker** is tapped, so a user who cancels the picker has to open Add videos again. Revisit after the S24 hand check (Task 7) if it feels like one tap too many.
- **Warn near Android's cap of 512 saved picker grants** (D-112 as amended, D-116; Phase 10 or 11). Past 512 Android silently releases the oldest grants, so a heavy Manual-mode user's oldest picked clips turn into missing tiles without any message. Count the clips with a `picker_uri` and warn when it nears the cap (for example at 480: "TakeTray keeps up to 512 picked videos"). Re-picking the video recovers it. Trigger: the S24 check shows `persistedUris().length` stops at 512, or a user reports old picked clips going missing.

## After v1 (only if users ask for it)

- **A wrapping variant of `TtSceneHeader` in `taketray_ui` (Phase 8 Task 11 review m5; the controller's ruling: move here).** The reel page's editing sections use their own `ReelEditSectionHeader`, which copies `TtSceneHeader`'s room, type, colours and 48 dp height but lets the title and subtitle wrap and puts the button in a `Wrap` (D-128 point 2), because `TtSceneHeader` keeps its subtitle to one line and its action in the row. If another screen needs the same, add a `wrapping` option to `TtSceneHeader` in `packages/taketray_ui`, regenerate its goldens on CI (`tool/pull_ci_goldens`), and have `ReelEditSectionHeader` use it. Changing the package changes goldens that only CI makes, so it is not done in a minors batch.
- **A stalled read of an original can hold Stop (Phase 8 Task 5 review m4, D-122).** `CopyJob` reads the original without a timeout and `cancel` waits for the worker, so a provider that hangs (a picker address, a slow SD card) keeps the Stop call from returning; the screen shows Stop as working and nothing else can be tapped. A watchdog would read on a second thread with a deadline per chunk (or interrupt the read), end the file as failed and let Stop through. Do it only if the S24 or a user shows a hang with a real card or picker address; the copy reads local files, so it is rare.
- **Per-call timeouts on the editors' bridge calls inside `EditSessionService`'s queue (Phase 8 final review M-1).** Every editing write runs on one serial queue, so one native call that never answers holds copy records, Done editing, the R8 hooks of every reel (tag, untag, undo, a scan's duplicate merge) and, through the scan, `MediaLifecycle._running`. None of recovery's native calls waits on anything unbounded; the real hang is `cancelCopy` / `beforeReelDelete` → `CopyEngine.cancel` joining a worker stuck in a stalled read (the item above). Fix when that shows: a timeout on each non-interactive bridge call (`PigeonCopyBridge`: `current`, `ownRowsIn`, `deletePendingIn`, `clear`; `PigeonEditorsBridge`: `deleteCopies`, `existingCopies`, `filesInCopyFolders`, `copyFolderNames`, `freeBytes`) and a longer one on `cancel`, so the body throws at that call (recovery then logs, sets `recoveryFailed` and retries on resume). Never a `.timeout` on the whole `_serial` body: Dart does not cancel it, so it would run beside later calls and break the serial guarantee. Optional: a fast path in `beforeClipsLeaveReel` outside the queue for a reel with no session (`_keep` and `_sweepLeft` already delete the copy of a clip that left the reel while a job ran).
- **Recovery matches finished files by the planned name only (Phase 8 final review M-7, D-123).** If MediaStore gave a copy another name (a clash adds " (1)"), a restart does not match its file to the item: it stays an orphan and Try again copies the clip again. Unlikely, because the names avoid every name already in the folder. The S24 run (Task 14) can show whether MediaStore ever renames them; if it does, match by the id the engine event recorded, or by the item's name ignoring a " (n)" suffix.
- **Copy right after a restart can jump to another reel's page first (Phase 8 final re-review N-1).** After a restart, before recovery has run, tapping Copy on a reel whose copy job is held jumps to the reel page a moment before the Copying stopped screen opens; wait for recovery instead. (Cause: `CopyProgressScreen._gone` reads the engine once, finds no job and leaves silently; the controller has no job yet. Nothing is stuck or lost. The fix: when the job is unknown but its plan is saved, wait for the controller.)
- **Move clips into a reel album instead of copying (owner idea, 2026-11-12, parked).** An opt-in "Move into an album" for editors: the reel's original videos move out of Camera into `Movies/<Reel>`, so an editor can add later clips from that album with no copies and no extra space, and the album is kept (it is not a copy). Not in v1: it breaks the promise that originals are never modified, moved or deleted (spec §1 and every "Your videos stay in your gallery" line); a clip in two reels can live in only one folder; moved clips leave the Camera album and cloud backup may see them as deleted and re-added; other editor projects that point at the old place may show "media missing"; Android shows a "modify these videos" prompt for each move. If users ask for it: opt-in only, with a clear warning, skip clips that are in other reels, and record the spec change first.
- **Copy in the background with a foreground service (owner's call, 2026-11-12, parked).** Phase 8 copies with the app open and the screen kept on (D-118, decision 2), so the user must stay on the copy screen. A foreground service would let the user leave the app while it copies. It needs the `FOREGROUND_SERVICE` permission plus a typed one (`dataSync` or similar), a Play Console declaration for it, a progress notification, and a decision on `WAKE_LOCK` for a copy that outlasts the screen being off. `tool/check_release_permissions` forbids `FOREGROUND_SERVICE` and `WAKE_LOCK` today, so the check changes with it. Do it only if users ask.
