import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/data/database/app_database.dart';
import 'package:taketray/data/editors/edit_session_service.dart';
import 'package:taketray/data/media/clip_time.dart';
import 'package:taketray/data/repositories/edit_sessions_repository.dart';
import 'package:taketray/data/repositories/phone_state_repository.dart';
import 'package:taketray/data/repositories/reels_repository.dart';
import 'package:taketray/domain/models/clip_ref.dart';
import 'package:taketray/domain/models/copy_root.dart';
import 'package:taketray/domain/models/edit_copy.dart';
import 'package:taketray/domain/models/edit_session.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/domain/rules/space_check.dart';
import 'package:taketray/platform/copy_bridge.dart';
import 'package:taketray/platform/editors_bridge.dart';

import '../../support/fake_copy_bridge.dart';
import '../../support/fake_editors_bridge.dart';
import '../../support/reel_videos.dart';
import '../../support/vm_harness.dart';

/// The copy names of the default test videos: shot at 09:`id` UTC on
/// 2026-10-28, named in the phone's zone (UTC) unless a test says otherwise.
String nameOf(int videoId, {int hour = 9, String ext = 'mp4'}) =>
    '2026-10-28_${hour.toString().padLeft(2, '0')}-'
    '${videoId.toString().padLeft(2, '0')}-00.$ext';

late VmHarness h;
late FakeEditorsBridge editors;
late FakeCopyBridge copy;
late EditSessionsRepository sessions;
late ReelsRepository reels;
late EditSessionService service;

EditSessionService make({
  EditorsBridge? editorsBridge,
  CopyBridge? copyBridge,
}) {
  final made = EditSessionService(
    sessions,
    h.media.clips,
    reels,
    h.media.phoneState,
    editorsBridge ?? editors,
    copyBridge ?? copy,
    ClipTimeService(h.bridge),
    h.media.clock,
  );
  addTearDown(made.dispose);
  return made;
}

/// A new process: the engine has no job (`current()` is null) but the
/// folder's rows are still on the phone, and the service is new.
EditSessionService restart() {
  final old = copy;
  copy = FakeCopyBridge();
  for (final root in CopyRoot.values) {
    copy.foldersIn(root).addAll(old.foldersIn(root));
  }
  return service = make();
}

CopiedFile copied(int clipId, int copyId, String fileName, {int size = 10}) =>
    CopiedFile(
      clipId: clipId,
      copyMediaStoreId: copyId,
      fileName: fileName,
      sizeBytes: size,
      copiedAt: DateTime.utc(2026, 10, 30, 11),
    );

/// The engine reports [files] as copied so far for the job it holds.
CopyJob progress(
  List<CopiedFile> files, {
  CopyState state = CopyState.running,
}) {
  final next = copy.job!.copyWith(
    copied: files,
    done: files.length,
    state: state,
  );
  copy.emit(next);
  return next;
}

Future<List<EditCopy>> copiesOf(int reelId) => sessions.copiesOf(reelId);

Future<Set<int>> copyIdsOf(int reelId) async => {
  for (final c in await copiesOf(reelId)) c.copyMediaStoreId,
};

Future<int> reel(String name) async => (await reels.create(name)).id;

/// Saves videos [videoIds] (MediaStore ids, shot at 09:`id`) into [reelId].
Future<List<int>> clipsIn(
  int reelId,
  List<int> videoIds, {
  String? zoneId,
  Map<int, DateTime> shot = const {},
}) => putInReel(h, reelId, [
  for (final id in videoIds) reelVideo(id, shot: shot[id]),
], zoneId: zoneId);

Future<ClipRef> refOf(int clipId) async =>
    ClipRef.of(await h.media.clip(clipId));

Future<void> recordCopy(int reelId, int clipId, int copyId, String name) =>
    sessions.recordCopies([
      EditCopy(
        reelId: reelId,
        clipId: clipId,
        copyMediaStoreId: copyId,
        fileName: name,
        sizeBytes: 100,
        copiedAt: DateTime.utc(2026, 10, 29),
      ),
    ]);

/// Plans and starts a VN copy of [clipIds] of [reelId]; returns the job id.
Future<String> startVn(int reelId, List<int> clipIds) async => await service
    .startCopy(await service.planCopy(reelId, EditorApp.vn, clipIds));

/// A copy bridge whose `clear` is ignored [ignored] times, as the engine does
/// for a job that is still deleting its copies.
class _StubbornClear extends FakeCopyBridge {
  int ignored = 0;

  @override
  Future<void> clear(String jobId) async {
    if (ignored > 0) {
      ignored--;
      calls.add('clear:ignored');
      return;
    }
    return await super.clear(jobId);
  }
}

/// An editors bridge that reads the edit state when the share happens.
class _ShareSpy extends FakeEditorsBridge {
  _ShareSpy(this.reelId);

  final int reelId;
  EditState? atSend;

  @override
  Future<SendResult> sendTo(String packageName, List<ClipRef> clips) async {
    atSend = await sessions.editState(reelId);
    return await super.sendTo(packageName, clips);
  }
}

/// A service that notes each time CapCut is given videos and photos together:
/// the seam Task 10 fills (D-206).
class _CapCutMixedSpy extends EditSessionService {
  _CapCutMixedSpy(this.hits)
    : super(
        sessions,
        h.media.clips,
        reels,
        h.media.phoneState,
        editors,
        copy,
        ClipTimeService(h.bridge),
        h.media.clock,
      );

  final List<List<ClipRef>> hits;

  @override
  Future<SendResult> sendMixedToCapCut(List<ClipRef> clips) {
    hits.add(clips);
    return super.sendMixedToCapCut(clips);
  }
}

/// A service whose CapCut seam throws, as a bug in it would.
class _ThrowingCapCutSeam extends EditSessionService {
  _ThrowingCapCutSeam()
    : super(
        sessions,
        h.media.clips,
        reels,
        h.media.phoneState,
        editors,
        copy,
        ClipTimeService(h.bridge),
        h.media.clock,
      );

  int calls = 0;

  @override
  Future<SendResult> sendMixedToCapCut(List<ClipRef> clips) async {
    calls++;
    throw StateError('seam bug');
  }
}

/// A copy bridge that reads the saved plan when the job starts.
class _PlanSpy extends FakeCopyBridge {
  CopyJobPlan? planAtStart;
  bool readAtStart = false;

  @override
  Future<void> start(CopyRequest request) async {
    planAtStart = await h.media.phoneState.copyJobPlan();
    readAtStart = true;
    return await super.start(request);
  }
}

/// An editors bridge whose `deleteCopies` waits for [gate].
class _GatedEditors extends FakeEditorsBridge {
  Completer<void>? gate;

  @override
  Future<DeleteReport> deleteCopies(List<CopyFileRef> refs) async {
    final g = gate;
    if (g != null) {
      calls.add('deleteCopies:waiting');
      await g.future;
    }
    return await super.deleteCopies(refs);
  }
}

/// An editors bridge whose `existingCopies` throws a plain `StateError`
/// instead of a platform error (a bug, not the phone).
class _ThrowingExisting extends FakeEditorsBridge {
  @override
  Future<Set<int>> existingCopies(List<CopyFileRef> refs) async {
    calls.add('existingCopies');
    throw StateError('boom');
  }
}

