import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:taketray/app.dart';
import 'package:taketray/data/background/background_sync.dart';
import 'package:taketray/data/editors/edit_session_service.dart';
import 'package:taketray/data/repositories/clips_repository.dart';
import 'package:taketray/data/repositories/edit_sessions_repository.dart';
import 'package:taketray/data/repositories/reels_repository.dart';
import 'package:taketray/data/repositories/settings_repository.dart';
import 'package:taketray/domain/models/clip.dart';
import 'package:taketray/domain/models/copy_root.dart';
import 'package:taketray/domain/models/edit_session.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/domain/models/media.dart';
import 'package:taketray/domain/rules/clip_date.dart';
import 'package:taketray/domain/rules/media_clip.dart';
import 'package:taketray/features/clips/widgets/media_counts.dart';
import 'package:taketray/features/editors/views/copy_progress_screen.dart';
import 'package:taketray/features/editors/views/copy_ready_screen.dart';
import 'package:taketray/features/editors/views/editor_text.dart';
import 'package:taketray/features/reels/views/clip_viewer_screen.dart';
import 'package:taketray/features/reels/views/reel_detail_screen.dart';
import 'package:taketray/features/tagging/views/to_tag_screen.dart'
    show formatClipDuration;
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray/platform/copy_bridge.dart';
import 'package:taketray/platform/media_bridge.dart';
import 'package:taketray_ui/taketray_ui.dart';

import 'support/editors_hooks.dart';
import 'support/lifecycle.dart';
import 'support/onboarded.dart';
import 'support/photo_finders.dart';
import 'support/player_finders.dart' show tapTarget;
import 'support/ready_question.dart';
import 'support/reel_finders.dart';
import 'support/test_media.dart';
import 'support/waiting.dart';

/// Photos in a reel on the S24 (Phase 13, Task 12, D-209): a photo among
/// videos on the reel's page and in the viewer, a VN copy with a photo,
/// CapCut's split hand-off, Edits' and Other app…'s mixed share, and Remove,
/// Undo and Move of a photo.
///
/// **What it touches on the phone.** The app under test is TakeTray Dev
/// (`app.taketray.dev`), started from cleared app data. The test videos are
/// put into `Movies/TakeTray Test/` and the test photos (small JPEGs) into
/// `Pictures/TakeTray Test/` through the debug channel (D-77, D-209), and are
/// deleted again, also when a flow fails (`TestMedia.start` registers it, and
/// `_cleanUp` runs it at the end of the body). Every reel is called
/// `TakeTray Test <timestamp>`. Nothing else on the phone is read, written or
/// deleted:
///
/// - **No picker is driven.** Android's photo picker lists the owner's own
///   photos (D-115), so a flow never opens it: each test photo is added to its
///   reel as a picker clip whose address is the photo's own content address,
///   through the repository, the way `Add photos` saves one. What Add photos
///   itself does is proven by the widget tests and by the hand check.
/// - **No editor, store or share sheet ever opens.** The editors hook records
///   every intent instead of starting it, and shows CapCut, Instagram Edits
///   and VN as installed. Both are put back at the end of every flow.
/// - **The Ready to edit question waits for the person's return** (D-212,
///   D-213): with the recorder on the editor never takes the front, so a send
///   to CapCut or Instagram Edits asks nothing until the flow sends the
///   editor's round trip itself (`simulateEditorRoundTrip`).
/// - **The copies** are made by the real copy engine into
///   `Pictures/TakeTray/<test reel>/` (every new session copies under
///   Pictures, D-204), which only TakeTray Dev writes to. `ownRowsIn` lists
///   only TakeTray-owned rows of that one folder.
/// - **Tear-down.** Each flow ends with Done editing on every test reel
///   through the app's own guarded delete, then the folders are checked empty,
///   then the test reels, videos and photos go. It runs even when the flow
///   failed.
/// - **Logs (D-10).** Only counts are printed; no reel name, folder, file
///   name, path or address is, in a log or a failure message.
///
/// The watched folder is set to the test folder first and put back at the
/// end. Full access is never asked for.
///
/// The words are the app's own (`AppLocalizations`), never typed twice.
void main() {
  patrolTest(
    'A photo among videos: the photo symbol, read "Clip, {time}, Photo"; the '
    'header "2 videos · 1 photo · 0:0X"; the viewer shows the still with no '
    'play, mute or scrubber; a swipe to the video plays it, a swipe back '
    'pauses it',
    config: _liveConfig,
    timeout: _testTimeout,
    ($) => _scenario($, (env) => _photoAmongVideos($, env)),
  );

  patrolTest(
    'VN copy with a photo: 3 own rows in <root> › TakeTray › <reel>, the photo '
    'named .jpg, in shooting order; Done editing deletes all 3',
    config: _liveConfig,
    timeout: _testTimeout,
    ($) => _scenario($, (env) => _vnCopyWithPhoto($, env)),
  );

  patrolTest(
    'CapCut with a video and a photo: the video goes by the share (video '
    'type), the photo is a copy in Pictures › TakeTray › <reel>; "Sent 1 '
    'clip to CapCut. Add the 1 photo from Pictures › TakeTray"',
    config: _liveConfig,
    timeout: _testTimeout,
    ($) => _scenario($, (env) => _capcutSplit($, env)),
  );

  patrolTest(
    'Edits with two videos and a photo: one recorded SEND_MULTIPLE to '
    'Instagram Edits, any type, 3 addresses in shooting order, read grant; '
    '"Sent 2 clips and 1 photo to Instagram Edits"',
    config: _liveConfig,
    timeout: _testTimeout,
    ($) => _scenario($, (env) => _editsMixedShare($, env)),
  );

  patrolTest(
    'Other app… with two videos and a photo: one chooser around a '
    'SEND_MULTIPLE of any type, 3 addresses in shooting order, and no '
    'session',
    config: _liveConfig,
    timeout: _testTimeout,
    ($) => _scenario($, (env) => _otherAppMixedShare($, env)),
  );

  patrolTest(
    'Remove a photo with Undo, then Move it to a second reel: the counts '
    'follow',
    config: _liveConfig,
    timeout: _testTimeout,
    ($) => _scenario($, (env) => _removeUndoMove($, env)),
  );
}

// ============================================================ the flows

/// A photo among videos. A reel of a video, a photo and a video, in that
/// shooting order. The page: the header "2 videos · 1 photo · {length}", the
/// photo's tile with the photo symbol and no length, read "Clip, {time},
/// Photo", the videos' tiles read with their length. The viewer on the photo:
/// the decoded still, no play mark, no mute switch, no scrubber and no player.
/// A swipe to the next video plays it; a swipe back to the photo pauses it.
Future<void> _photoAmongVideos(PatrolIntegrationTester $, _Env env) async {
  final reel = await env.reelWithPhoto(videos: 2, photoAfter: 1);
  await _openReel($, reel);
  final stored = await env.storedClips(reel);
  final lengthOf = {
    for (final c in stored) c.id: formatClipDuration(c.fingerprint.durationMs),
  };

  // The header counts the videos and the photo apart, with the videos' length.
  final length = formatClipDuration(
    stored.fold<int>(0, (sum, c) => sum + c.fingerprint.durationMs),
  );
  final facts = _l10n.reelMetaWithPhotos(
    _l10n.reelHeaderVideos(2),
    _l10n.photoCount(1),
    length,
  );
  await waitFor(
    $,
    () => _count(reelFacts(facts)) == 1,
    what: 'the header "2 videos · 1 photo · $length"',
  );

  // The tiles: one photo tile with no length, two video tiles with theirs.
  expect(_count(reelPhotoTiles()), 1, reason: 'one photo tile');
  expect(_count(reelVideoTiles()), 2, reason: 'two video tiles');
  final photoTile = $.tester.widget<TtClipTile>(reelPhotoTiles());
  expect(photoTile.durationText, isNull, reason: 'a photo has no length');
  expect(
    (photoTile.key! as ValueKey<int>).value,
    reel.photoClipId,
    reason: 'the photo tile is the photo clip',
  );
  expect(
    isPhotoTileLabel(photoTile.semanticLabel),
    isTrue,
    reason: 'the photo tile is read "Clip, {time}, Photo"',
  );
  for (final tile in $.tester.widgetList<TtClipTile>(reelVideoTiles())) {
    final id = (tile.key! as ValueKey<int>).value;
    expect(tile.durationText, lengthOf[id]);
    expect(
      isVideoTileLabel(tile.semanticLabel, length: lengthOf[id]!),
      isTrue,
      reason: 'a video tile is read "Clip, {time}, {length}"',
    );
  }
  // What the screen reader gets is the same words. The semantics tree is
  // built on the frame after it is switched on, so the node is waited for.
  // The tree is the view's own: the binding's root pipeline owner has no
  // render object of its own, so its semantics owner never has a root node
  // and a wait on it never ends.
  final semantics = $.tester.ensureSemantics();
  try {
    await waitFor(
      $,
      () => $.tester.binding.renderViews.any(
        (view) => view.owner?.semanticsOwner?.rootSemanticsNode != null,
      ),
      what: 'the semantics tree to be built',
    );
    final node = $.tester.getSemantics(reelPhotoTiles());
    expect(isPhotoTileLabel(node.label), isTrue, reason: 'the semantics node');
  } finally {
    semantics.dispose();
  }

  // The viewer on the photo (page 2 of 3).
  await tapWhenStill($, reelPhotoTiles());
  await waitFor(
    $,
    () =>
        _count(find.byType(ClipViewerScreen)) == 1 &&
        _count(find.text(_l10n.viewerTitle(2, 3, reel.name))) == 1,
    what: 'the viewer on "2 of 3"',
  );
  await waitFor(
    $,
    () => _count(viewerStill()) == 1,
    what: "the photo's decoded still",
    timeout: const Duration(seconds: 30),
  );
  final still = find.descendant(
    of: viewerStill(),
    matching: find.byType(Image),
  );
  expect(_count(still), 1, reason: 'one picture in the still');
  expect(
    $.tester.widget<Image>(still).image,
    isA<MemoryImage>(),
    reason: 'the still is the bytes Android decoded',
  );
  expect(_count(viewerPlayMark()), 0, reason: 'no play mark on a photo');
  expect(_count(viewerMute()), 0, reason: 'no mute switch on a photo');
  expect(_count(viewerScrubber()), 0, reason: 'no scrubber on a photo');
  expect(videoControllers(), isEmpty, reason: 'no player for a photo');

  // A swipe to the video: it plays.
  final videoClip = stored.firstWhere((c) => c.id == reel.videoClipIds[1]);
  final address = clipVideoUri(videoClip)!.toString();
  // A swipe starts once the pager has stopped moving (the route sliding in,
  // a page settling): a gesture on a moving pager is lost on the phone.
  Future<void> fling(Offset by) async {
    List<Object?> reading() => [
      tapTarget($.tester, viewerPager()),
      $.tester
          .state<ScrollableState>(
            find.descendant(
              of: viewerPager(),
              matching: find.byType(Scrollable),
            ),
          )
          .position
          .pixels,
    ];
    await waitFor(
      $,
      () => readyToTap(viewerPager()),
      what: 'a pager that can be swiped',
    );
    await waitForStill($, reading, what: 'the pager to stop moving');
    await $.tester.flingFrom($.tester.getCenter(viewerPager()), by, 1500);
  }

  await fling(const Offset(-300, 0));
  await waitFor(
    $,
    () => _count(find.text(_l10n.viewerTitle(3, 3, reel.name))) == 1,
    what: 'a swipe to "3 of 3", the second video',
  );
  await waitFor(
    $,
    () => playerOf(address)?.value.isInitialized ?? false,
    what: 'the video to open',
    timeout: const Duration(seconds: 30),
  );
  final player = playerOf(address)!;
  // Keep it playing, so that a pause after the swipe back can only come from
  // the app (the 2 s test video would otherwise end by itself).
  await player.setLooping(true);
  await waitFor(
    $,
    () =>
        !player.value.hasError &&
        player.value.isPlaying &&
        player.value.position > Duration.zero,
    what: 'the video to play (the position moves past 0)',
    timeout: const Duration(seconds: 30),
  );
  expect(_count(viewerMute()), 1, reason: 'a video has its mute switch');
  expect(_count(viewerScrubber()), 1, reason: 'a video has its scrubber');
  // The photo page next to this one can stay built off screen for a while
  // (the S24 showed it once), so only a still that is on screen counts.
  expect(
    _count(viewerStill().hitTestable()),
    0,
    reason: 'no still on a video page',
  );

  // A swipe back to the photo: the video is paused, the still is back.
  await fling(const Offset(300, 0));
  await waitFor(
    $,
    () => _count(find.text(_l10n.viewerTitle(2, 3, reel.name))) == 1,
    what: 'a swipe back to "2 of 3", the photo',
  );
  await waitFor(
    $,
    () => !player.value.isPlaying,
    what: 'the video to be paused by the swipe back',
  );
  await waitFor(
    $,
    () => _count(viewerStill()) == 1 && playingVideos().isEmpty,
    what: 'the still again and no video playing',
    timeout: const Duration(seconds: 30),
  );
  expect(_count(viewerMute()), 0);
  expect(_count(viewerScrubber()), 0);

  // Back to the page.
  await tapWhenStill($, _backButton(ClipViewerScreen));
  await waitFor(
    $,
    () =>
        _count(find.byType(ClipViewerScreen)) == 0 && _count(reelTiles()) == 3,
    what: 'the reel page again with its 3 tiles',
  );
}