void main() {
  setUp(() {
    h = reelHarness();
    editors = FakeEditorsBridge();
    copy = FakeCopyBridge();
    sessions = EditSessionsRepository(h.media.db, h.media.clock);
    reels = ReelsRepository(h.media.db, h.media.clock);
    service = make();
  });

  group('editorChoices', () {
    test('every editor in order, installed or not, with the icon of an '
        'installed one, asked at editorIconPx', () async {
      final png = Uint8List.fromList([1, 2, 3]);
      editors
        ..installed = {
          EditorApp.capcut.packageName: true,
          EditorApp.vn.packageName: true,
        }
        ..icons = {EditorApp.capcut.packageName: png};

      expect(await service.editorChoices(), [
        EditorChoice(editor: EditorApp.capcut, installed: true, icon: png),
        const EditorChoice(editor: EditorApp.edits, installed: false),
        const EditorChoice(editor: EditorApp.vn, installed: true),
      ]);
      expect(editorIconPx, 144);
    });
  });

  group('sendOriginals', () {
    test('sends the live clips in shooting order; a missing clip is left '
        'out and not counted, a gone id is dropped', () async {
      final goa = await reel('Goa');
      final [late, early, missing] = await clipsIn(goa, [5, 1, 3]);
      await flagForTest(h, {missing}, missing: true);

      final outcome = await service.sendOriginals(goa, EditorApp.capcut, [
        late,
        missing,
        9999,
        early,
      ]);

      expect(outcome, const SendOutcome(SendResult.sent, 2));
      expect(editors.sent.single.$1, EditorApp.capcut.packageName);
      expect(editors.sent.single.$2, [await refOf(early), await refOf(late)]);
      final state = (await sessions.editState(goa))!;
      expect(state.sentIds, {early, late});
    });

    group('photos in a share (D-206)', () {
      test('a refusing editor: the videos shared, the photos copied into the '
          'session folder, one call (D-207)', () async {
        final goa = await reel('Goa');
        final [late, early] = await clipsIn(goa, [5, 1]);
        final [photo] = await putPhotosInReel(h, goa, [
          reelPhoto(3, shot: DateTime.utc(2026, 10, 28, 9, 3)),
        ]);

        final outcome = await service.sendOriginals(goa, EditorApp.capcut, [
          late,
          photo,
          early,
        ]);

        // One share, of the videos only, in shooting order.
        expect(editors.sent, hasLength(1));
        expect(editors.sent.single.$1, EditorApp.capcut.packageName);
        expect(editors.sent.single.$2, [await refOf(early), await refOf(late)]);
        expect(editors.calls, isNot(contains('shareWithChooser')));
        // The photo is copied into the session's folder, in the same call:
        // the D-129 add-later path.
        final session = (await sessions.sessionOf(goa))!;
        expect(session.editor, EditorApp.capcut);
        expect(session.root, CopyRoot.pictures);
        final start = copy.starts.single;
        expect(start.folderName, session.folderName);
        expect(start.root, CopyRoot.pictures);
        expect([for (final i in start.items) i.clipId], [photo]);
        expect(start.items.single.fileName, nameOf(3, ext: 'jpg'));
        expect(start.items.single.source, await refOf(photo));
        // Its plan is CapCut's and did not start the session, so the
        // progress screen ends on "Ready to add in CapCut" (D-129).
        expect(await service.jobContext(start.jobId), (
          editor: EditorApp.capcut,
          startedSession: false,
        ));
        // The videos count as sent; the photo is a copy, not "sent".
        expect(
          outcome,
          SendOutcome(
            SendResult.sent,
            2,
            photoCopies: PhotoCopies.asCopies,
            photoCopyCount: 1,
            photoCopyJobId: start.jobId,
            photoCopyRoot: CopyRoot.pictures,
          ),
        );
        expect(outcome.sentPhotos, 0);
        expect((await sessions.editState(goa))!.sentIds, {early, late});
        // The copy is recorded like any add-later copy, and Done editing
        // deletes it.
        await service.applyJob(
          progress([
            copied(photo, 701, nameOf(3, ext: 'jpg')),
          ], state: CopyState.finished),
        );
        await service.finishJob(start.jobId);
        expect(await copyIdsOf(goa), {701});
        editors.existing = {701};
        await service.doneEditing(goa);
        expect(editors.deleteAsked.last.single.mediaStoreId, 701);
        expect(editors.deleteAsked.last.single.root, CopyRoot.pictures);
        expect(await sessions.sessionOf(goa), isNull);
      });

      test('a refusing editor with no space for the photos: the videos stay '
          'sent; photoCopyJobId null', () async {
        final goa = await reel('Goa');
        final [video] = await clipsIn(goa, [1]);
        final [p2, p3] = await putPhotosInReel(h, goa, [
          reelPhoto(2),
          reelPhoto(3),
        ]);
        // One byte short of the photos and the reserve.
        editors.bytesFree = 3002 + 3003 + copyReserveBytes - 1;

        final outcome = await service.sendOriginals(goa, EditorApp.capcut, [
          video,
          p2,
          p3,
        ]);

        expect(
          outcome,
          const SendOutcome(
            SendResult.sent,
            1,
            photoCopies: PhotoCopies.notCopied,
            photoCopyCount: 2,
          ),
        );
        expect(outcome.photoCopyJobId, isNull);
        expect(editors.sent.single.$2, [await refOf(video)]);
        expect(copy.starts, isEmpty);
        expect(await h.media.phoneState.copyJobPlan(), isNull);
        // The hand-off is not taken back: the session and the sent video
        // stay, and the photos are new clips to add later.
        final state = (await sessions.editState(goa))!;
        expect(state.session.editor, EditorApp.capcut);
        expect(state.sentIds, {video});
        expect(state.copies, isEmpty);
      });

      test(
        'another copy job holds the plan (CopyBusy): the videos stay '
        'sent, the photos are not copied, the other job is untouched',
        () async {
          final trip = await reel('Trip');
          final [other] = await clipsIn(trip, [7]);
          final held = await startVn(trip, [other]);
          final goa = await reel('Goa');
          final [video] = await clipsIn(goa, [1]);
          final [photo] = await putPhotosInReel(h, goa, [reelPhoto(2)]);

          final outcome = await service.sendOriginals(goa, EditorApp.capcut, [
            video,
            photo,
          ]);

          expect(
            outcome,
            const SendOutcome(
              SendResult.sent,
              1,
              photoCopies: PhotoCopies.notCopied,
              photoCopyCount: 1,
            ),
          );
          expect(copy.starts, hasLength(1));
          expect((await h.media.phoneState.copyJobPlan())!.jobId, held);
          expect((await sessions.editState(goa))!.sentIds, {video});
        },
      );

      for (final (what, fail) in [
        ('the copy engine fails to start', () => copy.failNext('start')),
        ('planning the copy throws', () => editors.failNext('freeBytes')),
      ]) {
        test('the photo copy fails after the video share went ($what): the '
            'user is told, nothing is taken back, no plan is left', () async {
          final goa = await reel('Goa');
          final [video] = await clipsIn(goa, [1]);
          final [photo] = await putPhotosInReel(h, goa, [reelPhoto(2)]);
          fail();

          final outcome = await service.sendOriginals(goa, EditorApp.capcut, [
            video,
            photo,
          ]);

          expect(
            outcome,
            const SendOutcome(
              SendResult.sent,
              1,
              photoCopies: PhotoCopies.notCopied,
              photoCopyCount: 1,
            ),
          );
          expect(editors.sent.single.$2, [await refOf(video)]);
          expect(await h.media.phoneState.copyJobPlan(), isNull);
          final state = (await sessions.editState(goa))!;
          expect(state.session.editor, EditorApp.capcut);
          expect(state.sentIds, {video});
          expect(state.copies, isEmpty);
          // The queue goes on: the photo can be added later.
          final plan = await service
              .planCopy(goa, EditorApp.capcut, [photo])
              .timeout(const Duration(seconds: 5));
          expect(plan.clipIds, [photo]);
          expect(plan.startsSession, isFalse);
        });
      }

      test('an edit from before the update (Movies, R13-15): the videos are '
          'shared and the photos left out, counted for the words', () async {
        final old = await reel('Old');
        final [video] = await clipsIn(old, [1]);
        final [p2, p3] = await putPhotosInReel(h, old, [
          reelPhoto(2),
          reelPhoto(3),
        ]);
        await sessions.startSession(old, EditorApp.capcut, 'Old');

        final outcome = await service.sendOriginals(old, EditorApp.capcut, [
          video,
          p2,
          p3,
        ]);

        expect(
          outcome,
          const SendOutcome(
            SendResult.sent,
            1,
            photoCopies: PhotoCopies.leftOut,
            photoCopyCount: 2,
          ),
        );
        expect(editors.sent.single.$2, [await refOf(video)]);
        expect(copy.starts, isEmpty);
        expect((await sessions.editState(old))!.sentIds, {video});
      });

      test('photos already in the folder: nothing new to copy, the snack '
          'still points to them', () async {
        final goa = await reel('Goa');
        final [video] = await clipsIn(goa, [1]);
        final [photo] = await putPhotosInReel(h, goa, [reelPhoto(2)]);
        await sessions.startSession(
          goa,
          EditorApp.capcut,
          'Goa',
          root: CopyRoot.pictures,
        );
        await recordCopy(goa, photo, 601, nameOf(2, ext: 'jpg'));
        editors.existing = {601};

        final outcome = await service.sendOriginals(goa, EditorApp.capcut, [
          video,
          photo,
        ]);

        expect(
          outcome,
          const SendOutcome(
            SendResult.sent,
            1,
            photoCopies: PhotoCopies.asCopies,
            photoCopyCount: 1,
            photoCopyRoot: CopyRoot.pictures,
          ),
        );
        expect(copy.starts, isEmpty);
        expect(await copyIdsOf(goa), {601});
      });

      test('no deadlock on the serial queue: the send, its photo copy and '
          'a call queued behind them all end (F15)', () async {
        final goa = await reel('Goa');
        final [video] = await clipsIn(goa, [1]);
        final [photo] = await putPhotosInReel(h, goa, [reelPhoto(2)]);
        editors.hold('sendTo');

        final sending = service.sendOriginals(goa, EditorApp.capcut, [
          video,
          photo,
        ]);
        await pumpEventQueue();
        final queued = service.verifyCopies(goa);
        editors.release('sendTo');

        // A deadlock fails here with a TimeoutException instead of hanging.
        const limit = Duration(seconds: 5);
        final outcome = await sending.timeout(limit);
        await queued.timeout(limit);
        expect(outcome.photoCopies, PhotoCopies.asCopies);
        expect(outcome.photoCopyJobId, copy.starts.single.jobId);
        await service.verifyCopies(goa).timeout(limit);
      });

      test('a double tap: one share and one photo copy', () async {
        final goa = await reel('Goa');
        final [video] = await clipsIn(goa, [1]);
        final [photo] = await putPhotosInReel(h, goa, [reelPhoto(2)]);

        final first = service.sendOriginals(goa, EditorApp.capcut, [
          video,
          photo,
        ]);
        final second = service.sendOriginals(goa, EditorApp.capcut, [
          photo,
          video,
        ]);

        expect(await second, await first);
        expect(editors.sent, hasLength(1));
        expect(copy.starts, hasLength(1));
      });

      test('the share throws: the session is taken back, no copy starts, '
          'the error passes on (characterization)', () async {
        final goa = await reel('Goa');
        final [video] = await clipsIn(goa, [1]);
        final [photo] = await putPhotosInReel(h, goa, [reelPhoto(2)]);
        editors.failNext('sendTo');

        await expectLater(
          service.sendOriginals(goa, EditorApp.capcut, [video, photo]),
          throwsA(isA<PlatformException>()),
        );
        expect(await sessions.sessionOf(goa), isNull);
        expect(copy.starts, isEmpty);
        expect(await h.media.phoneState.copyJobPlan(), isNull);
      });

      test('the split logs counts and ids only: no reel, folder or file '
          'name (D-10)', () async {
        final logs = captureLogs();
        final goa = await reel('Secret Goa');
        final [video] = await clipsIn(goa, [1]);
        final [p2, p3] = await putPhotosInReel(h, goa, [
          reelPhoto(2),
          reelPhoto(3),
        ]);
        await service.sendOriginals(goa, EditorApp.capcut, [video, p2]);
        // The first job's plan is still saved: CopyBusy, the warning line.
        await service.sendOriginals(goa, EditorApp.capcut, [video, p3]);
        final old = await reel('Secret Old');
        final [v4] = await clipsIn(old, [4]);
        final [p5] = await putPhotosInReel(h, old, [reelPhoto(5)]);
        await sessions.startSession(old, EditorApp.capcut, 'Secret Old');
        await service.sendOriginals(old, EditorApp.capcut, [v4, p5]);

        final text = logs.map((r) => '${r.message} ${r.error}').join('\n');
        expect(text, contains('photos go as copies'));
        expect(text, contains('failed: CopyBusy'));
        expect(text, contains('photos left out'));
        expect(text, isNot(contains('Secret')));
        expect(text, isNot(contains('IMG-')));
        expect(text, isNot(contains('.jpg')));
        expect(text, isNot(contains('content://')));
      });

      test('SendOutcome equality, hashCode and toString include the photo '
          'copies, with ids and counts only', () {
        const a = SendOutcome(
          SendResult.sent,
          8,
          photoCopies: PhotoCopies.asCopies,
          photoCopyCount: 2,
          photoCopyJobId: '4-99',
          photoCopyRoot: CopyRoot.pictures,
        );
        const same = SendOutcome(
          SendResult.sent,
          8,
          photoCopies: PhotoCopies.asCopies,
          photoCopyCount: 2,
          photoCopyJobId: '4-99',
          photoCopyRoot: CopyRoot.pictures,
        );
        expect(a, same);
        expect(a.hashCode, same.hashCode);
        for (final other in const [
          SendOutcome(
            SendResult.sent,
            8,
            photoCopies: PhotoCopies.notCopied,
            photoCopyCount: 2,
            photoCopyJobId: '4-99',
            photoCopyRoot: CopyRoot.pictures,
          ),
          SendOutcome(
            SendResult.sent,
            8,
            photoCopies: PhotoCopies.asCopies,
            photoCopyCount: 3,
            photoCopyJobId: '4-99',
            photoCopyRoot: CopyRoot.pictures,
          ),
          SendOutcome(
            SendResult.sent,
            8,
            photoCopies: PhotoCopies.asCopies,
            photoCopyCount: 2,
            photoCopyJobId: '4-98',
            photoCopyRoot: CopyRoot.pictures,
          ),
          SendOutcome(
            SendResult.sent,
            8,
            photoCopies: PhotoCopies.asCopies,
            photoCopyCount: 2,
            photoCopyJobId: '4-99',
            photoCopyRoot: CopyRoot.movies,
          ),
        ]) {
          expect(a, isNot(other));
        }
        expect(
          a.toString(),
          'SendOutcome(sent, 8, photos asCopies: 2, job 4-99, pictures)',
        );
        expect(
          const SendOutcome(SendResult.sent, 2).photoCopies,
          PhotoCopies.none,
        );
      });

      test('Edits gets the same single mixed share', () async {
        final goa = await reel('Goa');
        final [video] = await clipsIn(goa, [1]);
        final [photo] = await putPhotosInReel(h, goa, [reelPhoto(2)]);

        final outcome = await service.sendOriginals(goa, EditorApp.edits, [
          video,
          photo,
        ]);

        expect(outcome, const SendOutcome(SendResult.sent, 2, sentPhotos: 1));
        expect(editors.sent.single.$2, [
          await refOf(video),
          await refOf(photo),
        ]);
        // Edits keeps every item of a mixed share: no copies (D-207).
        expect(copy.starts, isEmpty);
        expect(outcome.photoCopies, PhotoCopies.none);
      });

      test('photos only: one share of the photos, all counted as photos '
          '(CapCut takes image/* alone, R13-14)', () async {
        final goa = await reel('Goa');
        final [a, b] = await putPhotosInReel(h, goa, [
          reelPhoto(1),
          reelPhoto(2),
        ]);

        final outcome = await service.sendOriginals(goa, EditorApp.capcut, [
          b,
          a,
        ]);

        expect(outcome, const SendOutcome(SendResult.sent, 2, sentPhotos: 2));
        expect(editors.sent.single.$2, [await refOf(a), await refOf(b)]);
        expect(editors.sent.single.$2.every((c) => c.isPhoto), isTrue);
        // Photos alone are one image/* share, never copies (R13-14).
        expect(copy.starts, isEmpty);
        expect((await sessions.editState(goa))!.sentIds, {a, b});
      });

      test('videos only: sentPhotos 0, as before', () async {
        final goa = await reel('Goa');
        final ids = await clipsIn(goa, [1, 2]);

        final outcome = await service.sendOriginals(goa, EditorApp.capcut, ids);

        expect(outcome, const SendOutcome(SendResult.sent, 2));
        expect(outcome.sentPhotos, 0);
      });

      test('a missing photo is not sent or counted', () async {
        final goa = await reel('Goa');
        final [video] = await clipsIn(goa, [1]);
        final [gone, kept] = await putPhotosInReel(h, goa, [
          reelPhoto(2),
          reelPhoto(3),
        ]);
        await flagForTest(h, {gone}, missing: true);

        final outcome = await service.sendOriginals(goa, EditorApp.edits, [
          video,
          gone,
          kept,
        ]);

        expect(outcome, const SendOutcome(SendResult.sent, 2, sentPhotos: 1));
        expect(editors.sent.single.$2, [await refOf(video), await refOf(kept)]);
        expect((await sessions.editState(goa))!.sentIds, {video, kept});
      });

      test('only missing photos: nothing is written or shared', () async {
        final goa = await reel('Goa');
        final [gone] = await putPhotosInReel(h, goa, [reelPhoto(2)]);
        await flagForTest(h, {gone}, missing: true);

        final outcome = await service.sendOriginals(goa, EditorApp.capcut, [
          gone,
        ]);

        expect(outcome, const SendOutcome(SendResult.failed, 0));
        expect(editors.sent, isEmpty);
        expect(await sessions.sessionOf(goa), isNull);
      });

      test('a failed share counts no photos', () async {
        final goa = await reel('Goa');
        final [video] = await clipsIn(goa, [1]);
        final [photo] = await putPhotosInReel(h, goa, [reelPhoto(2)]);
        editors.sendResult = SendResult.notInstalled;

        final outcome = await service.sendOriginals(goa, EditorApp.edits, [
          video,
          photo,
        ]);

        expect(outcome, const SendOutcome(SendResult.notInstalled, 0));
        expect(outcome.sentPhotos, 0);
      });

      test('SendOutcome equality and hashCode include sentPhotos', () {
        const a = SendOutcome(SendResult.sent, 3, sentPhotos: 1);
        const same = SendOutcome(SendResult.sent, 3, sentPhotos: 1);
        const other = SendOutcome(SendResult.sent, 3, sentPhotos: 2);
        expect(a, same);
        expect(a.hashCode, same.hashCode);
        expect(a, isNot(other));
        expect(a, isNot(const SendOutcome(SendResult.sent, 3)));
        expect(a.toString(), 'SendOutcome(sent, 3, photos: 1)');
      });

      group('the CapCut seam for videos and photos together (Task 10)', () {
        late List<List<ClipRef>> hits;
        late int goa;
        late List<int> videos;
        late List<int> photos;

        setUp(() async {
          hits = [];
          service = _CapCutMixedSpy(hits);
          addTearDown(service.dispose);
          goa = await reel('Goa');
          videos = await clipsIn(goa, [1, 2]);
          photos = await putPhotosInReel(h, goa, [reelPhoto(3), reelPhoto(4)]);
        });

        test('CapCut with videos and photos goes through the seam, with '
            'the clips in shooting order', () async {
          final outcome = await service.sendOriginals(goa, EditorApp.capcut, [
            photos[0],
            videos[1],
            videos[0],
          ]);

          expect(hits, hasLength(1));
          expect(hits.single, [
            await refOf(videos[0]),
            await refOf(videos[1]),
            await refOf(photos[0]),
          ]);
          // The seam shares the videos alone; the photo goes as a copy.
          expect(editors.sent, hasLength(1));
          expect(editors.sent.single.$2, [
            await refOf(videos[0]),
            await refOf(videos[1]),
          ]);
          expect(copy.starts.single.items.single.clipId, photos[0]);
          expect(outcome.result, SendResult.sent);
          expect(outcome.sentCount, 2);
          expect(outcome.sentPhotos, 0);
          expect(outcome.photoCopies, PhotoCopies.asCopies);
        });

        test('videos only, photos only and Edits never touch it', () async {
          await service.sendOriginals(goa, EditorApp.capcut, videos);
          await service.sendOriginals(goa, EditorApp.capcut, photos);
          await service.sendOriginals(goa, EditorApp.capcut, [
            videos[0],
            photos[0],
          ]);
          expect(hits, hasLength(1));
          await service.sendOriginals(goa, EditorApp.capcut, [videos[1]]);
          expect(hits, hasLength(1));
        });

        test('Edits with both never touches it', () async {
          final trip = await reel('Trip');
          final [video] = await clipsIn(trip, [7]);
          final [photo] = await putPhotosInReel(h, trip, [reelPhoto(8)]);

          await service.sendOriginals(trip, EditorApp.edits, [video, photo]);

          expect(hits, isEmpty);
          expect(editors.sent, hasLength(1));
        });

        test(
          'a seam that fails takes back the session, like any share',
          () async {
            editors.sendResult = SendResult.failed;

            final outcome = await service.sendOriginals(goa, EditorApp.capcut, [
              videos[0],
              photos[0],
            ]);

            expect(hits, hasLength(1));
            expect(outcome, const SendOutcome(SendResult.failed, 0));
            expect(await sessions.sessionOf(goa), isNull);
            // A share that did not go copies no photo.
            expect(copy.starts, isEmpty);
            expect(await h.media.phoneState.copyJobPlan(), isNull);
          },
        );

        test('a seam that throws takes back the session and passes the '
            'error on; no photo is copied', () async {
          final throwing = _ThrowingCapCutSeam();
          service = throwing;
          addTearDown(throwing.dispose);

          await expectLater(
            service.sendOriginals(goa, EditorApp.capcut, [
              videos[0],
              photos[0],
            ]),
            throwsStateError,
          );
          expect(throwing.calls, 1);
          expect(await sessions.sessionOf(goa), isNull);
          expect(copy.starts, isEmpty);
          expect(await h.media.phoneState.copyJobPlan(), isNull);
        });

        test('a seam that throws in a session that was there keeps it and '
            'its earlier sent rows', () async {
          await service.sendOriginals(goa, EditorApp.capcut, [videos[0]]);
          final session = (await sessions.sessionOf(goa))!;
          final throwing = _ThrowingCapCutSeam();
          service = throwing;
          addTearDown(throwing.dispose);

          await expectLater(
            service.sendOriginals(goa, EditorApp.capcut, [
              videos[1],
              photos[0],
            ]),
            throwsStateError,
          );
          expect(await sessions.sessionOf(goa), session);
          expect((await sessions.editState(goa))!.sentIds, {videos[0]});
          expect(copy.starts, isEmpty);
        });
      });
    });

    test('writes the session (editor, folder from safeFolderName and the '
        'folders on disk) and the sent rows before the share', () async {
      final trip = await reel('London/Paris');
      final ids = await clipsIn(trip, [1, 2]);
      final spy = _ShareSpy(trip)..folderNames = ['london-paris'];
      service = make(editorsBridge: spy);

      await service.sendOriginals(trip, EditorApp.edits, ids);

      final at = spy.atSend!;
      expect(at.session.editor, EditorApp.edits);
      expect(at.session.folderName, 'London-Paris (2)');
      expect(at.sentIds, ids.toSet());
      expect(
        spy.calls.indexOf('copyFolderNames'),
        lessThan(spy.calls.indexOf('sendTo')),
      );
    });

    for (final result in [SendResult.notInstalled, SendResult.failed]) {
      test(
        '${result.name} rolls back the session and the sent rows it made',
        () async {
          final goa = await reel('Goa');
          final ids = await clipsIn(goa, [1, 2]);
          editors.sendResult = result;

          final outcome = await service.sendOriginals(
            goa,
            EditorApp.capcut,
            ids,
          );

          expect(outcome, SendOutcome(result, 0));
          expect(await sessions.editState(goa), isNull);
        },
      );
    }

    test('a share that throws rolls back the same way and rethrows', () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1]);
      editors.failNext('sendTo');

      await expectLater(
        service.sendOriginals(goa, EditorApp.capcut, ids),
        throwsA(isA<PlatformException>()),
      );
      expect(await sessions.editState(goa), isNull);
    });

    test('no live clip (all missing or gone) sends nothing and writes '
        'nothing: failed with sentCount 0', () async {
      final goa = await reel('Goa');
      final [a] = await clipsIn(goa, [1]);
      await flagForTest(h, {a}, missing: true);

      final outcome = await service.sendOriginals(goa, EditorApp.capcut, [
        a,
        9999,
      ]);

      expect(outcome, const SendOutcome(SendResult.failed, 0));
      expect(editors.calls, isNot(contains('sendTo')));
      expect(await sessions.editState(goa), isNull);
    });

    test('VN throws StateError and writes nothing', () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1]);

      await expectLater(
        service.sendOriginals(goa, EditorApp.vn, ids),
        throwsStateError,
      );
      expect(editors.sent, isEmpty);
      expect(await sessions.editState(goa), isNull);
    });

    test("a reel in another editor's session throws StateError and changes "
        'nothing', () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1]);
      await sessions.startSession(goa, EditorApp.vn, 'Goa');

      await expectLater(
        service.sendOriginals(goa, EditorApp.capcut, ids),
        throwsStateError,
      );
      expect(editors.sent, isEmpty);
      expect((await sessions.editState(goa))!.sentIds, isEmpty);
    });

    test('a session of the same editor gets sent rows only; a failed share '
        "rolls back only this call's new rows", () async {
      final goa = await reel('Goa');
      final [a, b, c] = await clipsIn(goa, [1, 2, 3]);
      await service.sendOriginals(goa, EditorApp.capcut, [a, b]);
      final session = (await sessions.sessionOf(goa))!;

      h.media.clock.advance(const Duration(hours: 1));
      expect(
        await service.sendOriginals(goa, EditorApp.capcut, [c]),
        const SendOutcome(SendResult.sent, 1),
      );
      expect(await sessions.sessionOf(goa), session);
      expect((await sessions.editState(goa))!.sentIds, {a, b, c});

      final [d] = await clipsIn(goa, [4]);
      editors.sendResult = SendResult.failed;
      final failed = await service.sendOriginals(goa, EditorApp.capcut, [b, d]);

      expect(failed, const SendOutcome(SendResult.failed, 0));
      expect(await sessions.sessionOf(goa), session);
      expect((await sessions.editState(goa))!.sentIds, {a, b, c});
    });

    test('a double call sends once (single-flight per reel)', () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1, 2]);

      final first = service.sendOriginals(goa, EditorApp.capcut, ids);
      final second = service.sendOriginals(goa, EditorApp.capcut, ids);

      expect(await first, const SendOutcome(SendResult.sent, 2));
      expect(await second, const SendOutcome(SendResult.sent, 2));
      expect(editors.sent, hasLength(1));
      // Done: the next call sends again.
      await service.sendOriginals(goa, EditorApp.capcut, ids);
      expect(editors.sent, hasLength(2));
    });
  });

  group('single-flight keys (T6-M5)', () {
    test('a call right after the first one finished is a new call, not its '
        'stale answer', () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1, 2]);

      await service.sendOriginals(goa, EditorApp.capcut, ids);
      await service.sendOriginals(goa, EditorApp.capcut, ids);
      expect(editors.sent, hasLength(2));

      // The retry runs in the very callback that sees the first one done.
      final retried = service
          .sendOriginals(goa, EditorApp.capcut, ids)
          .then((_) => service.sendOriginals(goa, EditorApp.capcut, ids));
      await retried;
      expect(editors.sent, hasLength(4));
    });

    test('the same clips in another order are the same call', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);

      final first = service.sendOriginals(goa, EditorApp.capcut, [a, b]);
      final second = service.sendOriginals(goa, EditorApp.capcut, [b, a]);

      expect(await first, const SendOutcome(SendResult.sent, 2));
      expect(await second, const SendOutcome(SendResult.sent, 2));
      expect(editors.sent, hasLength(1));
    });

    test('other clips for the same reel are their own send, not the first '
        "call's answer", () async {
      final goa = await reel('Goa');
      final [a, b, c] = await clipsIn(goa, [1, 2, 3]);

      final first = service.sendOriginals(goa, EditorApp.capcut, [a]);
      final second = service.sendOriginals(goa, EditorApp.capcut, [b, c]);

      expect(await first, const SendOutcome(SendResult.sent, 1));
      expect(await second, const SendOutcome(SendResult.sent, 2));
      expect(editors.sent, hasLength(2));
      expect((await sessions.editState(goa))!.sentIds, {a, b, c});
    });

    test('another editor for the same reel is not answered with the first '
        "editor's result", () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1, 2]);

      final first = service.sendOriginals(goa, EditorApp.capcut, ids);
      final second = service.sendOriginals(goa, EditorApp.edits, ids);

      expect(await first, const SendOutcome(SendResult.sent, 2));
      await expectLater(second, throwsA(isA<StateError>()));
      expect(editors.sent, hasLength(1));
      expect((await sessions.sessionOf(goa))!.editor, EditorApp.capcut);
    });

    test('a different plan for the same reel is not answered with the first '
        "plan's job", () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      final one = await service.planCopy(goa, EditorApp.vn, [a]);
      final two = await service.planCopy(goa, EditorApp.vn, [a, b]);

      final first = service.startCopy(one);
      final second = service.startCopy(two);

      await first;
      await expectLater(second, throwsA(isA<CopyBusy>()));
      expect(copy.starts, hasLength(1));
    });

    test('a call right after a start finished is a new start', () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1]);
      final plan = await service.planCopy(goa, EditorApp.vn, ids);

      // The plan is still saved: the retry, made in the very callback that
      // sees the first start done, must reach the check and be refused, not
      // get the first call's id back.
      final retried = service
          .startCopy(plan)
          .then((_) => service.startCopy(plan));
      await expectLater(retried, throwsA(isA<CopyBusy>()));
    });
  });

  group('share', () {
    test(
      'live clips only, in shooting order, with the title; no session',
      () async {
        final goa = await reel('Goa');
        final [late, early, missing] = await clipsIn(goa, [6, 2, 4]);
        await flagForTest(h, {missing}, missing: true);

        expect(
          await service.share([late, missing, early, 9999], 'Share 2 videos'),
          isTrue,
        );
        expect(editors.chooserShares.single.$1, [
          await refOf(early),
          await refOf(late),
        ]);
        expect(editors.chooserShares.single.$2, 'Share 2 videos');
        expect(await sessions.editState(goa), isNull);
      },
    );

    test('a chooser that did not open is an error, not "no clip left" '
        '(T9-m3)', () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1]);
      editors.chooserResult = false;

      await expectLater(
        service.share(ids, 'Share video'),
        throwsA(isA<StateError>()),
      );
      expect(editors.calls, contains('shareWithChooser'));
    });

    test('all missing: false without a bridge call', () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1, 2]);
      await flagForTest(h, ids.toSet(), missing: true);

      expect(await service.share([...ids, 9999], 'Share video'), isFalse);
      expect(editors.calls, isNot(contains('shareWithChooser')));
    });
  });

  group('planCopy', () {
    test('VN with no session: starts one; live clips of the reel in shooting '
        "order, sizes summed, the phone's free space, the folder a new "
        'session would get; nothing written', () async {
      final trip = await reel('Goa: trip');
      final other = await reel('Paris');
      await sessions.startSession(other, EditorApp.vn, 'Goa- trip');
      final [late, early, missing] = await clipsIn(trip, [7, 3, 5]);
      final [elsewhere] = await clipsIn(other, [8]);
      await flagForTest(h, {missing}, missing: true);
      editors
        ..bytesFree = 1600000000
        ..folderNames = ['Goa- trip (2)'];

      final plan = await service.planCopy(trip, EditorApp.vn, [
        late,
        missing,
        elsewhere,
        9999,
        early,
      ]);

      expect(plan.reelId, trip);
      expect(plan.editor, EditorApp.vn);
      expect(plan.clipIds, [early, late]);
      expect(plan.needBytes, 1003 + 1007);
      expect(plan.freeBytes, 1600000000);
      expect(plan.space.enough, isTrue);
      expect(
        plan.space.freeAfterBytes,
        spaceCheck(needBytes: 2010, freeBytes: 1600000000).freeAfterBytes,
      );
      expect(plan.folderName, 'Goa- trip (3)');
      expect(plan.startsSession, isTrue);
      expect(await sessions.editState(trip), isNull);
      expect(await h.media.phoneState.copyJobPlan(), isNull);
    });

    test('the space check keeps the reserve: short when free is need plus '
        'less than 500 MB', () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1]);
      editors.bytesFree = 1001 + copyReserveBytes - 1;

      final plan = await service.planCopy(goa, EditorApp.vn, ids);

      expect(plan.space.enough, isFalse);
      expect(plan.space.shortByBytes, 1);
    });

    test('runs verifyCopies first: a copy deleted outside TakeTray loses its '
        'row, the clip is offered again and its new copy records without a '
        'StateError', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      await recordCopy(goa, a, 501, nameOf(1));
      await recordCopy(goa, b, 502, nameOf(2));
      editors.existing = {502};

      final plan = await service.planCopy(goa, EditorApp.vn, [a, b]);

      expect(
        editors.calls.indexOf('existingCopies'),
        lessThan(editors.calls.indexOf('freeBytes')),
      );
      expect(plan.clipIds, [a]);
      expect(plan.startsSession, isFalse);
      expect(await copyIdsOf(goa), {502});

      final jobId = await service.startCopy(plan);
      expect(copy.starts.single.items.single.fileName, nameOf(1));
      await service.applyJob(progress([copied(a, 601, nameOf(1))]));
      expect(jobId, isNotEmpty);
      expect(await copyIdsOf(goa), {502, 601});
    });

    test("when the verify's bridge call throws, the row stays and the clip "
        'is not offered', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      await recordCopy(goa, a, 501, nameOf(1));
      editors.failNext('existingCopies');

      final plan = await service.planCopy(goa, EditorApp.vn, [a, b]);

      expect(plan.clipIds, [b]);
      expect(await copyIdsOf(goa), {501});
    });

    test('a VN session keeps its folder after a rename, and does not start '
        'another', () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1]);
      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      await reels.rename(goa, 'Goa 2026');

      final plan = await service.planCopy(goa, EditorApp.vn, ids);

      expect(plan.folderName, 'Goa');
      expect(plan.startsSession, isFalse);
    });

    test("a CapCut session's later clips: no new session, the session's "
        'folder', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      await service.sendOriginals(goa, EditorApp.capcut, [a]);

      final plan = await service.planCopy(goa, EditorApp.capcut, [a, b]);

      expect(plan.clipIds, [a, b]);
      expect(plan.startsSession, isFalse);
      expect(plan.folderName, 'Goa');
    });

    test(
      'a session of another editor throws StateError; CapCut or Edits '
      'with no session throws StateError (their first send is a share)',
      () async {
        final goa = await reel('Goa');
        final ids = await clipsIn(goa, [1]);
        final paris = await reel('Paris');
        final parisIds = await clipsIn(paris, [2]);
        await sessions.startSession(goa, EditorApp.edits, 'Goa');

        await expectLater(
          service.planCopy(goa, EditorApp.vn, ids),
          throwsStateError,
        );
        await expectLater(
          service.planCopy(goa, EditorApp.capcut, ids),
          throwsStateError,
        );
        await expectLater(
          service.planCopy(paris, EditorApp.capcut, parisIds),
          throwsStateError,
        );
      },
    );
  });

  group('startCopy', () {
    test('the first VN copy starts the session, saves the plan before start, '
        'and starts the items in shooting order with their names', () async {
      final spy = _PlanSpy();
      copy = spy;
      service = make();
      final goa = await reel('Goa');
      final [late, early] = await clipsIn(goa, [4, 2]);

      final plan = await service.planCopy(goa, EditorApp.vn, [late, early]);
      final jobId = await service.startCopy(plan);

      final now = h.media.clock.now().millisecondsSinceEpoch;
      expect(jobId, '$goa-$now');
      final session = (await sessions.sessionOf(goa))!;
      expect(session.editor, EditorApp.vn);
      expect(session.folderName, 'Goa');
      final request = spy.starts.single;
      expect(request.jobId, jobId);
      expect(request.reelId, goa);
      expect(request.folderName, 'Goa');
      expect([for (final i in request.items) i.clipId], [early, late]);
      expect(
        [for (final i in request.items) i.fileName],
        [nameOf(2), nameOf(4)],
      );
      expect([for (final i in request.items) i.sizeBytes], [1002, 1004]);
      expect(request.items.first.source, await refOf(early));

      expect(spy.readAtStart, isTrue);
      final saved = spy.planAtStart!;
      expect(saved, await h.media.phoneState.copyJobPlan());
      expect(saved.jobId, jobId);
      expect(saved.reelId, goa);
      expect(saved.editor, EditorApp.vn);
      expect(saved.folderName, 'Goa');
      expect(saved.startedSession, isTrue);
      expect(saved.items, [
        (clipId: early, fileName: nameOf(2), sizeBytes: 1002),
        (clipId: late, fileName: nameOf(4), sizeBytes: 1004),
      ]);
    });

    test("names use each clip's local shot time; a clip with no zone uses "
        "the phone's; names in the session or the folder are taken", () async {
      h.bridge.currentZone = 'Asia/Kolkata';
      final goa = await reel('Goa');
      final [own] = await clipsIn(goa, [1], zoneId: 'Europe/London');
      final [none] = await clipsIn(goa, [2]);
      final [clash] = await clipsIn(goa, [3]);
      final [old] = await clipsIn(goa, [4]);
      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      // 09:03 UTC is 14:33 in Kolkata: a recorded copy has that name.
      await recordCopy(goa, old, 404, '2026-10-28_14-33-00.mp4');
      editors
        ..existing = {404}
        ..files = [
          // 09:02 UTC is 14:32 in Kolkata: a file of another app has it.
          const CopyFolderFile(
            mediaStoreId: 900,
            folderName: 'goa',
            fileName: '2026-10-28_14-32-00.MP4',
            sizeBytes: 1,
            ownedByTakeTray: false,
          ),
          const CopyFolderFile(
            mediaStoreId: 901,
            folderName: 'Paris',
            fileName: '2026-10-28_10-01-00.mp4',
            sizeBytes: 1,
            ownedByTakeTray: true,
          ),
        ];

      await startVn(goa, [own, none, clash]);

      final names = {
        for (final i in copy.starts.single.items) i.clipId: i.fileName,
      };
      // London is UTC+0 on 28 October 2026 (after the change).
      expect(names[own], '2026-10-28_09-01-00.mp4');
      expect(names[none], '2026-10-28_14-32-00_2.mp4');
      expect(names[clash], '2026-10-28_14-33-00_2.mp4');
    });

    for (final editor in [EditorApp.capcut, EditorApp.edits]) {
      test(
        "a ${editor.name} session's second batch goes into the session's "
        'folder (kept after a rename) with new names only: _2 against the '
        'earlier copies and the folder, the earlier copy untouched',
        () async {
          final goa = await reel('Goa');
          final [a, b] = await clipsIn(goa, [1, 2]);
          // Shot at the same minute as the first clip: the same copy name.
          final [twin] = await clipsIn(
            goa,
            [4],
            shot: {4: DateTime.utc(2026, 10, 28, 9, 1)},
          );
          await service.sendOriginals(goa, editor, [a]);
          await recordCopy(goa, a, 501, nameOf(1));
          editors
            ..existing = {501}
            ..files = [
              // The second clip's name is taken by a file of another app, in
              // the session's folder (a new session is in Pictures, D-204).
              CopyFolderFile(
                mediaStoreId: 900,
                folderName: 'goa',
                fileName: nameOf(2),
                sizeBytes: 1,
                ownedByTakeTray: false,
                root: CopyRoot.pictures,
              ),
            ];
          await reels.rename(goa, 'Goa 2026');

          final plan = await service.planCopy(goa, editor, [a, b, twin]);
          final jobId = await service.startCopy(plan);

          expect(plan.startsSession, isFalse);
          expect(plan.folderName, 'Goa');
          final request = copy.starts.single;
          expect(request.jobId, jobId);
          expect(request.folderName, 'Goa');
          // Shooting order: the twin (09:01) before the second clip (09:02).
          expect([for (final i in request.items) i.clipId], [twin, b]);
          expect(
            [for (final i in request.items) i.fileName],
            ['2026-10-28_09-01-00_2.mp4', '2026-10-28_09-02-00_2.mp4'],
          );
          // The earlier copy keeps its name and row; the session is the same.
          final copies = await copiesOf(goa);
          expect([for (final c in copies) c.copyMediaStoreId], [501]);
          expect(copies.single.fileName, nameOf(1));
          final session = (await sessions.sessionOf(goa))!;
          expect(session.editor, editor);
          expect(session.folderName, 'Goa');
          final saved = (await h.media.phoneState.copyJobPlan())!;
          expect(saved.editor, editor);
          expect(saved.startedSession, isFalse);
          expect(saved.folderName, 'Goa');
        },
      );
    }

    test('CopyBusy from start ends the session it just started, removes the '
        'plan and rethrows', () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1]);
      final plan = await service.planCopy(goa, EditorApp.vn, ids);
      copy.job = const CopyJob(
        jobId: 'native-left',
        reelId: 77,
        folderName: 'x',
        state: CopyState.finished,
        total: 0,
        done: 0,
        bytesDone: 0,
        bytesTotal: 0,
        copied: [],
        failedClipIds: [],
        undeleted: [],
      );

      await expectLater(service.startCopy(plan), throwsA(isA<CopyBusy>()));
      expect(await sessions.editState(goa), isNull);
      expect(await h.media.phoneState.copyJobPlan(), isNull);
    });

    test('any other start failure does the same; an add job keeps the '
        'session it did not start', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      copy.failNext('start');
      await expectLater(startVn(goa, [a]), throwsA(isA<PlatformException>()));
      expect(await sessions.editState(goa), isNull);
      expect(await h.media.phoneState.copyJobPlan(), isNull);

      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      await recordCopy(goa, a, 501, nameOf(1));
      editors.existing = {501};
      copy.failNext('start');
      await expectLater(startVn(goa, [b]), throwsA(isA<PlatformException>()));
      expect(await copyIdsOf(goa), {501});
      expect(await h.media.phoneState.copyJobPlan(), isNull);
    });

    test('a double call starts one job', () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1]);
      final plan = await service.planCopy(goa, EditorApp.vn, ids);

      final first = service.startCopy(plan);
      final second = service.startCopy(plan);

      expect(await second, await first);
      expect(copy.starts, hasLength(1));
    });

    test("while another job's plan is saved: CopyBusy, and nothing is "
        'written', () async {
      final goa = await reel('Goa');
      final paris = await reel('Paris');
      final goaIds = await clipsIn(goa, [1]);
      final parisIds = await clipsIn(paris, [2]);
      final parisPlan = await service.planCopy(paris, EditorApp.vn, parisIds);
      final first = await startVn(goa, goaIds);
      final saved = await h.media.phoneState.copyJobPlan();

      await expectLater(service.startCopy(parisPlan), throwsA(isA<CopyBusy>()));
      expect(await sessions.editState(paris), isNull);
      expect((await h.media.phoneState.copyJobPlan())!.jobId, first);
      expect(await h.media.phoneState.copyJobPlan(), saved);
      expect(copy.starts, hasLength(1));
    });

    test('a clip that went missing after the plan is left out; with none '
        'left: StateError and no session', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      final plan = await service.planCopy(goa, EditorApp.vn, [a, b]);
      await flagForTest(h, {a}, missing: true);

      await service.startCopy(plan);
      expect([for (final i in copy.starts.single.items) i.clipId], [b]);

      final paris = await reel('Paris');
      final [c] = await clipsIn(paris, [3]);
      final parisPlan = await service.planCopy(paris, EditorApp.vn, [c]);
      await flagForTest(h, {c}, missing: true);
      await service.cancelCopy(copy.job!.jobId);
      await expectLater(service.startCopy(parisPlan), throwsStateError);
      expect(await sessions.editState(paris), isNull);
    });
  });

  group('applyJob', () {
    test('records each copied file once, with its time; applying the same '
        'job again adds nothing', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      await startVn(goa, [a, b]);

      final first = progress([copied(a, 601, nameOf(1), size: 1001)]);
      await service.applyJob(first);
      final both = progress([
        copied(a, 601, nameOf(1), size: 1001),
        copied(b, 602, nameOf(2), size: 1002),
      ]);
      await service.applyJob(both);
      await service.applyJob(both);
      await service.applyJob(first);

      final rows = await copiesOf(goa);
      expect([for (final c in rows) c.copyMediaStoreId], [601, 602]);
      expect(rows.first.sizeBytes, 1001);
      expect(rows.first.fileName, nameOf(1));
      expect(rows.first.copiedAt, DateTime.utc(2026, 10, 30, 11));
      expect(editors.calls, isNot(contains('deleteCopies')));
    });

    test('a copy whose clip has left the reel is deleted through '
        'deleteCopies and not recorded', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      await startVn(goa, [a, b]);
      await h.media.clips.removeClipsFromReel(goa, [b]);
      editors.existing = {601, 602};

      await service.applyJob(
        progress([copied(a, 601, nameOf(1)), copied(b, 602, nameOf(2))]),
      );

      expect(await copyIdsOf(goa), {601});
      expect(editors.deleteAsked.single, [
        CopyFileRef(
          mediaStoreId: 602,
          folderName: 'Goa',
          fileName: nameOf(2),
          root: CopyRoot.pictures,
        ),
      ]);
      expect(editors.existing, {601});
    });

    test('a copy whose session is gone is deleted and not recorded', () async {
      final goa = await reel('Goa');
      final [a] = await clipsIn(goa, [1]);
      await startVn(goa, [a]);
      await sessions.endSession(goa);
      editors.existing = {601};

      await service.applyJob(progress([copied(a, 601, nameOf(1))]));

      expect(await sessions.editState(goa), isNull);
      expect(editors.deleteAsked.single.single.mediaStoreId, 601);
      expect(editors.existing, isEmpty);
    });

    test('a copy of a clip that left the reel which cannot be deleted is '
        'recorded, so Done editing finds it', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      await startVn(goa, [a, b]);
      await h.media.clips.removeClipsFromReel(goa, [b]);
      editors.deleteReport = const DeleteReport(refused: {602});

      await service.applyJob(progress([copied(b, 602, nameOf(2))]));
      await service.applyJob(progress([copied(b, 602, nameOf(2))]));

      expect(await copyIdsOf(goa), {602});
      expect(editors.deleteAsked, hasLength(1));
    });

    test("a cancelled job removes its deleted copies' rows; undeleted ones "
        'stay recorded', () async {
      final goa = await reel('Goa');
      final [a, b, c] = await clipsIn(goa, [1, 2, 3]);
      await startVn(goa, [a, b, c]);
      await service.applyJob(
        progress([copied(a, 601, nameOf(1)), copied(b, 602, nameOf(2))]),
      );

      final cancelled = copy.job!.copyWith(
        state: CopyState.cancelled,
        copied: [copied(a, 601, nameOf(1))],
        undeleted: [copied(b, 602, nameOf(2)), copied(c, 603, nameOf(3))],
      );
      await service.applyJob(cancelled);

      expect(await copyIdsOf(goa), {602, 603});
    });

    test(
      "a job whose id is not the saved plan's (an old job) is ignored",
      () async {
        final goa = await reel('Goa');
        final [a] = await clipsIn(goa, [1]);
        await startVn(goa, [a]);
        final old = copy.job!.copyWith(
          jobId: '$goa-1',
          copied: [copied(a, 601, nameOf(1))],
        );

        await service.applyJob(old);

        expect(await copiesOf(goa), isEmpty);
      },
    );

    test('a copy whose row a verify removed (deleted outside TakeTray) is not '
        'recorded again by a later event of the same job', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      await startVn(goa, [a, b]);
      await service.applyJob(progress([copied(a, 601, nameOf(1))]));
      editors.existing = {};
      await service.verifyCopies(goa);
      expect(await copiesOf(goa), isEmpty);

      await service.applyJob(
        progress([copied(a, 601, nameOf(1)), copied(b, 602, nameOf(2))]),
      );

      expect(await copyIdsOf(goa), {602});
    });
  });

  group('finishJob', () {
    test('applies the result, clears the engine, removes the plan; the plan '
        'stays through every event before it', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      final jobId = await startVn(goa, [a, b]);
      await service.applyJob(progress([copied(a, 601, nameOf(1))]));
      expect(await h.media.phoneState.copyJobPlan(), isNotNull);
      progress([
        copied(a, 601, nameOf(1)),
        copied(b, 602, nameOf(2)),
      ], state: CopyState.finished);
      expect(await h.media.phoneState.copyJobPlan(), isNotNull);

      await service.finishJob(jobId);

      expect(await copyIdsOf(goa), {601, 602});
      expect(copy.calls, contains('clear'));
      expect(copy.job, isNull);
      expect(await h.media.phoneState.copyJobPlan(), isNull);
      expect(await service.jobContext(jobId), isNull);
    });

    test('a running job is not finished: StateError, the plan stays', () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1]);
      final jobId = await startVn(goa, ids);

      await expectLater(service.finishJob(jobId), throwsStateError);
      expect(await h.media.phoneState.copyJobPlan(), isNotNull);
    });

    test('a copy recorded just before its clip left the reel (a race with '
        'remove) is deleted at the finish', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      final jobId = await startVn(goa, [a, b]);
      await service.applyJob(
        progress([copied(a, 601, nameOf(1)), copied(b, 602, nameOf(2))]),
      );
      editors.existing = {601, 602};
      // The remove's own clean-up ran just before 602 was recorded.
      await h.media.clips.removeClipsFromReel(goa, [b]);
      progress([
        copied(a, 601, nameOf(1)),
        copied(b, 602, nameOf(2)),
      ], state: CopyState.finished);

      await service.finishJob(jobId);

      expect(await copyIdsOf(goa), {601});
      expect(editors.existing, {601});
    });

    test('everything failed: the empty session the job started ends', () async {
      final goa = await reel('Goa');
      final [a] = await clipsIn(goa, [1]);
      final jobId = await startVn(goa, [a]);
      copy.emit(
        copy.job!.copyWith(
          state: CopyState.finished,
          done: 1,
          failedClipIds: [a],
        ),
      );

      await service.finishJob(jobId);

      expect(await sessions.editState(goa), isNull);
    });
  });

  group('cancelCopy', () {
    test('a job that started its session: with nothing left the session '
        'ends; the copies and the plan go and the engine is cleared', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      final jobId = await startVn(goa, [a, b]);
      await service.applyJob(progress([copied(a, 601, nameOf(1))]));

      await service.cancelCopy(jobId);

      expect(copy.calls, containsAllInOrder(['cancel', 'clear']));
      expect(await sessions.editState(goa), isNull);
      expect(await h.media.phoneState.copyJobPlan(), isNull);
      expect(copy.job, isNull);
    });

    test('a copy that could not be deleted keeps the session', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      final jobId = await startVn(goa, [a, b]);
      await service.applyJob(
        progress([copied(a, 601, nameOf(1)), copied(b, 602, nameOf(2))]),
      );
      copy.cancelUndeleted = {b};

      await service.cancelCopy(jobId);

      expect(await copyIdsOf(goa), {602});
      expect(await h.media.phoneState.copyJobPlan(), isNull);
    });

    test('an add job keeps the session and its earlier copies', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      await recordCopy(goa, a, 501, nameOf(1));
      editors.existing = {501};
      final jobId = await startVn(goa, [b]);
      await service.applyJob(progress([copied(b, 602, nameOf(2))]));

      await service.cancelCopy(jobId);

      expect(await copyIdsOf(goa), {501});
      expect(await h.media.phoneState.copyJobPlan(), isNull);
    });

    test('a cancel the engine cannot answer keeps the plan', () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1]);
      final jobId = await startVn(goa, ids);
      copy.failNext('cancel');

      await expectLater(
        service.cancelCopy(jobId),
        throwsA(isA<PlatformException>()),
      );
      expect((await h.media.phoneState.copyJobPlan())!.jobId, jobId);
      expect(await sessions.editState(goa), isNotNull);
    });
  });

  group('doneEditing', () {
    test('deletes every copy, then ends the session; gone counts as deleted; '
        'freedBytes sums the deleted copies', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      await recordCopy(goa, a, 501, nameOf(1));
      await recordCopy(goa, b, 502, nameOf(2));
      editors.deleteReport = const DeleteReport(deleted: {501}, gone: {502});

      final result = await service.doneEditing(goa);

      expect(
        result,
        const DoneEditingResult(editor: EditorApp.vn, freedBytes: 100),
      );
      expect(editors.deleteAsked.single, [
        CopyFileRef(mediaStoreId: 501, folderName: 'Goa', fileName: nameOf(1)),
        CopyFileRef(mediaStoreId: 502, folderName: 'Goa', fileName: nameOf(2)),
      ]);
      expect(await sessions.editState(goa), isNull);
    });

    test('a refused or failed copy: CopiesNotDeleted; the session and the '
        'rows not deleted stay, the deleted rows go', () async {
      final goa = await reel('Goa');
      final [a, b, c] = await clipsIn(goa, [1, 2, 3]);
      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      await recordCopy(goa, a, 501, nameOf(1));
      await recordCopy(goa, b, 502, nameOf(2));
      await recordCopy(goa, c, 503, nameOf(3));
      editors.deleteReport = const DeleteReport(
        deleted: {501},
        refused: {502},
        failed: {503},
      );

      await expectLater(
        service.doneEditing(goa),
        throwsA(isA<CopiesNotDeleted>().having((e) => e.count, 'count', 2)),
      );
      expect(await copyIdsOf(goa), {502, 503});
      expect(await sessions.sessionOf(goa), isNotNull);
    });

    test('a delete that throws: CopiesNotDeleted, nothing removed', () async {
      final goa = await reel('Goa');
      final [a] = await clipsIn(goa, [1]);
      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      await recordCopy(goa, a, 501, nameOf(1));
      editors.failNext('deleteCopies');

      await expectLater(
        service.doneEditing(goa),
        throwsA(isA<CopiesNotDeleted>().having((e) => e.count, 'count', 1)),
      );
      expect(await copyIdsOf(goa), {501});
    });

    test('refuses with StateError while a job for this reel runs', () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1]);
      await startVn(goa, ids);

      await expectLater(service.doneEditing(goa), throwsStateError);
      expect(await sessions.sessionOf(goa), isNotNull);
      expect(editors.calls, isNot(contains('deleteCopies')));
    });

    test(
      'works with no copies (CapCut): no delete, the session ends',
      () async {
        final goa = await reel('Goa');
        final ids = await clipsIn(goa, [1]);
        await service.sendOriginals(goa, EditorApp.capcut, ids);

        expect(
          await service.doneEditing(goa),
          const DoneEditingResult(editor: EditorApp.capcut, freedBytes: 0),
        );
        expect(editors.calls, isNot(contains('deleteCopies')));
        expect(await sessions.editState(goa), isNull);
      },
    );

    test('a reel with no session throws StateError', () async {
      final goa = await reel('Goa');

      await expectLater(service.doneEditing(goa), throwsStateError);
    });
  });

  group('verifyCopies', () {
    test('rows whose file is gone are removed, the others stay', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      await recordCopy(goa, a, 501, nameOf(1));
      await recordCopy(goa, b, 502, nameOf(2));
      editors.existing = {502};

      await service.verifyCopies(goa);

      expect(await copyIdsOf(goa), {502});
    });

    test('a throwing bridge changes nothing and is passed on', () async {
      final goa = await reel('Goa');
      final [a] = await clipsIn(goa, [1]);
      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      await recordCopy(goa, a, 501, nameOf(1));
      editors.failNext('existingCopies');

      await expectLater(
        service.verifyCopies(goa),
        throwsA(isA<PlatformException>()),
      );
      expect(await copyIdsOf(goa), {501});
    });

    test('no session or no copies: no bridge call', () async {
      final goa = await reel('Goa');
      await service.verifyCopies(goa);
      await sessions.startSession(goa, EditorApp.capcut, 'Goa');
      await service.verifyCopies(goa);

      expect(editors.calls, isEmpty);
    });
  });

  group('beforeClipsLeaveReel', () {
    test("deletes those clips' copies and rows first and says how many: 0, 1 "
        'and several; sent rows stay', () async {
      final goa = await reel('Goa');
      final [a, b, c, d] = await clipsIn(goa, [1, 2, 3, 4]);
      await service.sendOriginals(goa, EditorApp.capcut, [a, b, c, d]);
      await recordCopy(goa, b, 502, nameOf(2));
      await recordCopy(goa, c, 503, nameOf(3));
      await recordCopy(goa, d, 504, nameOf(4));
      editors.existing = {502, 503, 504};

      expect(await service.beforeClipsLeaveReel(goa, {a}), 0);
      expect(editors.calls, isNot(contains('deleteCopies')));
      expect(await service.beforeClipsLeaveReel(goa, {a, b}), 1);
      expect(await service.beforeClipsLeaveReel(goa, {c, d}), 2);

      expect(await copiesOf(goa), isEmpty);
      expect(editors.existing, isEmpty);
      expect((await sessions.editState(goa))!.sentIds, {a, b, c, d});
    });

    test('a copy that cannot be deleted throws CopiesNotDeleted and its row '
        'stays', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      await recordCopy(goa, a, 501, nameOf(1));
      await recordCopy(goa, b, 502, nameOf(2));
      // A real failure (a refused copy no longer blocks, M-5).
      editors.deleteReport = const DeleteReport(failed: {501, 502});

      await expectLater(
        service.beforeClipsLeaveReel(goa, {a, b}),
        throwsA(isA<CopiesNotDeleted>().having((e) => e.count, 'count', 2)),
      );
      expect(await copyIdsOf(goa), {501, 502});
    });

    test(
      'a throwing bridge throws CopiesNotDeleted and removes nothing',
      () async {
        final goa = await reel('Goa');
        final [a] = await clipsIn(goa, [1]);
        await sessions.startSession(goa, EditorApp.vn, 'Goa');
        await recordCopy(goa, a, 501, nameOf(1));
        editors.failNext('deleteCopies');

        await expectLater(
          service.beforeClipsLeaveReel(goa, {a}),
          throwsA(isA<CopiesNotDeleted>()),
        );
        expect(await copyIdsOf(goa), {501});
      },
    );

    test('a reel with no session does nothing', () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1]);

      expect(await service.beforeClipsLeaveReel(goa, ids.toSet()), 0);
      expect(editors.calls, isEmpty);
    });
  });

  group('beforeReelDelete', () {
    test(
      "cancels this reel's job, deletes every copy, ends the session",
      () async {
        final goa = await reel('Goa');
        final [a, b] = await clipsIn(goa, [1, 2]);
        await sessions.startSession(goa, EditorApp.vn, 'Goa');
        await recordCopy(goa, a, 501, nameOf(1));
        editors.existing = {501};
        final jobId = await startVn(goa, [b]);
        await service.applyJob(progress([copied(b, 602, nameOf(2))]));

        await service.beforeReelDelete(goa);

        expect(copy.calls, contains('cancel'));
        expect(editors.existing, isEmpty);
        expect(await sessions.editState(goa), isNull);
        expect(await h.media.phoneState.copyJobPlan(), isNull);
        expect(await service.jobContext(jobId), isNull);
      },
    );

    test("another reel's job is left running", () async {
      final goa = await reel('Goa');
      final paris = await reel('Paris');
      final goaIds = await clipsIn(goa, [1]);
      await service.sendOriginals(goa, EditorApp.capcut, goaIds);
      final parisIds = await clipsIn(paris, [2]);
      await startVn(paris, parisIds);

      await service.beforeReelDelete(goa);

      expect(copy.calls, isNot(contains('cancel')));
      expect(copy.job!.state, CopyState.running);
      expect(await sessions.editState(goa), isNull);
    });

    test('any copy not deleted throws and nothing is ended', () async {
      final goa = await reel('Goa');
      final [a] = await clipsIn(goa, [1]);
      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      await recordCopy(goa, a, 501, nameOf(1));
      editors.deleteReport = const DeleteReport(failed: {501});

      await expectLater(
        service.beforeReelDelete(goa),
        throwsA(isA<CopiesNotDeleted>()),
      );
      expect(await copyIdsOf(goa), {501});
    });

    test('no session: nothing to do', () async {
      final goa = await reel('Goa');
      await service.beforeReelDelete(goa);
      expect(editors.calls, isEmpty);
    });
  });

  group('storage', () {
    CopyFolderFile file(int id, String folder, String name, int size) =>
        CopyFolderFile(
          mediaStoreId: id,
          folderName: folder,
          fileName: name,
          sizeBytes: size,
          ownedByTakeTray: id.isEven,
        );

    test('the sessions, and the files no session records grouped by folder '
        'with counts and bytes', () async {
      final goa = await reel('Goa');
      final [a] = await clipsIn(goa, [1]);
      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      await recordCopy(goa, a, 501, nameOf(1));
      editors.files = [
        file(501, 'Goa', nameOf(1), 100),
        file(700, 'Old trip', 'a.mp4', 10),
        file(702, 'Beach', 'b.mp4', 20),
        file(701, 'Old trip', 'c.mp4', 30),
        file(703, 'Goa', 'stray.mp4', 5),
      ];

      final overview = await service.storage();

      expect(overview.sessions, await sessions.summaries());
      expect(overview.orphans, [
        OrphanFolder(
          folderName: 'Beach',
          fileCount: 1,
          bytes: 20,
          files: const [
            CopyFileRef(
              mediaStoreId: 702,
              folderName: 'Beach',
              fileName: 'b.mp4',
            ),
          ],
        ),
        OrphanFolder(
          folderName: 'Goa',
          fileCount: 1,
          bytes: 5,
          files: const [
            CopyFileRef(
              mediaStoreId: 703,
              folderName: 'Goa',
              fileName: 'stray.mp4',
            ),
          ],
        ),
        OrphanFolder(
          folderName: 'Old trip',
          fileCount: 2,
          bytes: 40,
          files: const [
            CopyFileRef(
              mediaStoreId: 700,
              folderName: 'Old trip',
              fileName: 'a.mp4',
            ),
            CopyFileRef(
              mediaStoreId: 701,
              folderName: 'Old trip',
              fileName: 'c.mp4',
            ),
          ],
        ),
      ]);
    });

    test(
      'the folder of a running job or a saved plan is never listed',
      () async {
        final goa = await reel('Goa');
        final ids = await clipsIn(goa, [1]);
        await startVn(goa, ids);
        editors.files = [
          // The job's own folder, in Pictures: a new session's (D-204).
          CopyFolderFile(
            mediaStoreId: 601,
            folderName: 'goa',
            fileName: nameOf(1),
            sizeBytes: 100,
            ownedByTakeTray: false,
            root: CopyRoot.pictures,
          ),
          file(700, 'Old', 'a.mp4', 10),
        ];

        expect(
          [for (final o in (await service.storage()).orphans) o.folderName],
          ['Old'],
        );

        // After a restart only the plan says which folder is busy.
        restart();
        expect(
          [for (final o in (await service.storage()).orphans) o.folderName],
          ['Old'],
        );
      },
    );

    test('a bridge failure gives the sessions with no orphans, logged by '
        'type', () async {
      final logs = captureLogs();
      final goa = await reel('Goa');
      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      editors.failNext('filesInCopyFolders');

      final overview = await service.storage();

      expect(overview.sessions, hasLength(1));
      expect(overview.orphans, isEmpty);
      expect(
        logs.map((r) => r.message).join('\n'),
        contains('PlatformException'),
      );
    });
  });

  group('deleteOrphans', () {
    final folder = OrphanFolder(
      folderName: 'Old trip',
      fileCount: 2,
      bytes: 40,
      files: const [
        CopyFileRef(mediaStoreId: 700, folderName: 'Old trip', fileName: 'a'),
        CopyFileRef(mediaStoreId: 701, folderName: 'Old trip', fileName: 'c'),
      ],
    );

    test(
      "asks Android with that folder's files; allowed frees its bytes",
      () async {
        final result = await service.deleteOrphans(folder);
        expect(result.allowed, isTrue);
        expect(result.freedBytes, 40);
        expect(editors.deleteRequested.single, folder.files);
      },
    );

    test('declined: not allowed, nothing freed', () async {
      editors.requestDeleteResult = false;
      final result = await service.deleteOrphans(folder);
      expect(result.allowed, isFalse);
      expect(result.freedBytes, 0);
    });

    test('allowed for files that report no size: allowed, 0 bytes (not '
        'declined)', () async {
      final empty = OrphanFolder(
        folderName: 'Unscanned',
        fileCount: 1,
        bytes: 0,
        files: const [
          CopyFileRef(
            mediaStoreId: 710,
            folderName: 'Unscanned',
            fileName: 'z',
          ),
        ],
      );
      final result = await service.deleteOrphans(empty);
      expect(result.allowed, isTrue);
      expect(result.freedBytes, 0);
    });
  });

  group('recoverAtStart', () {
    test('an in-process job (the activity was re-created) is applied and '
        'nothing is deleted', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      await startVn(goa, [a, b]);
      // Events were dropped while no Dart side listened.
      copy.job = copy.job!.copyWith(
        copied: [copied(a, 601, nameOf(1))],
        done: 1,
      );
      copy.calls.clear();
      editors.calls.clear();
      service = make();

      expect(await service.recoverAtStart(), isNull);

      expect(await copyIdsOf(goa), {601});
      expect(copy.calls, isNot(contains('deletePendingIn')));
      expect(editors.calls, isNot(contains('deleteCopies')));
      expect(await h.media.phoneState.copyJobPlan(), isNotNull);
    });

    test('after a restart: the pending rows go first, then finished rows '
        "named as a plan item are recorded for that item's clip, at the "
        'clock; a row matching no item is left alone', () async {
      final goa = await reel('Goa');
      final [a, b, c] = await clipsIn(goa, [1, 2, 3]);
      final jobId = await startVn(goa, [a, b, c]);
      copy.foldersIn(newCopyRoot)['Goa'] = [
        FolderRow(
          mediaStoreId: 601,
          fileName: nameOf(1),
          sizeBytes: 1001,
          pending: false,
        ),
        FolderRow(
          mediaStoreId: 602,
          fileName: nameOf(2),
          sizeBytes: 400,
          pending: true,
        ),
        const FolderRow(
          mediaStoreId: 650,
          fileName: 'mine.mp4',
          sizeBytes: 9,
          pending: false,
        ),
      ];
      restart();
      h.media.clock.advance(const Duration(minutes: 5));
      final at = h.media.clock.storedNow();

      final job = (await service.recoverAtStart())!;

      expect(copy.calls.take(2), ['current', 'deletePendingIn']);
      expect(
        copy.calls.indexOf('ownRowsIn'),
        greaterThan(copy.calls.indexOf('deletePendingIn')),
      );
      expect(
        copy.foldersIn(newCopyRoot)['Goa']!.where((r) => r.pending),
        isEmpty,
      );
      final rows = await copiesOf(goa);
      expect(rows, [
        EditCopy(
          reelId: goa,
          clipId: a,
          copyMediaStoreId: 601,
          fileName: nameOf(1),
          sizeBytes: 1001,
          copiedAt: at,
        ),
      ]);
      expect(editors.calls, isNot(contains('deleteCopies')));
      expect(editors.calls, isNot(contains('requestDelete')));
      expect(copy.foldersIn(newCopyRoot)['Goa']!.map((r) => r.mediaStoreId), [
        601,
        650,
      ]);

      expect(job.jobId, jobId);
      expect(job.reelId, goa);
      expect(job.folderName, 'Goa');
      expect(job.state, CopyState.interrupted);
      expect(job.total, 3);
      expect(job.done, 1);
      expect(job.bytesTotal, 1001 + 1002 + 1003);
      expect(job.copied.map((f) => (f.clipId, f.copyMediaStoreId)), [(a, 601)]);
      expect(service.lastLocalJob, job);
    });

    test('matches by file name, never by size', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      await startVn(goa, [a, b]);
      // Item b's name, with item a's size.
      copy.foldersIn(newCopyRoot)['Goa'] = [
        FolderRow(
          mediaStoreId: 602,
          fileName: nameOf(2),
          sizeBytes: 1001,
          pending: false,
        ),
      ];
      restart();

      await service.recoverAtStart();

      final rows = await copiesOf(goa);
      expect(rows.single.clipId, b);
      expect(rows.single.copyMediaStoreId, 602);
    });

    test('a copy already recorded is not recorded twice (a crash between '
        'recording and removing the plan)', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      final jobId = await startVn(goa, [a, b]);
      final first = copied(a, 601, nameOf(1), size: 1001);
      await service.applyJob(progress([first]));
      copy.foldersIn(newCopyRoot)['Goa'] = [
        FolderRow(
          mediaStoreId: 601,
          fileName: nameOf(1),
          sizeBytes: 1001,
          pending: false,
        ),
      ];
      restart();
      h.media.clock.advance(const Duration(minutes: 5));

      final job = (await service.recoverAtStart())!;

      final rows = await copiesOf(goa);
      expect(rows, hasLength(1));
      expect(rows.single.copiedAt, first.copiedAt);
      expect(job.copied.single.copyMediaStoreId, 601);

      // A second start finds the same and records nothing more.
      restart();
      await service.recoverAtStart();
      expect(await copiesOf(goa), hasLength(1));
      expect((await h.media.phoneState.copyJobPlan())!.jobId, jobId);
    });

    test('a recorded copy MediaStore renamed is listed by its clip, not by '
        'the name', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      await startVn(goa, [a, b]);
      final renamed = nameOf(1).replaceFirst('.mp4', ' (1).mp4');
      await service.applyJob(progress([copied(a, 601, renamed)]));
      copy.foldersIn(newCopyRoot)['Goa'] = [
        FolderRow(
          mediaStoreId: 601,
          fileName: renamed,
          sizeBytes: 10,
          pending: false,
        ),
      ];
      restart();

      final job = (await service.recoverAtStart())!;

      expect(job.copied.single.clipId, a);
      expect(job.done, 1);
      expect(await copiesOf(goa), hasLength(1));
    });

    test('no plan: nothing to recover, and no folder is touched', () async {
      restart();

      expect(await service.recoverAtStart(), isNull);
      expect(copy.calls, isNot(contains('deletePendingIn')));
      expect(copy.calls, isNot(contains('ownRowsIn')));
    });

    test('a throwing bridge is logged and changes nothing; the plan stays '
        'for the next start', () async {
      final goa = await reel('Goa');
      final [a] = await clipsIn(goa, [1]);
      final jobId = await startVn(goa, [a]);
      copy.foldersIn(newCopyRoot)['Goa'] = [
        FolderRow(
          mediaStoreId: 601,
          fileName: nameOf(1),
          sizeBytes: 1001,
          pending: false,
        ),
      ];
      restart();
      final logs = captureLogs();
      copy.failNext('ownRowsIn');

      expect(await service.recoverAtStart(), isNull);

      expect(await copiesOf(goa), isEmpty);
      expect((await h.media.phoneState.copyJobPlan())!.jobId, jobId);
      expect(
        logs.map((r) => r.message).join('\n'),
        contains('PlatformException'),
      );

      restart();
      expect((await service.recoverAtStart())!.done, 1);
    });

    test(
      'recoveryFailed is true after a failed recovery, and a retry '
      'on the same service recovers on the same service recovers (T6-M2)',
      () async {
        final goa = await reel('Goa');
        final [a] = await clipsIn(goa, [1]);
        await startVn(goa, [a]);
        copy.foldersIn(newCopyRoot)['Goa'] = [
          FolderRow(
            mediaStoreId: 601,
            fileName: nameOf(1),
            sizeBytes: 1001,
            pending: false,
          ),
        ];
        restart();
        expect(service.recoveryFailed, isFalse, reason: 'not run yet');
        copy.failNext('ownRowsIn');

        expect(await service.recoverAtStart(), isNull);
        expect(service.recoveryFailed, isTrue);
        expect(await copiesOf(goa), isEmpty);

        // The same service, no restart: the retry records the copy.
        expect((await service.recoverAtStart())!.done, 1);
        expect(service.recoveryFailed, isFalse);
        expect(await copyIdsOf(goa), {601});
      },
    );

    test('a failing read of the engine job also counts as a failed recovery '
        '(T6-M2)', () async {
      copy.failNext('current');

      expect(await service.recoverAtStart(), isNull);

      expect(service.recoveryFailed, isTrue);
      expect(await service.recoverAtStart(), isNull);
      expect(service.recoveryFailed, isFalse);
    });

    test('ends sessions with no copies, no sent rows and no plan; keeps the '
        "others and the plan's", () async {
      final empty = await reel('Empty');
      final sent = await reel('Sent');
      final copiedReel = await reel('Copied');
      final planned = await reel('Planned');
      await sessions.startSession(empty, EditorApp.capcut, 'Empty');
      final sentIds = await clipsIn(sent, [1]);
      await service.sendOriginals(sent, EditorApp.edits, sentIds);
      final [c] = await clipsIn(copiedReel, [2]);
      await sessions.startSession(copiedReel, EditorApp.vn, 'Copied');
      await recordCopy(copiedReel, c, 502, nameOf(2));
      final plannedIds = await clipsIn(planned, [3]);
      await startVn(planned, plannedIds);
      restart();

      await service.recoverAtStart();

      expect(await sessions.sessionOf(empty), isNull);
      expect(await sessions.sessionOf(sent), isNotNull);
      expect(await sessions.sessionOf(copiedReel), isNotNull);
      expect(await sessions.sessionOf(planned), isNotNull);
    });

    test("a plan whose reel's session is gone: its finished copies are "
        'deleted, not recorded, and the plan goes', () async {
      final goa = await reel('Goa');
      final [a] = await clipsIn(goa, [1]);
      await startVn(goa, [a]);
      await sessions.endSession(goa);
      copy.foldersIn(newCopyRoot)['Goa'] = [
        FolderRow(
          mediaStoreId: 601,
          fileName: nameOf(1),
          sizeBytes: 1001,
          pending: false,
        ),
      ];
      editors.existing = {601};
      restart();

      expect(await service.recoverAtStart(), isNull);

      expect(editors.deleteAsked.single.single.mediaStoreId, 601);
      expect(await h.media.phoneState.copyJobPlan(), isNull);
    });
  });

  group('after a restart', () {
    Future<(int, List<int>, String)> interrupted() async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1, 2, 3]);
      final jobId = await startVn(goa, ids);
      copy.foldersIn(newCopyRoot)['Goa'] = [
        FolderRow(
          mediaStoreId: 601,
          fileName: nameOf(1),
          sizeBytes: 1001,
          pending: false,
        ),
        FolderRow(
          mediaStoreId: 602,
          fileName: nameOf(2),
          sizeBytes: 50,
          pending: true,
        ),
      ];
      restart();
      await service.recoverAtStart();
      return (goa, ids, jobId);
    }

    test('resumeCopy starts the job again with only the items not yet '
        'recorded, keeping their names', () async {
      final (_, [_, b, c], jobId) = await interrupted();

      await service.resumeCopy(jobId);

      final request = copy.starts.single;
      expect(request.jobId, jobId);
      expect(request.folderName, 'Goa');
      expect([for (final i in request.items) i.clipId], [b, c]);
      expect(
        [for (final i in request.items) i.fileName],
        [nameOf(2), nameOf(3)],
      );
      expect([for (final i in request.items) i.sizeBytes], [1002, 1003]);
      expect(request.items.first.source, await refOf(b));
    });

    test('when every item was recorded, it finishes at once', () async {
      final goa = await reel('Goa');
      final [a] = await clipsIn(goa, [1]);
      final jobId = await startVn(goa, [a]);
      copy.foldersIn(newCopyRoot)['Goa'] = [
        FolderRow(
          mediaStoreId: 601,
          fileName: nameOf(1),
          sizeBytes: 1001,
          pending: false,
        ),
      ];
      restart();
      await service.recoverAtStart();
      final jobs = <CopyJob>[];
      final sub = service.localJobs.listen(jobs.add);
      addTearDown(sub.cancel);

      await service.resumeCopy(jobId);
      await pumpEventQueue();

      expect(copy.starts, isEmpty);
      expect(jobs.single.state, CopyState.finished);
      expect(jobs.single.jobId, jobId);
      expect(jobs.single.copied.single.copyMediaStoreId, 601);
      expect(service.lastLocalJob, jobs.single);

      await service.finishJob(jobId);
      expect(await h.media.phoneState.copyJobPlan(), isNull);
      expect(await copyIdsOf(goa), {601});
    });

    test('cancelCopy deletes the copies it recorded (guarded) and their '
        'rows, and ends the session it started', () async {
      final (goa, [a, _, _], jobId) = await interrupted();
      editors.existing = {601};

      await service.cancelCopy(jobId);

      expect(editors.deleteAsked.single, [
        CopyFileRef(
          mediaStoreId: 601,
          folderName: 'Goa',
          fileName: nameOf(1),
          root: CopyRoot.pictures,
        ),
      ]);
      expect(await copiesOf(goa), isEmpty);
      expect(await sessions.editState(goa), isNull);
      expect(await h.media.phoneState.copyJobPlan(), isNull);
      expect(service.lastLocalJob!.state, CopyState.cancelled);
      expect(service.lastLocalJob!.copied.single.clipId, a);
    });

    test(
      'a recovered copy that cannot be deleted on cancel stays recorded',
      () async {
        final (goa, _, jobId) = await interrupted();
        editors.deleteReport = const DeleteReport(refused: {601});

        await service.cancelCopy(jobId);

        expect(await copyIdsOf(goa), {601});
        expect(await sessions.sessionOf(goa), isNotNull);
        expect(service.lastLocalJob!.undeleted.single.copyMediaStoreId, 601);
      },
    );

    test('jobContext gives the editor and startedSession while the plan is '
        'saved, also after a restart, and null once it is removed', () async {
      final (_, _, jobId) = await interrupted();

      expect(await service.jobContext(jobId), (
        editor: EditorApp.vn,
        startedSession: true,
      ));
      expect(await service.jobContext('1-1'), isNull);

      await service.cancelCopy(jobId);
      expect(await service.jobContext(jobId), isNull);
    });

    test('an add job reports startedSession false', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      await service.sendOriginals(goa, EditorApp.capcut, [a]);
      final plan = await service.planCopy(goa, EditorApp.capcut, [b]);
      final jobId = await service.startCopy(plan);

      expect(await service.jobContext(jobId), (
        editor: EditorApp.capcut,
        startedSession: false,
      ));
    });
  });

  group('Android stops TakeTray mid-copy (Review Focus 1)', () {
    test('no pending file is left, every finished copy is recorded once, '
        'none twice, Try again copies only the rest, and the session is '
        'never stuck', () async {
      final goa = await reel('Goa');
      final [a, b, c, d] = await clipsIn(goa, [1, 2, 3, 4]);
      final jobId = await startVn(goa, [a, b, c, d]);
      // a finished and was recorded; b finished but its event never reached
      // Dart; c was half written when Android stopped the process.
      await service.applyJob(progress([copied(a, 601, nameOf(1), size: 1001)]));
      copy.foldersIn(newCopyRoot)['Goa'] = [
        FolderRow(
          mediaStoreId: 601,
          fileName: nameOf(1),
          sizeBytes: 1001,
          pending: false,
        ),
        FolderRow(
          mediaStoreId: 602,
          fileName: nameOf(2),
          sizeBytes: 1002,
          pending: false,
        ),
        FolderRow(
          mediaStoreId: 603,
          fileName: nameOf(3),
          sizeBytes: 300,
          pending: true,
        ),
      ];
      restart();

      final job = (await service.recoverAtStart())!;
      expect(job.state, CopyState.interrupted);
      expect(job.done, 2);
      expect(
        copy.foldersIn(newCopyRoot)['Goa']!.where((r) => r.pending),
        isEmpty,
      );
      expect(await copyIdsOf(goa), {601, 602});

      await service.resumeCopy(jobId);
      expect([for (final i in copy.starts.single.items) i.clipId], [c, d]);
      await service.applyJob(progress([copied(c, 604, nameOf(3))]));
      // The activity is re-created mid-job: the in-process job is applied
      // again.
      service = make();
      expect(await service.recoverAtStart(), isNull);
      progress([
        copied(c, 604, nameOf(3)),
        copied(d, 605, nameOf(4)),
      ], state: CopyState.finished);
      await service.finishJob(jobId);

      final rows = await copiesOf(goa);
      expect([for (final r in rows) r.clipId], [a, b, c, d]);
      expect([for (final r in rows) r.copyMediaStoreId], [601, 602, 604, 605]);
      expect(await h.media.phoneState.copyJobPlan(), isNull);
      expect(copy.job, isNull);
      expect(await sessions.sessionOf(goa), isNotNull);
    });

    test('stopped before any copy finished, then Stop: the session ends and '
        'no plan is left', () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1, 2]);
      final jobId = await startVn(goa, ids);
      copy.foldersIn(newCopyRoot)['Goa'] = [
        FolderRow(
          mediaStoreId: 601,
          fileName: nameOf(1),
          sizeBytes: 3,
          pending: true,
        ),
      ];
      restart();

      expect((await service.recoverAtStart())!.done, 0);
      await service.cancelCopy(jobId);

      expect(copy.foldersIn(newCopyRoot)['Goa'], isEmpty);
      expect(await sessions.editState(goa), isNull);
      expect(await h.media.phoneState.copyJobPlan(), isNull);
    });
  });

  group('the serial queue', () {
    test('two mutating calls never interleave', () async {
      final gated = _GatedEditors();
      editors = gated;
      service = make();
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      await recordCopy(goa, a, 501, nameOf(1));
      await recordCopy(goa, b, 502, nameOf(2));
      gated
        ..existing = {501, 502}
        ..gate = Completer<void>();

      final leaving = service.beforeClipsLeaveReel(goa, {a});
      final verify = service.verifyCopies(goa);
      await pumpEventQueue();
      expect(gated.calls, ['deleteCopies:waiting']);

      gated.gate!.complete();
      expect(await leaving, 1);
      await verify;
      expect(gated.calls, [
        'deleteCopies:waiting',
        'deleteCopies',
        'existingCopies',
      ]);
      expect(await copyIdsOf(goa), {502});
    });

    test('a failing call does not stop the queue', () async {
      editors = _ThrowingExisting();
      service = make();
      final goa = await reel('Goa');
      final [a] = await clipsIn(goa, [1]);
      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      await recordCopy(goa, a, 501, nameOf(1));

      await expectLater(service.verifyCopies(goa), throwsStateError);
      expect(await service.beforeClipsLeaveReel(goa, {a}), 1);
    });
  });

  group('doneEditing is never stuck (fix round 1)', () {
    Future<(int, List<int>, String)> twoCopiesStarted() async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1, 2]);
      final jobId = await startVn(goa, ids);
      editors.existing = {601, 602};
      return (goa, ids, jobId);
    }

    void expectSettled(int goa, String jobId) {
      expect(copy.job, isNull, reason: 'the engine result is cleared');
    }

    test(
      'a finished job whose Continue was never tapped: its copies are '
      'recorded, deleted, and the plan, the result and the session go',
      () async {
        final (goa, [a, b], jobId) = await twoCopiesStarted();
        progress([
          copied(a, 601, nameOf(1)),
          copied(b, 602, nameOf(2)),
        ], state: CopyState.finished);

        final result = await service.doneEditing(goa);

        expect(
          result,
          const DoneEditingResult(editor: EditorApp.vn, freedBytes: 20),
        );
        expect(editors.existing, isEmpty);
        expect(await sessions.editState(goa), isNull);
        expect(await h.media.phoneState.copyJobPlan(), isNull);
        expect(await service.jobContext(jobId), isNull);
        expectSettled(goa, jobId);
      },
    );

    test(
      'a cancelled job: the copy it could not delete is deleted now',
      () async {
        final (goa, [a, b], jobId) = await twoCopiesStarted();
        progress([copied(a, 601, nameOf(1)), copied(b, 602, nameOf(2))]);
        editors.existing = {602};
        copy.emit(
          copy.job!.copyWith(
            state: CopyState.cancelled,
            copied: [copied(a, 601, nameOf(1))],
            undeleted: [copied(b, 602, nameOf(2))],
          ),
        );

        await service.doneEditing(goa);

        expect(editors.existing, isEmpty);
        expect(editors.deleteAsked.single.single.mediaStoreId, 602);
        expect(await sessions.editState(goa), isNull);
        expect(await h.media.phoneState.copyJobPlan(), isNull);
        expectSettled(goa, jobId);
      },
    );

    for (final state in [CopyState.spaceFull, CopyState.interrupted]) {
      test(
        'a ${state.name} job: the copies made are deleted, the job goes',
        () async {
          final (goa, [a, _], jobId) = await twoCopiesStarted();
          progress([copied(a, 601, nameOf(1))], state: state);

          final result = await service.doneEditing(goa);

          expect(result.freedBytes, 10);
          expect(editors.existing, {602});
          expect(await sessions.editState(goa), isNull);
          expect(await h.media.phoneState.copyJobPlan(), isNull);
          expectSettled(goa, jobId);
        },
      );
    }

    test('a plan left after a restart (no engine job): the copies recovery '
        'found are deleted and the plan goes', () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1, 2]);
      final jobId = await startVn(goa, ids);
      copy.foldersIn(newCopyRoot)['Goa'] = [
        FolderRow(
          mediaStoreId: 601,
          fileName: nameOf(1),
          sizeBytes: 1001,
          pending: false,
        ),
      ];
      editors.existing = {601};
      restart();
      await service.recoverAtStart();

      final result = await service.doneEditing(goa);

      expect(result.freedBytes, 1001);
      expect(editors.existing, isEmpty);
      expect(await sessions.editState(goa), isNull);
      expect(await h.media.phoneState.copyJobPlan(), isNull);
      expect(await service.jobContext(jobId), isNull);
    });

    test(
      'a saved plan and no engine job and no recovery yet: still settled',
      () async {
        final goa = await reel('Goa');
        final ids = await clipsIn(goa, [1]);
        await startVn(goa, ids);
        restart();

        await service.doneEditing(goa);

        expect(await sessions.editState(goa), isNull);
        expect(await h.media.phoneState.copyJobPlan(), isNull);
      },
    );

    test(
      'a running job for the reel still refuses, and settles nothing',
      () async {
        final (goa, [a, _], jobId) = await twoCopiesStarted();
        progress([copied(a, 601, nameOf(1))]);

        await expectLater(service.doneEditing(goa), throwsStateError);

        expect(copy.job!.state, CopyState.running);
        expect(copy.calls, isNot(contains('clear')));
        expect((await h.media.phoneState.copyJobPlan())!.jobId, jobId);
        expect(editors.calls, isNot(contains('deleteCopies')));
      },
    );

    test(
      "another reel's job running does not stop this reel's Done editing",
      () async {
        final goa = await reel('Goa');
        final paris = await reel('Paris');
        final goaIds = await clipsIn(goa, [1]);
        await service.sendOriginals(goa, EditorApp.capcut, goaIds);
        final parisIds = await clipsIn(paris, [2]);
        await startVn(paris, parisIds);

        final result = await service.doneEditing(goa);

        expect(result.editor, EditorApp.capcut);
        expect(await sessions.editState(goa), isNull);
        expect(copy.job!.state, CopyState.running);
        expect(await h.media.phoneState.copyJobPlan(), isNotNull);
        expect(copy.calls, isNot(contains('clear')));
      },
    );

    test(
      'a delete that fails after the stale job was settled: '
      'CopiesNotDeleted once, and the retry works (no job in the way)',
      () async {
        final (goa, [a, b], jobId) = await twoCopiesStarted();
        progress([
          copied(a, 601, nameOf(1)),
          copied(b, 602, nameOf(2)),
        ], state: CopyState.finished);
        editors.failNext('deleteCopies');

        await expectLater(
          service.doneEditing(goa),
          throwsA(isA<CopiesNotDeleted>()),
        );
        expect(await h.media.phoneState.copyJobPlan(), isNull);
        expect(await service.jobContext(jobId), isNull);
        expect(await copyIdsOf(goa), {601, 602});

        final result = await service.doneEditing(goa);
        expect(result.freedBytes, 20);
        expect(await sessions.editState(goa), isNull);
      },
    );

    test('a copy the guard refuses does not block Done editing: it is '
        'reported, its row goes with the session, and the file is an orphan '
        'on the storage screen', () async {
      final goa = await reel('Goa');
      final [a, b, c] = await clipsIn(goa, [1, 2, 3]);
      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      await recordCopy(goa, a, 501, nameOf(1));
      await recordCopy(goa, b, 502, nameOf(2));
      await recordCopy(goa, c, 503, nameOf(3));
      editors
        ..deleteReport = const DeleteReport(
          deleted: {501},
          gone: {503},
          refused: {502},
        )
        ..files = [
          CopyFolderFile(
            mediaStoreId: 502,
            folderName: 'Goa',
            fileName: nameOf(2),
            sizeBytes: 100,
            ownedByTakeTray: true,
          ),
        ];

      final result = await service.doneEditing(goa);

      expect(
        result,
        const DoneEditingResult(
          editor: EditorApp.vn,
          freedBytes: 100,
          leftBehind: 1,
        ),
      );
      expect(await sessions.editState(goa), isNull);
      final overview = await service.storage();
      expect(overview.orphans.single.files.single.mediaStoreId, 502);
    });

    test('refused and failed together: CopiesNotDeleted, the refused row '
        'stays too (the retry reports it)', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      await recordCopy(goa, a, 501, nameOf(1));
      await recordCopy(goa, b, 502, nameOf(2));
      editors.deleteReport = const DeleteReport(refused: {501}, failed: {502});

      await expectLater(
        service.doneEditing(goa),
        throwsA(isA<CopiesNotDeleted>()),
      );
      expect(await copyIdsOf(goa), {501, 502});
      expect(await sessions.sessionOf(goa), isNotNull);
    });
  });

  group('the session-protecting lines of recoverAtStart (fix round 1)', () {
    test('an activity re-created before the first file finished keeps the '
        "running job's session (empty so far); the first file is recorded "
        'afterwards', () async {
      final goa = await reel('Goa');
      final [a] = await clipsIn(goa, [1]);
      await startVn(goa, [a]);
      service = make();

      expect(await service.recoverAtStart(), isNull);

      expect(await sessions.sessionOf(goa), isNotNull);
      editors.existing = {601};
      await service.applyJob(progress([copied(a, 601, nameOf(1))]));
      expect(await copyIdsOf(goa), {601});
      expect(editors.calls, isNot(contains('deleteCopies')));
    });

    test('with no plan at all, a session with no copies and no sent rows (a '
        'share cut short, a first copy that never started) ends; one with '
        'sent rows stays', () async {
      final empty = await reel('Empty');
      final sent = await reel('Sent');
      await sessions.startSession(empty, EditorApp.capcut, 'Empty');
      final sentIds = await clipsIn(sent, [1]);
      await service.sendOriginals(sent, EditorApp.edits, sentIds);
      restart();

      await service.recoverAtStart();

      expect(await sessions.sessionOf(empty), isNull);
      expect(await sessions.sessionOf(sent), isNotNull);
    });
  });

  group('survivors of the review (fix round 1)', () {
    test('sendOriginals leaves out a clip of another reel', () async {
      final goa = await reel('Goa');
      final paris = await reel('Paris');
      final [a] = await clipsIn(goa, [1]);
      final [x] = await clipsIn(paris, [2]);

      final outcome = await service.sendOriginals(goa, EditorApp.capcut, [
        a,
        x,
      ]);

      expect(outcome, const SendOutcome(SendResult.sent, 1));
      expect(editors.sent.single.$2, [await refOf(a)]);
      expect((await sessions.editState(goa))!.sentIds, {a});
    });

    test('startCopy skips a clip that got a copy between the plan and the '
        'start', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      final plan = await service.planCopy(goa, EditorApp.vn, [a, b]);
      await recordCopy(goa, a, 501, nameOf(1));
      editors.existing = {501};

      await service.startCopy(plan);

      expect([for (final i in copy.starts.single.items) i.clipId], [b]);
    });

    test("resumeCopy of the engine's own spaceFull job resumes it", () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1]);
      final jobId = await startVn(goa, ids);
      progress(const [], state: CopyState.spaceFull);

      await service.resumeCopy(jobId);

      expect(copy.calls, contains('resume'));
      expect(copy.job!.state, CopyState.running);
    });

    test('resumeCopy of another id while the engine holds a job: CopyBusy, '
        'the engine is not touched', () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1]);
      await startVn(goa, ids);

      await expectLater(service.resumeCopy('9-9'), throwsA(isA<CopyBusy>()));

      expect(copy.calls, isNot(contains('resume')));
      expect(copy.starts, hasLength(1));
    });

    test('resumeCopy after a restart for a plan whose session is gone: '
        'StateError, nothing started', () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1]);
      final jobId = await startVn(goa, ids);
      await sessions.endSession(goa);
      restart();

      await expectLater(service.resumeCopy(jobId), throwsStateError);

      expect(copy.starts, isEmpty);
    });

    test('resumeCopy after a restart for an id that is not the saved plan: '
        'StateError, nothing started', () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1]);
      await startVn(goa, ids);
      restart();

      await expectLater(service.resumeCopy('$goa-1'), throwsStateError);

      expect(copy.starts, isEmpty);
    });

    test('a copy of a clip that left the reel, when the delete itself throws, '
        'stays recorded for Done editing', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      await startVn(goa, [a, b]);
      await h.media.clips.removeClipsFromReel(goa, [b]);
      editors.failNext('deleteCopies');

      await service.applyJob(progress([copied(b, 602, nameOf(2))]));

      expect(await copyIdsOf(goa), {602});
    });

    test(
      'a copy deleted for a leaving clip is not recorded again by a later '
      'event of the job, even if the clip is back in the reel (Undo)',
      () async {
        final goa = await reel('Goa');
        final [a, b] = await clipsIn(goa, [1, 2]);
        await startVn(goa, [a, b]);
        await service.applyJob(
          progress([copied(a, 601, nameOf(1)), copied(b, 602, nameOf(2))]),
        );
        editors.existing = {601, 602};
        expect(await service.beforeClipsLeaveReel(goa, {b}), 1);

        await service.applyJob(
          progress([copied(a, 601, nameOf(1)), copied(b, 602, nameOf(2))]),
        );

        expect(await copyIdsOf(goa), {601});
      },
    );

    test('a MediaStore id a verify forgot, reused by a copy of a later job, '
        'is recorded', () async {
      final goa = await reel('Goa');
      final [a] = await clipsIn(goa, [1]);
      final first = await startVn(goa, [a]);
      await service.applyJob(progress([copied(a, 601, nameOf(1))]));
      editors.existing = {};
      await service.verifyCopies(goa);
      progress([copied(a, 601, nameOf(1))], state: CopyState.finished);
      await service.finishJob(first);
      h.media.clock.advance(const Duration(seconds: 1));
      await startVn(goa, [a]);

      await service.applyJob(progress([copied(a, 601, nameOf(1))]));

      expect(await copyIdsOf(goa), {601});
    });

    test(
      'beforeReelDelete cancels the engine job even when no plan is saved',
      () async {
        final goa = await reel('Goa');
        final [a] = await clipsIn(goa, [1]);
        await sessions.startSession(goa, EditorApp.vn, 'Goa');
        await recordCopy(goa, a, 501, nameOf(1));
        editors.existing = {501};
        copy.emit(
          CopyJob(
            jobId: '$goa-9',
            reelId: goa,
            folderName: 'Goa',
            state: CopyState.finished,
            total: 1,
            done: 1,
            bytesDone: 1,
            bytesTotal: 1,
            copied: const [],
            failedClipIds: const [],
            undeleted: const [],
          ),
        );

        await service.beforeReelDelete(goa);

        expect(copy.calls, containsAllInOrder(['cancel', 'clear']));
        expect(copy.job, isNull);
        expect(await sessions.editState(goa), isNull);
      },
    );

    test('beforeReelDelete removes a plan left after a restart (no engine '
        'job), and the copies recovery recorded', () async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1, 2]);
      await startVn(goa, ids);
      copy.foldersIn(newCopyRoot)['Goa'] = [
        FolderRow(
          mediaStoreId: 601,
          fileName: nameOf(1),
          sizeBytes: 1001,
          pending: false,
        ),
      ];
      editors.existing = {601};
      restart();
      await service.recoverAtStart();

      await service.beforeReelDelete(goa);

      expect(await h.media.phoneState.copyJobPlan(), isNull);
      expect(editors.existing, isEmpty);
      expect(await sessions.editState(goa), isNull);
    });
  });

  group('Done editing before the recovery ran (fix round 2, I5)', () {
    /// A reel with a VN job of three clips that Android stopped: the folder
    /// holds the finished copy of clip 1, a half-written one of clip 2 and a
    /// finished file that is no plan item's.
    Future<(int, String)> stoppedMidCopy() async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1, 2, 3]);
      final jobId = await startVn(goa, ids);
      copy.foldersIn(newCopyRoot)['Goa'] = [
        FolderRow(
          mediaStoreId: 601,
          fileName: nameOf(1),
          sizeBytes: 1001,
          pending: false,
        ),
        FolderRow(
          mediaStoreId: 602,
          fileName: nameOf(2),
          sizeBytes: 50,
          pending: true,
        ),
        const FolderRow(
          mediaStoreId: 699,
          fileName: 'other.mp4',
          sizeBytes: 77,
          pending: false,
        ),
      ];
      editors
        ..existing = {601, 699}
        ..files = [
          const CopyFolderFile(
            mediaStoreId: 699,
            folderName: 'Goa',
            fileName: 'other.mp4',
            sizeBytes: 77,
            ownedByTakeTray: true,
          ),
        ];
      restart();
      return (goa, jobId);
    }

    test('the finished copy of an item is recorded, then deleted and '
        'counted; the half-written row is swept; a file that is no item '
        'stays and is an orphan; the plan and the session go', () async {
      final (goa, jobId) = await stoppedMidCopy();

      final result = await service.doneEditing(goa);

      expect(result.freedBytes, 1001);
      expect(result.leftBehind, 0);
      expect(editors.deleteAsked.single, [
        CopyFileRef(
          mediaStoreId: 601,
          folderName: 'Goa',
          fileName: nameOf(1),
          root: CopyRoot.pictures,
        ),
      ]);
      expect(editors.existing, {699});
      expect(
        copy.foldersIn(newCopyRoot)['Goa']!.where((r) => r.pending),
        isEmpty,
      );
      expect(await sessions.editState(goa), isNull);
      expect(await h.media.phoneState.copyJobPlan(), isNull);
      expect(await service.jobContext(jobId), isNull);
      final overview = await service.storage();
      expect(overview.orphans.single.files.single.mediaStoreId, 699);
    });

    test(
      'a recovery that fails leaves the plan, the session and the files '
      'alone; Done editing throws, and works once the phone answers',
      () async {
        final (goa, _) = await stoppedMidCopy();
        copy.failNext('ownRowsIn');

        await expectLater(
          service.doneEditing(goa),
          throwsA(isA<PlatformException>()),
        );
        expect(await h.media.phoneState.copyJobPlan(), isNotNull);
        expect(await sessions.sessionOf(goa), isNotNull);
        expect(editors.existing, {601, 699});

        final result = await service.doneEditing(goa);
        expect(result.freedBytes, 1001);
        expect(editors.existing, {699});
      },
    );

    test('when the engine still holds the job there is no recovery: no '
        'deletePendingIn, the job is applied', () async {
      final goa = await reel('Goa');
      final [a] = await clipsIn(goa, [1]);
      await startVn(goa, [a]);
      editors.existing = {601};
      progress([copied(a, 601, nameOf(1))], state: CopyState.finished);

      final result = await service.doneEditing(goa);

      expect(result.freedBytes, 10);
      expect(copy.calls, isNot(contains('deletePendingIn')));
    });

    test("a plan of another reel is not recovered by this reel's Done "
        'editing', () async {
      final goa = await reel('Goa');
      final paris = await reel('Paris');
      final goaIds = await clipsIn(goa, [1]);
      await service.sendOriginals(goa, EditorApp.capcut, goaIds);
      final parisIds = await clipsIn(paris, [2]);
      await startVn(paris, parisIds);
      restart();

      await service.doneEditing(goa);

      expect(copy.calls, isNot(contains('deletePendingIn')));
      expect(await h.media.phoneState.copyJobPlan(), isNotNull);
    });
  });

  group('a job the engine will not clear yet (fix round 2, M12)', () {
    late _StubbornClear stubborn;

    setUp(() {
      stubborn = _StubbornClear();
      copy = stubborn;
      service = make();
    });

    test('Done editing keeps the plan and throws; the retry settles it and '
        'copying works again', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      final jobId = await startVn(goa, [a]);
      progress(const [], state: CopyState.finished);
      stubborn.ignored = 1;

      await expectLater(service.doneEditing(goa), throwsStateError);
      expect((await h.media.phoneState.copyJobPlan())!.jobId, jobId);
      expect(copy.job, isNotNull);
      expect(await sessions.sessionOf(goa), isNotNull);

      await service.doneEditing(goa);
      expect(copy.job, isNull);
      expect(await h.media.phoneState.copyJobPlan(), isNull);

      final next = await service.planCopy(goa, EditorApp.vn, [b]);
      expect(next.startsSession, isTrue);
      await service.startCopy(next);
    });

    test(
      'finishJob keeps the plan and throws; a second try finishes',
      () async {
        final goa = await reel('Goa');
        final [a] = await clipsIn(goa, [1]);
        final jobId = await startVn(goa, [a]);
        progress(const [], state: CopyState.finished);
        stubborn.ignored = 1;

        await expectLater(service.finishJob(jobId), throwsStateError);
        expect(await h.media.phoneState.copyJobPlan(), isNotNull);

        await service.finishJob(jobId);
        expect(copy.job, isNull);
        expect(await h.media.phoneState.copyJobPlan(), isNull);
      },
    );

    test(
      'cancelCopy keeps the plan and throws; a second try cancels',
      () async {
        final goa = await reel('Goa');
        final [a] = await clipsIn(goa, [1]);
        final jobId = await startVn(goa, [a]);
        stubborn.ignored = 1;

        await expectLater(service.cancelCopy(jobId), throwsStateError);
        expect(await h.media.phoneState.copyJobPlan(), isNotNull);

        await service.cancelCopy(jobId);
        expect(copy.job, isNull);
        expect(await h.media.phoneState.copyJobPlan(), isNull);
      },
    );

    test('the job is announced as cleared only when it really was', () async {
      final ids = <String>[];
      final sub = service.clearedJobs.listen(ids.add);
      addTearDown(sub.cancel);
      final goa = await reel('Goa');
      final [a] = await clipsIn(goa, [1]);
      final jobId = await startVn(goa, [a]);
      progress(const [], state: CopyState.finished);
      stubborn.ignored = 1;

      await expectLater(service.finishJob(jobId), throwsStateError);
      await pumpEventQueue();
      expect(ids, isEmpty);

      await service.finishJob(jobId);
      await pumpEventQueue();
      expect(ids, [jobId]);
    });
  });

  group('clearedJobs (fix round 1)', () {
    test('finishJob, cancelCopy and a settling Done editing announce the '
        'job once; a cancel of an unknown id announces nothing', () async {
      final ids = <String>[];
      final sub = service.clearedJobs.listen(ids.add);
      addTearDown(sub.cancel);
      final goa = await reel('Goa');
      final [a] = await clipsIn(goa, [1]);
      final first = await startVn(goa, [a]);
      await service.cancelCopy('9-9');
      await pumpEventQueue();
      expect(ids, isEmpty);

      await service.cancelCopy(first);
      await pumpEventQueue();
      expect(ids, [first]);

      h.media.clock.advance(const Duration(seconds: 1));
      final second = await startVn(goa, [a]);
      progress(const [], state: CopyState.finished);
      await service.finishJob(second);
      await pumpEventQueue();
      expect(ids, [first, second]);

      h.media.clock.advance(const Duration(seconds: 1));
      final paris = await reel('Paris');
      final [b] = await clipsIn(paris, [2]);
      final third = await startVn(paris, [b]);
      progress(const [], state: CopyState.finished);
      await service.doneEditing(paris);
      await pumpEventQueue();
      expect(ids, [first, second, third]);
    });
  });

  group('final review fixes (Phase 8)', () {
    /// A reel with a VN job of three clips that Android stopped: the folder
    /// holds the finished copy of clip 1, a half-written one of clip 2 and a
    /// finished file that is no plan item's. Nothing has recovered yet.
    Future<(int, String)> stoppedMidCopy() async {
      final goa = await reel('Goa');
      final ids = await clipsIn(goa, [1, 2, 3]);
      final jobId = await startVn(goa, ids);
      copy.foldersIn(newCopyRoot)['Goa'] = [
        FolderRow(
          mediaStoreId: 601,
          fileName: nameOf(1),
          sizeBytes: 1001,
          pending: false,
        ),
        FolderRow(
          mediaStoreId: 602,
          fileName: nameOf(2),
          sizeBytes: 50,
          pending: true,
        ),
        const FolderRow(
          mediaStoreId: 699,
          fileName: 'other.mp4',
          sizeBytes: 77,
          pending: false,
        ),
      ];
      editors
        ..existing = {601, 699}
        ..files = [
          const CopyFolderFile(
            mediaStoreId: 699,
            folderName: 'Goa',
            fileName: 'other.mp4',
            sizeBytes: 77,
            ownedByTakeTray: true,
          ),
        ];
      restart();
      return (goa, jobId);
    }

    group('Delete reel and Stop before the recovery ran (M-2)', () {
      test('Delete reel: the finished copy is recorded and deleted, the '
          'half-written row is swept, a file that is no item stays an '
          'orphan, the plan and the session go', () async {
        final (goa, jobId) = await stoppedMidCopy();

        await service.beforeReelDelete(goa);

        expect(editors.existing, {699});
        expect(
          copy.foldersIn(newCopyRoot)['Goa']!.where((r) => r.pending),
          isEmpty,
        );
        expect(await sessions.editState(goa), isNull);
        expect(await h.media.phoneState.copyJobPlan(), isNull);
        expect(await service.jobContext(jobId), isNull);
        final overview = await service.storage();
        expect(overview.orphans.single.files.single.mediaStoreId, 699);
      });

      test(
        'Stop: the same, and the job ends cancelled with its copy',
        () async {
          final (goa, jobId) = await stoppedMidCopy();

          await service.cancelCopy(jobId);

          expect(editors.existing, {699});
          expect(
            copy.foldersIn(newCopyRoot)['Goa']!.where((r) => r.pending),
            isEmpty,
          );
          expect(await sessions.editState(goa), isNull);
          expect(await h.media.phoneState.copyJobPlan(), isNull);
          expect(service.lastLocalJob!.state, CopyState.cancelled);
          expect(service.lastLocalJob!.copied.single.copyMediaStoreId, 601);
        },
      );

      test('a recovery that fails leaves everything alone; Delete reel and '
          'Stop throw, and work once the phone answers', () async {
        final (goa, jobId) = await stoppedMidCopy();
        copy.failNext('ownRowsIn');

        await expectLater(
          service.beforeReelDelete(goa),
          throwsA(isA<PlatformException>()),
        );
        expect(await h.media.phoneState.copyJobPlan(), isNotNull);
        expect(await sessions.sessionOf(goa), isNotNull);
        expect(editors.existing, {601, 699});

        copy.failNext('ownRowsIn');
        await expectLater(
          service.cancelCopy(jobId),
          throwsA(isA<PlatformException>()),
        );
        expect(await h.media.phoneState.copyJobPlan(), isNotNull);
        expect(editors.existing, {601, 699});

        await service.cancelCopy(jobId);
        expect(editors.existing, {699});
        expect(await h.media.phoneState.copyJobPlan(), isNull);
      });

      test('a plan whose session is gone: Stop still deletes the finished '
          'copies, sweeps the half-written row and removes the plan', () async {
        final (goa, jobId) = await stoppedMidCopy();
        await sessions.endSession(goa);

        await service.cancelCopy(jobId);

        expect(editors.existing, {699});
        expect(
          copy.foldersIn(newCopyRoot)['Goa']!.where((r) => r.pending),
          isEmpty,
        );
        expect(await h.media.phoneState.copyJobPlan(), isNull);
      });

      test('with the engine holding the job there is no recovery: the '
          'folder is not swept', () async {
        final goa = await reel('Goa');
        final [a] = await clipsIn(goa, [1]);
        final jobId = await startVn(goa, [a]);
        progress([copied(a, 601, nameOf(1))]);
        editors.existing = {601};

        await service.cancelCopy(jobId);

        expect(copy.calls, isNot(contains('deletePendingIn')));
        expect(copy.calls, isNot(contains('ownRowsIn')));
        expect(await h.media.phoneState.copyJobPlan(), isNull);
      });
    });

    group('a recovered job that copied everything (M-4)', () {
      Future<(int, String)> allCopied() async {
        final goa = await reel('Goa');
        final ids = await clipsIn(goa, [1, 2, 3]);
        final jobId = await startVn(goa, ids);
        copy.foldersIn(newCopyRoot)['Goa'] = [
          for (var i = 1; i <= 3; i++)
            FolderRow(
              mediaStoreId: 600 + i,
              fileName: nameOf(i),
              sizeBytes: 1000 + i,
              pending: false,
            ),
        ];
        editors.existing = {601, 602, 603};
        restart();
        return (goa, jobId);
      }

      test('is finished, not "Copying stopped"; finishing it keeps the '
          'copies and the session and removes the plan', () async {
        final (goa, jobId) = await allCopied();

        final job = (await service.recoverAtStart())!;

        expect(job.state, CopyState.finished);
        expect(job.done, 3);
        expect(job.total, 3);
        expect(job.copied, hasLength(3));
        expect(job.failedClipIds, isEmpty);
        expect(service.lastLocalJob, job);

        await service.finishJob(jobId);
        expect(await copyIdsOf(goa), {601, 602, 603});
        expect(await sessions.sessionOf(goa), isNotNull);
        expect(await h.media.phoneState.copyJobPlan(), isNull);
      });

      test('one clip short is still "Copying stopped" (interrupted)', () async {
        final (_, _) = await allCopied();
        copy.foldersIn(newCopyRoot)['Goa'] = [
          for (var i = 1; i <= 2; i++)
            FolderRow(
              mediaStoreId: 600 + i,
              fileName: nameOf(i),
              sizeBytes: 1000 + i,
              pending: false,
            ),
        ];

        final job = (await service.recoverAtStart())!;

        expect(job.state, CopyState.interrupted);
        expect(job.done, 2);
      });

      test(
        'a job with no items recorded is interrupted, not finished',
        () async {
          final goa = await reel('Goa');
          final ids = await clipsIn(goa, [1, 2]);
          await startVn(goa, ids);
          restart();

          final job = (await service.recoverAtStart())!;

          expect(job.state, CopyState.interrupted);
          expect(job.done, 0);
        },
      );
    });

    group('the words for a stop (M-3)', () {
      test('a job built by the recovery after a restart says TakeTray was '
          "closed; the engine's own jobs never do", () async {
        final (_, jobId) = await stoppedMidCopy();

        final job = (await service.recoverAtStart())!;
        expect(job.state, CopyState.interrupted);
        expect(job.wasClosed, isTrue);

        // Try again: a new engine job, the same id, that stops again while
        // the app is open.
        await service.resumeCopy(jobId);
        copy.emit(copy.job!.copyWith(state: CopyState.interrupted));
        expect(copy.job!.wasClosed, isFalse);
      });

      test('a cancelled recovered job is not "closed"', () async {
        final (_, jobId) = await stoppedMidCopy();
        await service.recoverAtStart();

        await service.cancelCopy(jobId);

        expect(service.lastLocalJob!.state, CopyState.cancelled);
        expect(service.lastLocalJob!.wasClosed, isFalse);
      });
    });

    group('a refused copy does not block a remove, a move or Delete reel '
        '(M-5)', () {
      Future<(int, List<int>)> twoCopies() async {
        final goa = await reel('Goa');
        final ids = await clipsIn(goa, [1, 2, 3]);
        await sessions.startSession(goa, EditorApp.vn, 'Goa');
        await recordCopy(goa, ids[0], 501, nameOf(1));
        await recordCopy(goa, ids[1], 502, nameOf(2));
        await recordCopy(goa, ids[2], 503, nameOf(3));
        editors.existing = {501, 502, 503};
        return (goa, ids);
      }

      test('remove or move: the refused copy is let go (its row goes, the '
          'file stays), the others are deleted and counted', () async {
        final (goa, ids) = await twoCopies();
        editors.deleteReport = const DeleteReport(
          deleted: {501},
          gone: {503},
          refused: {502},
        );

        final count = await service.beforeClipsLeaveReel(goa, ids.toSet());

        expect(count, 2);
        expect(await copiesOf(goa), isEmpty);
        expect(await sessions.sessionOf(goa), isNotNull);
      });

      test('remove or move: only refused copies is no failure', () async {
        final (goa, ids) = await twoCopies();
        editors.deleteReport = const DeleteReport(refused: {501});

        expect(await service.beforeClipsLeaveReel(goa, {ids[0]}), 0);
        expect(await copyIdsOf(goa), {502, 503});
      });

      test('remove or move: a real failure still blocks, the failed row '
          'stays and the deleted one goes', () async {
        final (goa, ids) = await twoCopies();
        editors.deleteReport = const DeleteReport(
          deleted: {501},
          refused: {502},
          failed: {503},
        );

        await expectLater(
          service.beforeClipsLeaveReel(goa, ids.toSet()),
          throwsA(isA<CopiesNotDeleted>()),
        );
        expect(await copyIdsOf(goa), {502, 503});
      });

      test('remove or move: a bridge that throws still blocks', () async {
        final (goa, ids) = await twoCopies();
        editors.failNext('deleteCopies');

        await expectLater(
          service.beforeClipsLeaveReel(goa, ids.toSet()),
          throwsA(isA<CopiesNotDeleted>()),
        );
        expect(await copyIdsOf(goa), {501, 502, 503});
      });

      test('Delete reel: a refused copy is let go, the session ends and '
          'the file shows up on the storage screen', () async {
        final (goa, _) = await twoCopies();
        editors
          ..deleteReport = const DeleteReport(
            deleted: {501, 503},
            refused: {502},
          )
          ..files = [
            CopyFolderFile(
              mediaStoreId: 502,
              folderName: 'Goa',
              fileName: nameOf(2),
              sizeBytes: 100,
              ownedByTakeTray: true,
            ),
          ];

        await service.beforeReelDelete(goa);

        expect(await sessions.editState(goa), isNull);
        final overview = await service.storage();
        expect(overview.orphans.single.files.single.mediaStoreId, 502);
      });

      test(
        'Delete reel: a real failure still blocks and ends nothing',
        () async {
          final (goa, _) = await twoCopies();
          editors.deleteReport = const DeleteReport(
            deleted: {501},
            refused: {502},
            failed: {503},
          );

          await expectLater(
            service.beforeReelDelete(goa),
            throwsA(isA<CopiesNotDeleted>()),
          );
          expect(await sessions.sessionOf(goa), isNotNull);
          expect(await copyIdsOf(goa), {502, 503});
        },
      );
    });
  });

  group('photos in a VN copy (D-205)', () {
    test('VN plan with photos: in shooting order, photo names with their '
        'extension, bytes counted, photos counted', () async {
      final goa = await reel('Goa');
      final [v1, v3] = await clipsIn(goa, [1, 3]);
      final [p2] = await putPhotosInReel(h, goa, [reelPhoto(2)]);

      final plan = await service.planCopy(goa, EditorApp.vn, [v3, p2, v1]);

      expect(plan.clipIds, [v1, p2, v3]);
      expect(plan.photoCount, 1);
      expect(plan.leftOutPhotos, 0);
      expect(plan.needBytes, 1001 + 3002 + 1003);
      await service.startCopy(plan);
      final items = copy.starts.single.items;
      expect([for (final i in items) i.clipId], [v1, p2, v3]);
      expect(
        [for (final i in items) i.fileName],
        [nameOf(1), nameOf(2, ext: 'jpg'), nameOf(3)],
      );
      expect([for (final i in items) i.sizeBytes], [1001, 3002, 1003]);
      expect(items[1].source, await refOf(p2));
    });

    test('a photo and a video that share a second: the later one in '
        'shooting order takes _2 (R13-10)', () async {
      final goa = await reel('Goa');
      final [video] = await clipsIn(goa, [5]);
      final [photo] = await putPhotosInReel(h, goa, [reelPhoto(5)]);

      await startVn(goa, [video, photo]);

      expect(
        [for (final i in copy.starts.single.items) i.fileName],
        [nameOf(5), '2026-10-28_09-05-00_2.jpg'],
      );
    });

    test('photos only: the plan counts their bytes and the space check '
        'sees them', () async {
      final goa = await reel('Goa');
      final [a, b] = await putPhotosInReel(h, goa, [
        reelPhoto(1),
        reelPhoto(2),
      ]);
      editors.bytesFree = 3001 + 3002 + copyReserveBytes - 1;

      final plan = await service.planCopy(goa, EditorApp.vn, [a, b]);

      expect(plan.clipIds, [a, b]);
      expect(plan.photoCount, 2);
      expect(plan.needBytes, 3001 + 3002);
      expect(plan.space.enough, isFalse);
      editors.bytesFree = 3001 + 3002 + copyReserveBytes;
      expect(
        (await service.planCopy(goa, EditorApp.vn, [a, b])).space.enough,
        isTrue,
      );
    });

    test('add mode plans a photo added after the first copy, named against '
        'the files already in the folder (F18)', () async {
      final goa = await reel('Goa');
      final [a] = await clipsIn(goa, [1]);
      await startVn(goa, [a]);
      await service.applyJob(
        progress([copied(a, 601, nameOf(1))], state: CopyState.finished),
      );
      await service.finishJob(copy.starts.single.jobId);
      // A photo taken in the same second as the copied video, added later.
      final [photo] = await putPhotosInReel(h, goa, [
        reelPhoto(1, shot: DateTime.utc(2026, 10, 28, 9, 1)),
      ]);
      editors.existing = {601};

      final plan = await service.planCopy(goa, EditorApp.vn, [a, photo]);

      expect(plan.startsSession, isFalse);
      expect(plan.clipIds, [photo]);
      expect(plan.photoCount, 1);
      await service.startCopy(plan);
      expect(
        copy.starts.last.items.single.fileName,
        '2026-10-28_09-01-00_2.jpg',
      );
    });

    test('a photo already copied is not planned again', () async {
      final goa = await reel('Goa');
      final [photo] = await putPhotosInReel(h, goa, [reelPhoto(2)]);
      await startVn(goa, [photo]);
      await service.applyJob(
        progress([
          copied(photo, 601, nameOf(2, ext: 'jpg')),
        ], state: CopyState.finished),
      );
      await service.finishJob(copy.starts.single.jobId);
      editors.existing = {601};

      final plan = await service.planCopy(goa, EditorApp.vn, [photo]);

      expect(plan.clipIds, isEmpty);
      expect(plan.photoCount, 0);
      expect(plan.leftOutPhotos, 0);
    });

    group('a session from before the update (R13-15)', () {
      test('the plan counts the photos it leaves out; the videos still '
          'copy', () async {
        final old = await reel('Old');
        final [video] = await clipsIn(old, [1]);
        final [p1, p2] = await putPhotosInReel(h, old, [
          reelPhoto(2),
          reelPhoto(3),
        ]);
        await sessions.startSession(old, EditorApp.vn, 'Old');

        final plan = await service.planCopy(old, EditorApp.vn, [video, p1, p2]);

        expect(plan.clipIds, [video]);
        expect(plan.photoCount, 0);
        expect(plan.leftOutPhotos, 2);
        expect(plan.needBytes, 1001);
      });

      test('photos only: nothing to copy, and every photo counted as left '
          'out', () async {
        final old = await reel('Old');
        final [p1] = await putPhotosInReel(h, old, [reelPhoto(2)]);
        await sessions.startSession(old, EditorApp.vn, 'Old');

        final plan = await service.planCopy(old, EditorApp.vn, [p1]);

        expect(plan.clipIds, isEmpty);
        expect(plan.leftOutPhotos, 1);
        expect(plan.needBytes, 0);
      });

      test('a missing photo, a photo of another reel, a photo outside the '
          'ids and a photo with no live clip are not counted', () async {
        final old = await reel('Old');
        final other = await reel('Other');
        final [video] = await clipsIn(old, [1]);
        final [gone, _] = await putPhotosInReel(h, old, [
          reelPhoto(2),
          reelPhoto(3),
        ]);
        final [elsewhere] = await putPhotosInReel(h, other, [reelPhoto(4)]);
        await flagForTest(h, {gone}, missing: true);
        await sessions.startSession(old, EditorApp.vn, 'Old');

        final plan = await service.planCopy(old, EditorApp.vn, [
          video,
          gone,
          elsewhere,
          9999,
        ]);

        expect(plan.clipIds, [video]);
        expect(plan.leftOutPhotos, 0);
      });

      test('a Pictures session and a session to come leave none out', () async {
        final fresh = await reel('Fresh');
        final [video] = await clipsIn(fresh, [1]);
        final [photo] = await putPhotosInReel(h, fresh, [reelPhoto(2)]);

        final first = await service.planCopy(fresh, EditorApp.vn, [
          video,
          photo,
        ]);
        expect(first.leftOutPhotos, 0);
        expect(first.photoCount, 1);

        await sessions.startSession(
          fresh,
          EditorApp.vn,
          'Fresh',
          root: CopyRoot.pictures,
        );
        final again = await service.planCopy(fresh, EditorApp.vn, [
          video,
          photo,
        ]);
        expect(again.leftOutPhotos, 0);
        expect(again.photoCount, 1);
      });

      test('a plan made by hand has none left out', () {
        final plan = CopyPlan(
          reelId: 1,
          editor: EditorApp.vn,
          clipIds: const [],
          needBytes: 0,
          freeBytes: 0,
          space: spaceCheck(needBytes: 0, freeBytes: 0),
          folderName: 'Goa',
          startsSession: false,
        );
        expect(plan.photoCount, 0);
        expect(plan.leftOutPhotos, 0);
      });
    });

    test('photoCountOf counts the photos among live clips, whatever the '
        'ids', () async {
      final goa = await reel('Goa');
      final [video] = await clipsIn(goa, [1]);
      final [p1, p2] = await putPhotosInReel(h, goa, [
        reelPhoto(2),
        reelPhoto(3),
      ]);

      expect(await service.photoCountOf([video, p1, p2, 9999]), 2);
      expect(await service.photoCountOf([video]), 0);
      expect(await service.photoCountOf([]), 0);
    });
  });

  group('the session root (D-204)', () {
    CopyFileRef refIn(CopyRoot root, int id, String folder, String name) =>
        CopyFileRef(
          mediaStoreId: id,
          folderName: folder,
          fileName: name,
          root: root,
        );

    test('a new VN copy starts a Pictures session and sends Pictures in the '
        'request', () async {
      final goa = await reel('Goa');
      final [a] = await clipsIn(goa, [1]);

      final plan = await service.planCopy(goa, EditorApp.vn, [a]);
      expect(plan.root, CopyRoot.pictures);
      await service.startCopy(plan);

      expect((await sessions.sessionOf(goa))!.root, CopyRoot.pictures);
      expect(copy.starts.single.root, CopyRoot.pictures);
      expect((await h.media.phoneState.copyJobPlan())!.root, CopyRoot.pictures);
    });

    for (final editor in [EditorApp.capcut, EditorApp.edits]) {
      test('a new ${editor.name} send starts a Pictures session, and its '
          'add-later copies go to Pictures', () async {
        final goa = await reel('Goa');
        final [a, b] = await clipsIn(goa, [1, 2]);

        await service.sendOriginals(goa, editor, [a]);
        expect((await sessions.sessionOf(goa))!.root, CopyRoot.pictures);

        final plan = await service.planCopy(goa, editor, [b]);
        expect(plan.root, CopyRoot.pictures);
        await service.startCopy(plan);
        expect(copy.starts.single.root, CopyRoot.pictures);
      });
    }

    test('a session from before the update keeps Movies for add-later, '
        'checks, resume and Done editing', () async {
      final goa = await reel('Goa');
      final [a, b, c] = await clipsIn(goa, [1, 2, 3]);
      // Made before the update: the migration left it in Movies.
      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      await recordCopy(goa, a, 501, nameOf(1));
      editors.existing = {501};

      // Add-later: the check, the plan and the job.
      final plan = await service.planCopy(goa, EditorApp.vn, [a, b, c]);
      expect(editors.existingAsked.single, [
        refIn(CopyRoot.movies, 501, 'Goa', nameOf(1)),
      ]);
      expect(plan.root, CopyRoot.movies);
      expect(plan.startsSession, isFalse);
      final jobId = await service.startCopy(plan);
      expect(copy.starts.single.root, CopyRoot.movies);
      expect((await h.media.phoneState.copyJobPlan())!.root, CopyRoot.movies);

      // Android stops TakeTray: the recovery reads the Movies folder only.
      copy.folders['Goa'] = [
        FolderRow(
          mediaStoreId: 602,
          fileName: nameOf(2),
          sizeBytes: 1002,
          pending: false,
        ),
      ];
      restart();
      await service.recoverAtStart();
      expect(copy.rootsAsked, [CopyRoot.movies, CopyRoot.movies]);
      expect(await copyIdsOf(goa), {501, 602});

      // Try again copies the rest into Movies.
      await service.resumeCopy(jobId);
      expect(copy.starts.single.root, CopyRoot.movies);
      expect([for (final i in copy.starts.single.items) i.clipId], [c]);
      await service.applyJob(
        progress([copied(c, 603, nameOf(3))], state: CopyState.finished),
      );
      await service.finishJob(jobId);

      // A check from the reel's page, and Done editing.
      editors.existing = {501, 602, 603};
      await service.verifyCopies(goa);
      expect(editors.existingAsked.last, [
        refIn(CopyRoot.movies, 501, 'Goa', nameOf(1)),
        refIn(CopyRoot.movies, 602, 'Goa', nameOf(2)),
        refIn(CopyRoot.movies, 603, 'Goa', nameOf(3)),
      ]);
      await service.doneEditing(goa);
      expect(editors.deleteAsked.last, [
        refIn(CopyRoot.movies, 501, 'Goa', nameOf(1)),
        refIn(CopyRoot.movies, 602, 'Goa', nameOf(2)),
        refIn(CopyRoot.movies, 603, 'Goa', nameOf(3)),
      ]);
      expect(await sessions.editState(goa), isNull);
    });

    test('a session from before the update leaves photos out of an add-later '
        'plan, as Android refuses an image under Movies (R13-15); a Pictures '
        'session keeps them', () async {
      final old = await reel('Old');
      final [video] = await clipsIn(old, [1]);
      final [photo] = await putPhotosInReel(h, old, [reelPhoto(2)]);
      await sessions.startSession(old, EditorApp.vn, 'Old');
      expect((await sessions.sessionOf(old))!.acceptsPhotos, isFalse);

      final oldPlan = await service.planCopy(old, EditorApp.vn, [video, photo]);
      expect(oldPlan.clipIds, [video]);
      expect(oldPlan.needBytes, 1001);
      await service.startCopy(oldPlan);
      expect([for (final i in copy.starts.single.items) i.clipId], [video]);
      await service.cancelCopy(copy.starts.single.jobId);

      final fresh = await reel('Fresh');
      final [video2] = await clipsIn(fresh, [3]);
      final [photo2] = await putPhotosInReel(h, fresh, [reelPhoto(4)]);
      final freshPlan = await service.planCopy(fresh, EditorApp.vn, [
        video2,
        photo2,
      ]);
      expect(freshPlan.clipIds, [video2, photo2]);
      await service.startCopy(freshPlan);
      expect((await sessions.sessionOf(fresh))!.acceptsPhotos, isTrue);
      expect(
        [for (final i in copy.starts.last.items) i.clipId],
        [video2, photo2],
      );
    });

    test('a start from a plan made before the photos were left out still '
        'copies no photo into a Movies session (R13-15)', () async {
      final old = await reel('Old');
      final [video] = await clipsIn(old, [1]);
      final [photo] = await putPhotosInReel(h, old, [reelPhoto(2)]);
      await sessions.startSession(old, EditorApp.vn, 'Old');

      await service.startCopy(
        CopyPlan(
          reelId: old,
          editor: EditorApp.vn,
          clipIds: [video, photo],
          needBytes: 0,
          freeBytes: 0,
          space: spaceCheck(needBytes: 0, freeBytes: 0),
          folderName: 'Old',
          startsSession: false,
          // Movies is the default: an old session's plan.
        ),
      );

      expect([for (final i in copy.starts.single.items) i.clipId], [video]);
      expect(
        [
          for (final i in (await h.media.phoneState.copyJobPlan())!.items)
            i.clipId,
        ],
        [video],
      );
    });

    test('a saved plan with no root resumes into Movies', () async {
      final goa = await reel('Goa');
      final [a, b] = await clipsIn(goa, [1, 2]);
      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      final jobId = await startVn(goa, [a, b]);
      // The plan as a TakeTray from before the update saved it.
      final saved = (await h.media.phoneState.copyJobPlan())!.toJson()
        ..remove('root');
      await h.media.db
          .into(h.media.db.settings)
          .insertOnConflictUpdate(
            SettingsCompanion.insert(
              key: PhoneStateRepository.copyJobPlanKey,
              value: jsonEncode(saved),
            ),
          );
      expect((await h.media.phoneState.copyJobPlan())!.root, CopyRoot.movies);

      restart();
      await service.recoverAtStart();
      await service.resumeCopy(jobId);

      expect(copy.rootsAsked, [CopyRoot.movies, CopyRoot.movies]);
      expect(copy.starts.single.root, CopyRoot.movies);
    });

    test(
      "deleting a reel deletes its copies under its session's root",
      () async {
        final fresh = await reel('Fresh');
        final [a] = await clipsIn(fresh, [1]);
        await startVn(fresh, [a]);
        await service.applyJob(
          progress([copied(a, 601, nameOf(1))], state: CopyState.finished),
        );
        await service.finishJob(copy.starts.single.jobId);
        final old = await reel('Old');
        final [b] = await clipsIn(old, [2]);
        await sessions.startSession(old, EditorApp.capcut, 'Old');
        await recordCopy(old, b, 502, nameOf(2));
        editors.existing = {601, 502};

        await service.beforeReelDelete(fresh);
        await service.beforeReelDelete(old);

        expect(editors.deleteAsked, [
          [refIn(CopyRoot.pictures, 601, 'Fresh', nameOf(1))],
          [refIn(CopyRoot.movies, 502, 'Old', nameOf(2))],
        ]);
        expect(await sessions.editState(fresh), isNull);
        expect(await sessions.editState(old), isNull);
      },
    );

    test(
      'removing clips deletes their copies under the session root',
      () async {
        final fresh = await reel('Fresh');
        final [a] = await clipsIn(fresh, [1]);
        await startVn(fresh, [a]);
        await service.applyJob(
          progress([copied(a, 601, nameOf(1))], state: CopyState.finished),
        );
        await service.finishJob(copy.starts.single.jobId);
        editors.existing = {601};

        await service.beforeClipsLeaveReel(fresh, {a});

        expect(editors.deleteAsked.single, [
          refIn(CopyRoot.pictures, 601, 'Fresh', nameOf(1)),
        ]);
      },
    );

    test('storage: orphans from both roots, each with its root; deleteOrphans '
        'asks for that root', () async {
      editors.files = [
        const CopyFolderFile(
          mediaStoreId: 800,
          folderName: 'Old',
          fileName: 'b.jpg',
          sizeBytes: 20,
          ownedByTakeTray: true,
          root: CopyRoot.pictures,
        ),
        const CopyFolderFile(
          mediaStoreId: 700,
          folderName: 'Old',
          fileName: 'a.mp4',
          sizeBytes: 10,
          ownedByTakeTray: true,
        ),
        const CopyFolderFile(
          mediaStoreId: 801,
          folderName: 'beach',
          fileName: 'c.mp4',
          sizeBytes: 30,
          ownedByTakeTray: true,
          root: CopyRoot.pictures,
        ),
      ];

      final orphans = (await service.storage()).orphans;

      // By name (ignoring case), then Movies before Pictures.
      expect(orphans, [
        OrphanFolder(
          folderName: 'beach',
          fileCount: 1,
          bytes: 30,
          root: CopyRoot.pictures,
          files: [refIn(CopyRoot.pictures, 801, 'beach', 'c.mp4')],
        ),
        OrphanFolder(
          folderName: 'Old',
          fileCount: 1,
          bytes: 10,
          files: [refIn(CopyRoot.movies, 700, 'Old', 'a.mp4')],
        ),
        OrphanFolder(
          folderName: 'Old',
          fileCount: 1,
          bytes: 20,
          root: CopyRoot.pictures,
          files: [refIn(CopyRoot.pictures, 800, 'Old', 'b.jpg')],
        ),
      ]);
      // Two folders that differ only by their root are two folders.
      expect(
        OrphanFolder(
          folderName: 'Old',
          fileCount: 0,
          bytes: 0,
          files: const [],
        ),
        isNot(
          OrphanFolder(
            folderName: 'Old',
            fileCount: 0,
            bytes: 0,
            files: const [],
            root: CopyRoot.pictures,
          ),
        ),
      );

      final result = await service.deleteOrphans(orphans[2]);
      expect(result, const OrphanDeleteResult.allowed(20));
      expect(editors.deleteRequested.single, [
        refIn(CopyRoot.pictures, 800, 'Old', 'b.jpg'),
      ]);
    });

    test("storage: the busy folder is the job's folder in the job's root "
        'only', () async {
      final goa = await reel('Goa');
      final [a] = await clipsIn(goa, [1]);
      await startVn(goa, [a]);
      editors.files = [
        CopyFolderFile(
          mediaStoreId: 601,
          folderName: 'goa',
          fileName: nameOf(1),
          sizeBytes: 100,
          ownedByTakeTray: true,
          root: CopyRoot.pictures,
        ),
        const CopyFolderFile(
          mediaStoreId: 700,
          folderName: 'Goa',
          fileName: 'old.mp4',
          sizeBytes: 10,
          ownedByTakeTray: true,
        ),
      ];

      final orphans = (await service.storage()).orphans;

      expect(
        [for (final o in orphans) (o.root, o.folderName)],
        [(CopyRoot.movies, 'Goa')],
      );
    });

    test('a new folder name skips names taken in either root', () async {
      // Characterization: copyFolderNames already answers both roots (R13-6).
      final goa = await reel('Goa');
      final [a] = await clipsIn(goa, [1]);
      final bali = await reel('Bali');
      final [b] = await clipsIn(bali, [2]);
      // Goa is taken under Pictures, Bali and Bali (2) under Movies.
      editors.folderNames = ['Bali', 'Bali (2)', 'Goa'];

      final goaPlan = await service.planCopy(goa, EditorApp.vn, [a]);
      expect(goaPlan.folderName, 'Goa (2)');
      await service.startCopy(goaPlan);
      expect((await sessions.sessionOf(goa))!.folderName, 'Goa (2)');
      await service.cancelCopy(copy.starts.single.jobId);

      final sent = await service.sendOriginals(bali, EditorApp.capcut, [b]);
      expect(sent.result, SendResult.sent);
      expect((await sessions.sessionOf(bali))!.folderName, 'Bali (3)');
    });

    test('taken copy names come from the session root only: a file of '
        "another root's folder with the same name takes none", () async {
      final goa = await reel('Goa');
      final [a] = await clipsIn(goa, [1]);
      final [b] = await clipsIn(goa, [2]);
      final paris = await reel('Paris');
      final [c] = await clipsIn(paris, [3]);
      final [d] = await clipsIn(paris, [4]);
      // Goa is an old Movies session; Paris a new Pictures one.
      await sessions.startSession(goa, EditorApp.vn, 'Goa');
      await sessions.startSession(
        paris,
        EditorApp.vn,
        'Paris',
        root: CopyRoot.pictures,
      );
      CopyFolderFile file(CopyRoot root, String folder, String name, int id) =>
          CopyFolderFile(
            mediaStoreId: id,
            folderName: folder,
            fileName: name,
            sizeBytes: 1,
            ownedByTakeTray: false,
            root: root,
          );
      editors.files = [
        file(CopyRoot.pictures, 'Goa', nameOf(1), 900),
        file(CopyRoot.movies, 'Goa', nameOf(2), 901),
        file(CopyRoot.movies, 'Paris', nameOf(3), 902),
        file(CopyRoot.pictures, 'Paris', nameOf(4), 903),
      ];

      await startVn(goa, [a, b]);
      await service.cancelCopy(copy.starts.single.jobId);
      await startVn(paris, [c, d]);

      expect(
        [for (final i in copy.starts.first.items) i.fileName],
        [nameOf(1), nameOf(2).replaceFirst('.mp4', '_2.mp4')],
      );
      expect(
        [for (final i in copy.starts.last.items) i.fileName],
        [nameOf(3), nameOf(4).replaceFirst('.mp4', '_2.mp4')],
      );
    });
  });

  test('logs ids and counts only: no reel, folder or file name', () async {
    final logs = captureLogs();
    final goa = await reel('Secret Goa');
    final [a, b] = await clipsIn(goa, [1, 2]);
    await service.sendOriginals(goa, EditorApp.capcut, [a]);
    final plan = await service.planCopy(goa, EditorApp.capcut, [b]);
    final jobId = await service.startCopy(plan);
    await service.applyJob(progress([copied(b, 602, nameOf(2))]));
    copy.foldersIn(newCopyRoot)['Secret Goa'] = [
      FolderRow(
        mediaStoreId: 602,
        fileName: nameOf(2),
        sizeBytes: 1,
        pending: false,
      ),
    ];
    restart();
    await service.recoverAtStart();
    await service.cancelCopy(jobId);
    editors.failNext('filesInCopyFolders');
    await service.storage();
    await service.doneEditing(goa);

    final text = logs.map((r) => '${r.message} ${r.error}').join('\n');
    expect(text, isNot(contains('Secret')));
    expect(text, isNot(contains('2026-10-28')));
    expect(text, isNot(contains('.mp4')));
  });
}