/// VN copy with a photo. A video, a photo and a video; **Edit video** > **VN**
/// > **Copy 2 clips and 1 photo**: the engine copies into
/// `Pictures/TakeTray/<reel>/` (the session records the Pictures root), the
/// folder holds exactly 3 finished own rows, the photo's named `.jpg`, and in
/// name order (VN lists a folder by name) they are the clips in shooting
/// order. The old Movies root holds nothing. Done editing > Delete copies
/// removes all 3.
Future<void> _vnCopyWithPhoto(PatrolIntegrationTester $, _Env env) async {
  final reel = await env.reelWithPhoto(videos: 2, photoAfter: 1);
  await _openReel($, reel);
  await _editAll($, reel);
  await tapWhenStill($, _editorRow(EditorApp.vn));
  await _startCopy($, reel);
  await waitFor(
    $,
    () =>
        _count(
          find.descendant(
            of: find.byType(CopyReadyScreen),
            matching: find.text(_l10n.copyReadyTitle(_l10n.editorNameVn)),
          ),
        ) ==
        1,
    what: 'the "Ready for VN" screen',
    timeout: const Duration(seconds: 90),
  );

  final state = await env.editState(reel.id);
  expect(state, isNotNull, reason: 'the copy started a session');
  expect(state!.session.editor, EditorApp.vn);
  expect(
    state.session.root,
    CopyRoot.pictures,
    reason: 'a new session copies under Pictures (D-204)',
  );
  final folder = state.session.folderName;
  expect(state.copies.length, 3, reason: 'the session records 3 copies');

  // Exactly 3 finished own rows under Pictures, none under Movies.
  final rows = await env.rowsIn(folder);
  expect(rows.length, 3, reason: 'three copies in the Pictures folder');
  expect(rows.every((r) => !r.pending), isTrue, reason: 'all finished');
  expect(rows.every((r) => r.sizeBytes > 0), isTrue, reason: 'none empty');
  expect(
    (await env.rowsInMovies(folder)).length,
    0,
    reason: 'nothing was copied under the old Movies root',
  );
  expect(
    {for (final r in rows) r.fileName},
    {for (final c in state.copies) c.fileName},
    reason: 'the rows are the recorded copies',
  );

  // The photo is a .jpg; in name order the copies are the clips in shooting
  // order (VN lists a folder by name).
  final byName = [...state.copies]
    ..sort((a, b) => a.fileName.compareTo(b.fileName));
  expect(
    listEquals([for (final c in byName) c.clipId], reel.clipIds),
    isTrue,
    reason: 'in name order the copies are video, photo, video',
  );
  final photoCopy = state.copies.singleWhere(
    (c) => c.clipId == reel.photoClipId,
  );
  expect(photoCopy.fileName.toLowerCase().endsWith('.jpg'), isTrue);
  expect(
    state.copies
        .where((c) => c.clipId != reel.photoClipId)
        .every((c) => c.fileName.toLowerCase().endsWith('.mp4')),
    isTrue,
    reason: 'the videos keep .mp4',
  );

  // Done: the reel's page and its banner naming the Pictures root.
  await tapWhenStill($, find.widgetWithText(TtButton, _l10n.copyDone));
  await waitFor(
    $,
    () =>
        _count(_banner) == 1 &&
        _count(
              _inBanner(
                _l10n.reelEditingCopies(3, CopyRoot.pictures.dir, folder),
              ),
            ) ==
            1,
    what: 'the VN banner with 3 copies in Pictures',
  );

  // Done editing > Delete copies deletes all 3.
  final size = byteSizeText(
    _l10n,
    state.copies.fold<int>(0, (sum, c) => sum + c.sizeBytes),
  );
  await tapWhenStill($, _inBanner(_l10n.reelDoneEditing));
  await _waitForDialog(
    $,
    _l10n.doneEditingExportedTitle,
    what: 'the "Have you exported your video?" question',
  );
  await tapWhenStill(
    $,
    find.descendant(
      of: _dialog,
      matching: find.text(_l10n.doneEditingDeleteCopies),
    ),
  );
  await waitFor(
    $,
    () => _count(find.text(_l10n.doneEditingFreedSnack(size))) == 1,
    what: 'the "Copies deleted · … freed" snack',
  );
  expect((await env.rowsIn(folder)).length, 0, reason: 'the folder is empty');
  expect(
    await env.editState(reel.id) == null,
    isTrue,
    reason: 'the session ended',
  );
}

/// CapCut with a video and a photo (D-207). CapCut drops photos from a mixed
/// share, so the video goes by the share alone (`video/*`, one address, the
/// read grant) and the photo is a copy in the session's `Pictures/TakeTray`
/// folder, in the same tap. The snack says where to add the photo from. The
/// session records the video as sent and the photo as its one copy, and no
/// second share is made. The photo's copy is held back, and the editor's
/// round trip is simulated (`simulateEditorRoundTrip`, D-224): the copy's
/// progress screen opens on the return, then "Ready to add in CapCut", the
/// Ready to edit question is held under both (R14-7), and it is asked on the
/// reel's page once **Done** closes the ready screen.
Future<void> _capcutSplit(PatrolIntegrationTester $, _Env env) async {
  final reel = await env.reelWithPhoto(videos: 1, photoAfter: 1);
  await _openReel($, reel);
  // The photo's copy is held back, so it is still running when the editor's
  // round trip ends: the app's own copy screen opens then (the copy engine's
  // result would otherwise open it before the person is back).
  await env.copy.setThrottleMs(_slowCopyMs);
  await _editAll($, reel);
  await tapWhenStill($, _editorRow(EditorApp.capcut));

  // The share is recorded before the snack. With the copy held back nothing
  // else opens before the return, so the snack with the sheet gone is the
  // sign that the send went through (and that the Ready to edit question is
  // armed).
  final snack = _l10n.editorSentPhotosAsCopies(
    _l10n.reelCardClips(1),
    _l10n.editorNameCapcut,
    _l10n.photoCount(1),
    CopyRoot.pictures.dir,
  );
  await waitFor(
    $,
    () => _count(find.text(snack)) == 1 && _count(_sheetTitle(reel)) == 0,
    what:
        'the "Sent 1 clip to CapCut. Add the 1 photo from Pictures › '
        'TakeTray" snack, with the editor sheet gone',
  );

  // The editor takes the front and TakeTray comes back (simulated, D-224):
  // the copy that still runs opens its own screen (D-127), and the Ready to
  // edit question is held while the copy screens show (R14-7, D-213).
  await simulateEditorRoundTrip($);
  await _expectCopyScreensHoldTheQuestion($, reel);

  // The share: the video alone, as one send; the photo is not in it.
  final recorded = await _takeIntents($, env, what: 'the share to CapCut');
  expect(recorded.length, 1, reason: 'one intent, to CapCut');
  final intent = recorded.single;
  expect(intent.action, RecordedIntent.actionSend);
  expect(intent.package, EditorApp.capcut.packageName);
  expect(intent.type, 'video/*', reason: 'CapCut is not given a mixed share');
  expect(
    listEquals(intent.uris, reel.videoLabels),
    isTrue,
    reason: 'the video alone',
  );
  expect(intent.uris, isNot(contains('picker')), reason: 'no photo shared');
  expect(intent.grantRead, isTrue, reason: 'read access is granted');
  expect(intent.clipDataCount, 1);
  expect(intent.data, isNull, reason: 'not the store');

  // The photo is a copy in the session's Pictures folder.
  await waitFor(
    $,
    () async {
      final state = await env.editState(reel.id);
      return state != null && state.copies.length == 1;
    },
    what: "the photo's copy to be recorded",
    timeout: const Duration(seconds: 90),
  );
  final state = (await env.editState(reel.id))!;
  final folder = state.session.folderName;
  expect(state.session.editor, EditorApp.capcut);
  expect(state.session.root, CopyRoot.pictures);
  expect(state.sentIds.length, 1, reason: 'only the video was sent');
  expect(state.sentIds, {reel.videoClipIds.single});
  expect(state.copies.length, 1, reason: 'the photo is the one copy');
  expect(state.copies.single.clipId, reel.photoClipId);
  expect(state.copies.single.fileName.toLowerCase().endsWith('.jpg'), isTrue);
  await waitFor(
    $,
    () async {
      final rows = await env.rowsIn(folder);
      return rows.length == 1 && rows.every((r) => !r.pending);
    },
    what: 'the photo copy to be finished in the Pictures folder',
    timeout: const Duration(seconds: 90),
  );
  expect(
    (await env.rowsInMovies(folder)).length,
    0,
    reason: 'nothing under the old Movies root',
  );
  expect(
    (await env.rowsIn(folder)).single.sizeBytes,
    greaterThan(0),
    reason: 'the copy is not empty',
  );
  // The copy finished, and no second share was made for the photo.
  expect(
    await env.editors.takeRecordedIntents(),
    isEmpty,
    reason: 'the photo is not shared',
  );

  // Leave a known state: the reel's page with its banner (the question was
  // answered and the copy's screens left above), then Done editing deletes
  // the one copy (the same road as `editors_test.dart`'s CapCut send).
  await env.copy.setThrottleMs(0);
  await waitFor(
    $,
    () =>
        _count(_dialog) == 0 &&
        _count(find.byType(CopyProgressScreen)) == 0 &&
        _count(find.byType(CopyReadyScreen)) == 0 &&
        _count(reelPageOf(reel.id, reel.name)) == 1 &&
        _count(_banner) == 1,
    what: "the reel's page with its banner and nothing over it",
  );
  await _doneEditing($, env, reel, withCopies: true);
  expect(
    (await env.rowsIn(folder)).length,
    0,
    reason: 'Done editing deleted the photo copy',
  );
}

/// Edits with two videos and a photo (D-206). Edits takes a mixed share, so
/// the three clips go in one `SEND_MULTIPLE` of type `*/*`, in shooting order
/// (the photo between the videos, labelled `picker`), with the read grant and
/// a ClipData of 3. The snack is "Sent 2 clips and 1 photo to Instagram
/// Edits"; the session records all three as sent and copies nothing. The
/// recorder keeps Edits from taking the front, so no Ready to edit question
/// is asked (D-212); a second send, with the editor's round trip simulated,
/// asks it on the reel's page.
Future<void> _editsMixedShare(PatrolIntegrationTester $, _Env env) async {
  final reel = await env.reelWithPhoto(videos: 2, photoAfter: 1);
  await _openReel($, reel);
  await _editAll($, reel);
  await tapWhenStill($, _editorRow(EditorApp.edits));

  final snack = _l10n.editorSentSnackWith(
    clipsAndPhotosText(_l10n, videos: 2, photos: 1),
    _l10n.editorNameEdits,
  );
  await waitFor(
    $,
    () => _count(find.text(snack)) == 1 && _count(_sheetTitle(reel)) == 0,
    what:
        'the "Sent 2 clips and 1 photo to Instagram Edits" snack, with the '
        'editor sheet gone',
  );

  final recorded = await _takeIntents($, env, what: 'the share to Edits');
  expect(recorded.length, 1, reason: 'one intent, to Edits');
  final intent = recorded.single;
  expect(intent.action, RecordedIntent.actionSendMultiple);
  expect(intent.package, EditorApp.edits.packageName);
  expect(intent.type, '*/*', reason: 'videos and a photo: one mixed share');
  expect(intent.uris.length, 3);
  expect(
    listEquals(intent.uris, [
      reel.videoLabels[0],
      'picker',
      reel.videoLabels[1],
    ]),
    isTrue,
    reason: 'video, photo, video: shooting order',
  );
  expect(intent.grantRead, isTrue, reason: 'read access is granted');
  expect(intent.clipDataCount, 3);
  expect(intent.data, isNull, reason: 'not the store');

  final state = await env.editState(reel.id);
  expect(state, isNotNull, reason: 'the session is stored');
  expect(state!.session.editor, EditorApp.edits);
  expect(state.session.root, CopyRoot.pictures);
  expect(state.sentIds.length, 3, reason: 'all three were sent');
  expect(state.copies.length, 0, reason: 'Edits gets the originals');
  expect(
    (await env.rowsIn(state.session.folderName)).length,
    0,
    reason: 'no copy in the Pictures folder',
  );

  // The recorder keeps Edits from taking the front, so no Ready to edit
  // question is asked (D-212). The banner's title names the editor in the short
  // form ("Editing in Edits"), as the reel card's pill does, not the sheet's
  // "Instagram Edits".
  await waitFor(
    $,
    () => _count(_inBanner(_l10n.reelEditingIn(_l10n.editorShortEdits))) == 1,
    what: 'the Instagram Edits banner',
  );
  await expectNoReadyQuestion($, reel.name);

  // Done editing and the Published question (Not now), then a second send
  // with the editor's round trip simulated: the question is asked on the
  // reel's page (Not now).
  await _doneEditing($, env, reel, withCopies: false);
  await _editAll($, reel);
  await tapWhenStill($, _editorRow(EditorApp.edits));
  await waitFor(
    $,
    () => _count(find.text(snack)) == 1 && _count(_sheetTitle(reel)) == 0,
    what: 'the "Sent" snack of the second send, with the editor sheet gone',
  );
  await simulateEditorRoundTrip($);
  await _answerMarkDialog(
    $,
    title: _l10n.markStatusTitle(reel.name, _l10n.statusReady),
    what: 'the Ready to edit question on the return',
  );
  await waitFor(
    $,
    () => _count(_inBanner(_l10n.reelEditingIn(_l10n.editorShortEdits))) == 1,
    what: 'the Instagram Edits banner after the second send',
  );
}

/// Other app… with two videos and a photo (D-206). Android's chooser around
/// one `SEND_MULTIPLE` of type `*/*` with the three addresses in shooting
/// order, the read grant and a ClipData of 3. No editing session starts.
Future<void> _otherAppMixedShare(PatrolIntegrationTester $, _Env env) async {
  final reel = await env.reelWithPhoto(videos: 2, photoAfter: 1);
  await _openReel($, reel);
  await _editAll($, reel);
  await tapWhenStill($, _editorRow(null));

  final recorded = await _takeIntents(
    $,
    env,
    what: "Android's chooser to be recorded",
  );
  expect(recorded.length, 1, reason: 'one chooser');
  final intent = recorded.single;
  expect(intent.action, RecordedIntent.actionChooser);
  expect(intent.targetAction, RecordedIntent.actionSendMultiple);
  expect(intent.package, isNull, reason: 'a chooser names no app');
  expect(intent.type, '*/*', reason: 'videos and a photo: one mixed share');
  expect(
    listEquals(intent.uris, [
      reel.videoLabels[0],
      'picker',
      reel.videoLabels[1],
    ]),
    isTrue,
    reason: 'video, photo, video: shooting order',
  );
  expect(intent.grantRead, isTrue, reason: 'read access is granted');
  expect(intent.clipDataCount, 3);
  await waitFor(
    $,
    () => _count(_sheetTitle(reel)) == 0,
    what: 'the editor sheet to close',
  );
  expect(
    await env.editState(reel.id) == null,
    isTrue,
    reason: 'Other app… starts no session',
  );
}

/// Remove a photo with Undo, then Move it. A video, a photo and a video in
/// reel A, and an empty reel B. The photo is held (the dock says "Edit 1
/// photo"); the dock's Remove takes it out ("The photo is still in your
/// gallery.", the header counts the videos only); Undo puts the same clip
/// back (the header counts the photo again). Then the dock's Move sends it to
/// B: A counts the two videos, and B's page says "1 photo".
Future<void> _removeUndoMove(PatrolIntegrationTester $, _Env env) async {
  final from = await env.reelWithPhoto(videos: 2, photoAfter: 1);
  final to = await env.emptyReel('second');
  await _openReel($, from);
  final stored = await env.storedClips(from);
  final videoLength = formatClipDuration(
    stored
        .where((c) => !c.isPhoto)
        .fold<int>(0, (sum, c) => sum + c.fingerprint.durationMs),
  );
  final mixed = _l10n.reelMetaWithPhotos(
    _l10n.reelHeaderVideos(2),
    _l10n.photoCount(1),
    videoLength,
  );
  final videosOnly = _l10n.reelCardMeta(_l10n.reelCardClips(2), videoLength);
  await waitFor(
    $,
    () => _count(reelFacts(mixed)) == 1,
    what: 'the header with 2 videos and 1 photo',
  );

  // Hold the photo, Remove.
  await _holdTile($, reelPhotoTiles());
  await waitFor(
    $,
    () =>
        _count(find.text(_l10n.selectionCount(1))) == 1 &&
        _count(
              find.descendant(
                of: dockEdit(),
                matching: find.text(
                  _l10n.selectionDockEditWith(_l10n.photoCount(1)),
                ),
              ),
            ) ==
            1,
    what: 'the bar saying 1 selected and the dock saying "Edit 1 photo"',
  );
  await tapWhenStill($, dockAction(_l10n.selectionDockRemove));
  await waitFor(
    $,
    () =>
        _count(find.text(_l10n.viewerPhotoRemovedSnack(from.name))) == 1 &&
        _count(find.text(_l10n.undo)) == 1,
    what:
        'the "Removed from … The photo is still in your gallery." snack '
        'with Undo',
  );
  await waitFor(
    $,
    () => _count(reelPhotoTiles()) == 0 && _count(reelFacts(videosOnly)) == 1,
    what: 'the reel with 2 clips and no photo',
  );
  expect(_count(reelTiles()), 2, reason: 'the two videos are left');
  expect(
    {for (final c in await env.storedClips(from)) c.id},
    {...from.videoClipIds},
    reason: 'the photo left the reel',
  );

  // Undo: the same photo clip is back, and the header counts it again.
  await tapWhenStill($, find.text(_l10n.undo));
  await waitFor(
    $,
    () => _count(reelPhotoTiles()) == 1 && _count(reelFacts(mixed)) == 1,
    what: 'the photo to come back after Undo',
  );
  expect(_count(reelTiles()), 3, reason: 'Undo adds one tile, not two');
  expect(
    {for (final c in await env.storedClips(from)) c.id},
    {...from.clipIds},
    reason: 'Undo puts back the same clip',
  );

  // Hold it again, Move it to the second reel.
  await _holdTile($, reelPhotoTiles());
  await waitFor(
    $,
    () => _count(find.text(_l10n.selectionCount(1))) == 1,
    what: 'the bar saying 1 selected',
  );
  await tapWhenStill($, dockAction(_l10n.selectionDockMove));
  await _moveToReel($, to);
  await waitFor(
    $,
    () =>
        _count(find.text(_l10n.movedToSnack(to.name))) == 1 &&
        _count(reelPhotoTiles()) == 0 &&
        _count(reelFacts(videosOnly)) == 1,
    what: 'the "Moved to …" snack and the first reel with its 2 videos',
  );
  expect(_count(reelTiles()), 2);
  expect(
    {for (final c in await env.storedClips(from)) c.id},
    {...from.videoClipIds},
    reason: 'the first reel keeps the videos',
  );
  final moved = await env.storedClips(to);
  expect(moved.length, 1, reason: 'the second reel has one clip');
  expect(moved.single.id, from.photoClipId, reason: 'the same photo clip');
  expect(moved.single.isPhoto, isTrue);

  // The second reel's page counts the photo.
  await tapWhenStill($, _backButton(ReelDetailScreen));
  await _openReel($, to, items: 1);
  await waitFor(
    $,
    () => _count(reelFacts(_l10n.photoCount(1))) == 1,
    what: 'the second reel saying "1 photo"',
  );
  expect(_count(reelPhotoTiles()), 1);
  expect(_count(reelVideoTiles()), 0);
}

// ============================================================ the set-up

final Finder _app = find.byType(TakeTrayApp);

/// A last resort against a hang. A Patrol timeout ends the test from outside,
/// so the clean-up inside the flow body does **not** run when it fires. It is
/// set above the longest a flow can take with every wait and the clean-up
/// running to their own bounds, so it cannot fire before they do.
const Timeout _testTimeout = Timeout(Duration(minutes: 10));

/// The app's own words, in English (the tests are run with the phone in
/// English, as the other Patrol tests are).
final AppLocalizations _l10n = lookupAppLocalizations(const Locale('en'));

// The Shooting mode card pulses and a snack counts down: never wait for the
// screen to settle, only for the thing the test is about.
const PatrolTesterConfig _liveConfig = PatrolTesterConfig(
  settleTimeout: Duration(seconds: 2),
  existsTimeout: Duration(seconds: 30),
  visibleTimeout: Duration(seconds: 30),
  printLogs: true,
);

/// A reel of test videos and one test photo.
class _TestReel {
  _TestReel({
    required this.id,
    required this.name,
    required this.videos,
    required this.photo,
    required this.clipIds,
    required this.photoClipId,
  });

  final int id;

  /// `TakeTray Test <timestamp>`. Never printed.
  final String name;
  final List<InsertedVideo> videos;
  final InsertedPhoto? photo;

  /// The clips' ids in shooting order, the photo's among them.
  final List<int> clipIds;
  final int photoClipId;

  /// The ids of the videos, in shooting order.
  List<int> get videoClipIds => [
    for (final id in clipIds)
      if (id != photoClipId) id,
  ];

  /// The videos as the recorder writes them (`volume:id`), in shooting order.
  List<String> get videoLabels => [
    for (final v in videos) '${v.volumeName}:${v.mediaStoreId}',
  ];

  /// How many tiles the reel's page shows.
  int get items => clipIds.length;

  /// How many videos the reel has.
  int get videoCount => videos.length;

  /// The photo is one, when there is one.
  int get photoCount => photo == null ? 0 : 1;
}

/// What a flow needs: the app, its repositories, the hooks and the test media.
class _Env {
  _Env({required this.media, required this.container});

  final TestMedia media;
  final ProviderContainer container;
  final EditorsHooks editors = EditorsHooks();
  final CopyHooks copy = CopyHooks();

  /// The test reels made, for the clean-up.
  final List<int> reelIds = [];

  /// The copy folders seen, for the clean-up's check that they are empty.
  final Set<String> folders = {};

  ClipsRepository get clips => container.read(clipsRepositoryProvider);
  ReelsRepository get reels => container.read(reelsRepositoryProvider);
  MediaBridge get mediaBridge => container.read(mediaBridgeProvider);
  CopyBridge get copyBridge => container.read(copyBridgeProvider);
  EditSessionService get service => container.read(editSessionServiceProvider);

  /// The reel's session and copies now (a one-off read); the folder it uses
  /// is remembered for the clean-up.
  Future<EditState?> editState(int reelId) async {
    final state = await container
        .read(editSessionsRepositoryProvider)
        .editState(reelId);
    if (state != null) {
      folders.add(state.session.folderName);
    }
    return state;
  }

  /// The TakeTray-owned rows of exactly this copy folder, under Pictures:
  /// where every new session copies (D-204).
  Future<List<FolderRow>> rowsIn(String folder) =>
      copyBridge.ownRowsIn(CopyRoot.pictures, folder);

  /// The same folder under the old root, Movies: where no new session copies.
  Future<List<FolderRow>> rowsInMovies(String folder) =>
      copyBridge.ownRowsIn(CopyRoot.movies, folder);

  /// The clips of [reel] now.
  Future<List<Clip>> storedClips(_TestReel reel) async => [
    for (final c in await clips.watchReelClips(reel.id).first) c.clip,
  ];

  /// A new reel named `TakeTray Test <timestamp>`, with [suffix] after it when
  /// given, and nothing in it.
  Future<_TestReel> emptyReel([String? suffix]) async {
    final name =
        'TakeTray Test ${DateTime.now().millisecondsSinceEpoch}'
        '${suffix == null ? '' : ' $suffix'}';
    final reel = await reels.create(name);
    reelIds.add(reel.id);
    return _TestReel(
      id: reel.id,
      name: name,
      videos: const [],
      photo: null,
      clipIds: const [],
      photoClipId: -1,
    );
  }

  /// A new reel holding [videos] new test videos and one new test photo that
  /// was taken after the first [photoAfter] of them (0 is before every video,
  /// [videos] after every video). Only test media is ever added (D-77).
  Future<_TestReel> reelWithPhoto({
    required int videos,
    required int photoAfter,
  }) async {
    assert(
      photoAfter >= 0 && photoAfter <= videos,
      'the photo goes after 0 to every video',
    );
    final empty = await emptyReel();
    // A video may have no date taken (the S24 gives none), so each is dated
    // by the app's own rule (shotAt), whose DATE_ADDED has whole seconds:
    // the videos are made over a second apart so their times differ.
    final made = await media.insertSpaced(videos);
    final now = DateTime.now().toUtc();
    final rows = <MediaVideo>[];
    for (final video in made) {
      final row = await rowOf(mediaBridge, video);
      expect(row, isNotNull, reason: 'MediaStore has the test video');
      // Only a video in the test folder is ever added (D-77).
      expect(_isTestFolder(row!.relativePath), isTrue);
      expect(isUsable(row), isTrue, reason: 'finished, with a length');
      rows.add(row);
    }
    final photo = await media.insertPhoto(
      takenAt: _photoTime(rows, photoAfter, now: now),
    );
    final newClips = [
      for (final row in rows) newClipFrom(row, now: now, zoneId: null),
    ];
    final photoClip = photoClipOf(photo, now: now);
    final ordered = [
      ...newClips.take(photoAfter),
      photoClip,
      ...newClips.skip(photoAfter),
    ];
    final ids = await clips.addNewClipsToReel(empty.id, ordered);
    final photoClipId = ids[photoAfter];
    // The order the reel will show: by the date taken. A tie would make the
    // flows' order arbitrary, so it is refused here.
    final byTime = [...await clips.watchReelClips(empty.id).first]
      ..sort(
        (a, b) => a.clip.fingerprint.dateTakenUtc.compareTo(
          b.clip.fingerprint.dateTakenUtc,
        ),
      );
    expect(
      listEquals([for (final c in byTime) c.clip.id], ids),
      isTrue,
      reason: 'the clips are in shooting order',
    );
    return _TestReel(
      id: empty.id,
      name: empty.name,
      videos: made,
      photo: photo,
      clipIds: ids,
      photoClipId: photoClipId,
    );
  }
}

/// When the test photo is taken: after the first [after] of the videos [rows]
/// (by the time each is shown by, the app's own [shotAt]; not the date taken,
/// which the S24 does not give a test video), a second after the last when it
/// is the last, a second before the first when it is the first, else halfway
/// between its two neighbours. The videos' times are whole seconds
/// (DATE_ADDED), so two less than a second apart cannot have a photo between
/// them.
DateTime _photoTime(List<MediaVideo> rows, int after, {required DateTime now}) {
  final times = [
    for (final r in rows) shotAt(r, now: now).millisecondsSinceEpoch,
  ];
  for (var i = 1; i < times.length; i++) {
    if (times[i] <= times[i - 1]) {
      throw TestFailure(
        'Two test videos have the same time (${times[i]} ms), so the reel '
        'cannot show them in a known order: run the flow again',
      );
    }
  }
  final int ms;
  if (after == 0) {
    ms = times.first - 1000;
  } else if (after == times.length) {
    ms = times.last + 1000;
  } else {
    final gap = times[after] - times[after - 1];
    if (gap < 1000) {
      throw TestFailure(
        'Two test videos were made less than a second apart, so a photo '
        'cannot be taken between them: run the flow again',
      );
    }
    ms = times[after - 1] + gap ~/ 2;
  }
  return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
}

/// Whether [relativePath] is the test folder, ignoring case and slashes at
/// either end (the same match MediaStore queries make).
bool _isTestFolder(String relativePath) =>
    relativePath.replaceAll(RegExp(r'^/+|/+$'), '').toLowerCase() ==
    testFolder.toLowerCase();

/// Sets the app up, runs [body], and always cleans up at the end (Done
/// editing on every test reel, the copy folders, the test reels, videos and
/// photos, the hooks, the watched folders). Everything after the hooks were
/// changed is inside the `try`, so a failure while setting up still cleans up.
Future<void> _scenario(
  PatrolIntegrationTester $,
  Future<void> Function(_Env env) body,
) async {
  final media = await TestMedia.start();
  await $.pumpWidget(
    ProviderScope(overrides: onboardedOverrides, child: const TakeTrayApp()),
  );
  final container = ProviderScope.containerOf($.tester.element(_app));
  final restoreFolders = await watchOnlyTestFolder(
    container.read(settingsRepositoryProvider),
  );
  final env = _Env(media: media, container: container);

  // The flow's own failure: reported after the clean-up, which runs anyway.
  (Object, StackTrace)? failure;
  try {
    // Nothing is ever started: intents are recorded, and every editor looks
    // installed. Both are put back by the clean-up.
    await env.editors.recordIntents(true);
    await env.editors.allInstalled();
    await env.copy.setThrottleMs(0);
    await body(env);
  } on Object catch (error, stack) {
    failure = (error, stack);
  }
  await _cleanUp(env, restoreFolders, failure: failure);
}

/// The end of the flow. Each step runs even when one before it threw, then
/// the first error is thrown: the flow's own [failure] when there is one, so
/// a clean-up error never hides it.
Future<void> _cleanUp(
  _Env env,
  Future<void> Function() restoreFolders, {
  (Object, StackTrace)? failure,
}) async {
  var first = failure;
  Future<void> step(String name, Future<void> Function() run) async {
    try {
      await run().timeout(const Duration(seconds: 60));
    } on Object catch (error, stack) {
      // The step's name and the error's type only (D-10).
      debugPrint('clean-up "$name" failed: ${error.runtimeType}');
      first ??= (error, stack);
    }
  }

  // Quick copies first: a copy still running (a failed flow) is stopped at
  // once, not after a long pause per chunk.
  await step('copy speed', () => env.copy.setThrottleMs(0));
  for (final reelId in List.of(env.reelIds)) {
    await step('done editing', () => _endEditing(env, reelId));
  }
  await step('copy folders empty', () async {
    var left = 0;
    for (final folder in env.folders) {
      // Both roots: a copy made under the old one would be a bug too.
      left += (await env.rowsIn(folder)).length;
      left += (await env.rowsInMovies(folder)).length;
    }
    if (left > 0) {
      throw TestFailure(
        '$left test copy file(s) are still in the copy folders: delete them '
        "from TakeTray Dev's storage screen (Settings, Storage used by VN "
        'copies)',
      );
    }
  });
  await step('reminder', () async {
    // The mirror no longer holds the reels: their reminders go from the shade.
    await env.container.read(backgroundSyncProvider).flush();
  });
  await step('test reels', () async {
    for (final reelId in env.reelIds) {
      await env.reels.delete(reelId);
    }
  });
  await step('test media', env.media.cleanUp);
  await step('editors hook', () async {
    await env.editors.recordIntents(false);
    await env.editors.clearInstalledOverride();
  });
  await step('watched folders', restoreFolders);
  if (first case (final error, final stack)) {
    Error.throwWithStackTrace(error, stack);
  }
}

/// Done editing on [reelId] through the app's own guarded delete: a copy that
/// still runs is stopped first (Done editing refuses a running one), and a
/// reel with no session needs nothing.
Future<void> _endEditing(_Env env, int reelId) async {
  final job = await env.copyBridge.current();
  if (job != null) {
    env.folders.add(job.folderName);
    if (job.reelId == reelId && job.state == CopyState.running) {
      await env.service.cancelCopy(job.jobId);
    }
  }
  if (await env.editState(reelId) != null) {
    await env.service.doneEditing(reelId);
  } else {
    // No session: a stopped or half-made copy job may still hold files.
    await env.service.beforeReelDelete(reelId);
  }
}

// ============================================================ finders

/// How many widgets [finder] matches now. Used instead of `expect(finder, …)`
/// so a failure prints a number, never the widgets (a tile could carry a name).
int _count(Finder finder) => finder.evaluate().length;

final Finder _dialog = find.byWidgetPredicate(
  (w) => w is TtDialog,
  description: 'TtDialog',
);

/// The editing banner of the reel's page (its key).
final Finder _banner = find.byKey(const ValueKey<String>('reel-edit-banner'));

/// [text] inside the editing banner.
Finder _inBanner(String text) =>
    find.descendant(of: _banner, matching: find.text(text));

/// The editor sheet's row of [editor] (its key); `null` is Other app….
Finder _editorRow(EditorApp? editor) =>
    find.byKey(ValueKey<String>('editor-row-${editor?.name ?? 'other'}'));

/// The editor sheet's title for every clip of [reel] (it is the every-clip
/// sheet, "Edit all 2 clips and 1 photo in…").
Finder _sheetTitle(_TestReel reel) => find.text(_sheetTitleText(reel));

String _sheetTitleText(_TestReel reel) => _l10n.editorSheetTitleAllWith(
  clipsAndPhotosText(_l10n, videos: reel.videoCount, photos: reel.photoCount),
);

/// The Back button of the screen of type [screen] (a `TtIconButton` named
/// "Back" inside it).
Finder _backButton(Type screen) => find.descendant(
  of: find.byType(screen),
  matching: find.byWidgetPredicate(
    (w) => w is TtIconButton && w.semanticLabel == _l10n.navBack,
    description: 'the Back button',
  ),
);

// ============================================================ steps

/// From the Reels tab, opens the page of [reel] and waits for its [items]
/// tiles.
Future<void> _openReel(
  PatrolIntegrationTester $,
  _TestReel reel, {
  int? items,
}) async {
  final count = items ?? reel.items;
  await tapWhenStill(
    $,
    find.descendant(
      of: find.byType(TtNavPill),
      matching: find.text(_l10n.navReels),
    ),
  );
  final card = reelCardOf(reel.name);
  await waitFor($, () => _count(card) == 1, what: "the test reel's card");
  await tapWhenStill($, card);
  await waitFor(
    $,
    () => _count(reelPageOf(reel.id, reel.name)) == 1,
    what: 'the page of the test reel',
  );
  await waitFor(
    $,
    () => _count(reelTiles()) == count,
    what: 'the $count tiles of the test reel',
  );
}

/// On a reel's page: **Edit video**; waits for the editor sheet of every clip
/// ("Edit all 2 clips and 1 photo in…").
Future<void> _editAll(PatrolIntegrationTester $, _TestReel reel) async {
  await tapWhenStill($, find.byType(TtFab));
  await waitFor(
    $,
    () => _count(_sheetTitle(reel)) == 1,
    what: 'the "${_sheetTitleText(reel)}" sheet',
  );
}

/// On the space screen: **Copy 2 clips and 1 photo** (the space is checked
/// first).
Future<void> _startCopy(PatrolIntegrationTester $, _TestReel reel) async {
  final start = find.widgetWithText(
    TtButton,
    _l10n.copyStartWith(
      clipsAndPhotosText(
        _l10n,
        videos: reel.videoCount,
        photos: reel.photoCount,
      ),
    ),
  );
  await waitFor(
    $,
    () => _count(start) == 1,
    what: 'the space screen with "Copy 2 clips and 1 photo"',
    timeout: const Duration(seconds: 60),
  );
  await tapWhenStill($, start);
}

/// A hold on the first widget [finder] finds, once it can be hit and has
/// stopped moving (a raw hold on a moving target is lost on the phone).
Future<void> _holdTile(PatrolIntegrationTester $, Finder finder) async {
  await waitFor(
    $,
    () => readyToTap(finder),
    what: 'a tile that can be held: $finder',
  );
  await waitForStill(
    $,
    () => [tapTarget($.tester, finder)],
    what: 'the tile to stop moving: $finder',
  );
  await $.tester.longPress(finder.first);
  await $.tester.pump();
}

/// In the reel picker (Move): the row of [to], then **Move** once it is on.
Future<void> _moveToReel(PatrolIntegrationTester $, _TestReel to) async {
  await waitFor(
    $,
    () => _count(find.text(_l10n.pickerTitleMove(1))) == 1,
    what: 'the "Move clip to" sheet',
  );
  await tapWhenStill($, reelPickRow(to.id));
  final move = find.descendant(
    of: find.widgetWithText(TtButton, _l10n.pickerMove),
    matching: find.byWidgetPredicate(
      (w) => w is ButtonStyleButton,
      description: 'the button',
    ),
  );
  await tapWhenStill($, move, enabled: true);
}

/// The Ready to edit question's **Not now** (or the Published one's), by its
/// title, tapped once the dialog has stopped sliding in.
Future<void> _answerMarkDialog(
  PatrolIntegrationTester $, {
  required String title,
  required String what,
}) async {
  await _waitForDialog($, title, what: what);
  await tapWhenStill(
    $,
    find.descendant(of: _dialog, matching: find.text(_l10n.markStatusNotNow)),
  );
  await waitFor(
    $,
    () => _count(_dialog) == 0,
    what: '$what to close on Not now',
  );
}

/// How long the copy engine pauses after each chunk in the split flow: the
/// photo's copy (one chunk) keeps running for this long after the send, so the
/// editor's round trip (about 3 s) ends while it still runs.
const int _slowCopyMs = 8000;

/// After CapCut's split send and the simulated return (R14-7, D-213): the
/// photo's copy still runs, so its progress screen opens when TakeTray comes
/// back; while the progress screen and then "Ready to add in CapCut" show,
/// the Ready to edit question is held (it is checked on every frame of the
/// wait, never asked over them); **Done** on the ready screen closes it, and
/// the question comes on the reel's page. It is answered with **Not now**.
Future<void> _expectCopyScreensHoldTheQuestion(
  PatrolIntegrationTester $,
  _TestReel reel,
) async {
  final question = readyQuestionOf(reel.name);
  Future<void> waitHolding(bool Function() done, {required String what}) =>
      waitFor(
        $,
        () {
          expect(
            _count(question),
            0,
            reason: 'the question is held while the copy screens are up',
          );
          return done();
        },
        what: what,
        timeout: const Duration(seconds: 90),
      );

  await waitHolding(
    () => _count(find.byType(CopyProgressScreen)) > 0,
    what: "the copy's progress screen to open on the return",
  );
  await waitHolding(
    () => _count(find.byType(CopyReadyScreen)) > 0,
    what: 'the progress screen to hand over to "Ready to add in CapCut"',
  );
  // Still held under the ready screen, a moment on.
  await expectNoReadyQuestion($, reel.name, within: const Duration(seconds: 1));
  expect(
    _count(find.byType(CopyReadyScreen)),
    1,
    reason: 'the ready screen is still up',
  );

  // Done is tapped without a blocking wait: each frame it is tried only when
  // it can be hit and was in the same place on the frame before, so a screen
  // over it can never hold the run for a whole timeout.
  final done = find.widgetWithText(TtButton, _l10n.copyDone);
  Rect? doneAt;
  var tappedDone = false;
  await waitFor($, () async {
    if (!tappedDone) {
      final at = readyToTap(done) ? tapTarget($.tester, done) : null;
      final still = at != null && at == doneAt;
      doneAt = at;
      if (still) {
        await $.tester.tap(done.first);
        await $.tester.pump();
        tappedDone = true;
      }
    }
    return tappedDone && _count(find.byType(CopyReadyScreen)) == 0;
  }, what: 'Done on "Ready to add in CapCut" (tapped once it stands still)');
  await _answerMarkDialog(
    $,
    title: _l10n.markStatusTitle(reel.name, _l10n.statusReady),
    what: "the Ready to edit question once the reel's page is back",
  );
  await waitFor(
    $,
    () =>
        _count(_dialog) == 0 &&
        _count(find.byType(CopyProgressScreen)) == 0 &&
        _count(find.byType(CopyReadyScreen)) == 0 &&
        _count(reelPageOf(reel.id, reel.name)) == 1 &&
        _count(_banner) == 1,
    what: "the reel's page with its banner and nothing over it",
  );
}

/// Done editing from the reel page's banner, a check that the session ended,
/// then the Published question (Not now). With copies the question is "Have
/// you exported your video?" and its button **Delete copies**; without, "Done
/// editing {name}?" and **Done editing**.
Future<void> _doneEditing(
  PatrolIntegrationTester $,
  _Env env,
  _TestReel reel, {
  required bool withCopies,
}) async {
  await tapWhenStill($, _inBanner(_l10n.reelDoneEditing));
  await _waitForDialog(
    $,
    withCopies
        ? _l10n.doneEditingExportedTitle
        : _l10n.doneEditingTitle(reel.name),
    what: 'the Done editing question',
  );
  await tapWhenStill(
    $,
    find.descendant(
      of: _dialog,
      matching: find.text(
        withCopies ? _l10n.doneEditingDeleteCopies : _l10n.reelDoneEditing,
      ),
    ),
  );
  await waitFor(
    $,
    () => _count(_banner) == 0,
    what: 'the editing banner to go after Done editing',
  );
  expect(
    await env.editState(reel.id) == null,
    isTrue,
    reason: 'the session ended',
  );
  await _answerMarkDialog(
    $,
    title: _l10n.markStatusTitle(reel.name, _l10n.statusPublished),
    what: 'the Published question',
  );
}

/// Waits for a dialog titled [title], not asking about a name in its message.
Future<void> _waitForDialog(
  PatrolIntegrationTester $,
  String title, {
  required String what,
  Duration timeout = const Duration(seconds: 30),
}) => waitFor(
  $,
  () => _count(find.descendant(of: _dialog, matching: find.text(title))) == 1,
  what: what,
  timeout: timeout,
);

/// What the recorder holds, waiting (at most 15 s) until it holds something.
/// Each take empties it, so this returns the first non-empty take.
Future<List<RecordedIntent>> _takeIntents(
  PatrolIntegrationTester $,
  _Env env, {
  required String what,
}) async {
  final taken = <RecordedIntent>[];
  await waitFor(
    $,
    () async {
      taken.addAll(await env.editors.takeRecordedIntents());
      return taken.isNotEmpty;
    },
    what: what,
    timeout: const Duration(seconds: 15),
  );
  return taken;
}
