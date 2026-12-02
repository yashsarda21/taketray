import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/data/editors/edit_session_service.dart';
import 'package:taketray/data/repositories/phone_state_repository.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/features/editors/views/copy_progress_screen.dart';
import 'package:taketray/features/editors/views/copy_ready_screen.dart';
import 'package:taketray/features/onboarding/view_models/onboarding_controller.dart';
import 'package:taketray/features/practice_guide/practice_samples.dart';
import 'package:taketray/features/practice_guide/practice_scope.dart';
import 'package:taketray/features/practice_guide/practice_seams.dart';
import 'package:taketray/features/practice_guide/view_models/practice_beats.dart';
import 'package:taketray/features/tagging/view_models/pending_clips.dart';
import 'package:taketray/platform/copy_bridge.dart';
import 'package:taketray/router/app_router.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../support/fake_video_player.dart';
import '../../support/reel_videos.dart';
import '../../support/test_app.dart';
import '../../support/vm_harness.dart';
import '../editors/copy_support.dart';
import 'practice_support.dart';

// Proving isolation (Phase 14, D-223): a whole practice guide next to a
// person's own data on a real database file leaves that data exactly as it
// was, and reaches nothing on the phone.
//
// CHARACTERIZATION TESTS (F22). They describe what Tasks 7 to 10 built, so
// they pass the first time they run; they were recorded green first, and
// the mutation checks in task-11-report.md (each a one-line break in the
// practice's isolation, killed here) are what prove they can fail.
//
// "Byte-identical" (D-223): between the moment before Start and the moment
// after Finish (or Leave) has settled, every table's rows are equal (the
// main assertion), and the database file's bytes are equal after its WAL is
// checkpointed into it, with an empty `-wal` on both sides.

/// The phone: 360 x 800 dp.
const _phone = Size(360, 800);

/// The whole app on the phone over a person's own data
/// ([PracticeHarness.withRealData]).
Future<PracticeHarness> _real(
  WidgetTester tester, {
  PracticeHarness? restartOf,
}) {
  FakeVideoPlayerPlatform.install();
  tester.view
    ..physicalSize = _phone * 3
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  return PracticeHarness.withRealData(tester, restartOf: restartOf);
}

/// The real database and the app's cache folder at one moment.
typedef _Snapshot = ({
  Uint8List bytes,
  Uint8List wal,
  Map<String, List<Map<String, Object?>>> dump,
  List<String> cache,
});

Future<_Snapshot> _snapshot(WidgetTester tester, PracticeHarness p) async {
  final bytes = (await tester.runAsync(p.realDatabaseBytes))!;
  final wal = (await tester.runAsync(p.realWalBytes))!;
  final dump = (await tester.runAsync(p.realDump))!;
  return (bytes: bytes, wal: wal, dump: dump, cache: p.cacheListing());
}

/// The real database and cache after a run equal [before]: every table,
/// the file's bytes, an empty WAL, and the cache folder's listing (the
/// practice folder gone, the real thumbnails as they were).
Future<void> _expectUntouched(
  WidgetTester tester,
  PracticeHarness p,
  _Snapshot before,
) async {
  // A write on a delayed timer (the Published question's 900 ms, step 3's
  // 1.6 s, the real Home's work after Finish) would come after the
  // snapshot: let the fake clock run past them first, 1.8 s in all, which
  // is short of the "Guide closed" snack's 4 s (T11-M).
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 600));
    await tester.runAsync(settle);
  }
  final after = await _snapshot(tester, p);
  for (final table in before.dump.keys) {
    expect(after.dump[table], before.dump[table], reason: 'table $table');
  }
  expect(after.dump.keys, before.dump.keys);
  expect(before.wal, isEmpty);
  expect(after.wal, isEmpty);
  expect(after.bytes, before.bytes, reason: 'the database file changed');
  expect(after.cache, before.cache);
  expect(p.practiceFolder.existsSync(), isFalse);
}

/// The seed is there, and the real thumbnail cache holds files: so an equal
/// dump or listing means something.
void _expectSeeded(_Snapshot s) {
  expect(s.dump['reels'], hasLength(3));
  expect(s.dump['clips'], hasLength(12));
  expect(s.dump['inbox'], hasLength(3));
  expect(s.dump['clip_reels'], hasLength(10));
  expect(s.dump['vn_sessions'], hasLength(1));
  expect(s.dump['sent_clips'], hasLength(2));
  expect(s.dump['reel_references'], hasLength(3));
  expect(
    s.dump['settings']!.map((r) => r['key']),
    contains(PhoneStateRepository.shootingModeKey),
  );
  expect(s.cache.where((e) => e.startsWith('thumbs/')), isNotEmpty);
  expect(s.cache.where((e) => e.startsWith('$practiceFolderName/')), isEmpty);
}

/// Every call a real bridge fake has recorded so far.
typedef _Calls = ({
  List<String> media,
  List<String> editors,
  List<String> background,
  List<String> copy,
  List<String> files,
  int links,
  List<String> share,
});

_Calls _calls(PracticeHarness p) => (
  media: List.of(p.h.bridge.calls),
  editors: List.of(p.h.editors.calls),
  background: List.of(p.h.background.calls),
  copy: List.of(p.h.copy.calls),
  files: p.h.files.methods,
  links: p.h.links.opened.length,
  share: List.of(p.share.calls),
);

/// The calls of [now] made after [then], as a set.
Set<String> _since(List<String> then, List<String> now) =>
    now.skip(then.length).toSet();

void main() {
  testApp('the whole guide over real data: the database file is '
      'byte-identical, every table equal', (tester) async {
    final p = await _real(tester);
    expect(find.text('Take a 2-minute practice run?'), findsOneWidget);
    final before = await _snapshot(tester, p);
    _expectSeeded(before);

    await p.startFromCard(tester);
    var listed = false;
    await p.runWholeGuide(
      tester,
      onBeat: (beat) {
        if (beat != PracticeBeat.done) return;
        // Mid-run, only the practice folder is new in the cache.
        final now = p.cacheListing();
        expect(
          now.where((e) => !e.startsWith('$practiceFolderName/')),
          before.cache,
        );
        expect(now, contains('$practiceFolderName/'));
        expect(now, contains('$practiceFolderName/thumbs/'));
        listed = true;
      },
    );
    expect(listed, isTrue);

    await _expectUntouched(tester, p, before);
    // The run asked for its two flags (proved to touch only their own rows
    // by the plain test below), and the real Home is the person's own.
    expect(p.realOnboarding.marks, ['practiceGuideOffered', 'homeTipSeen']);
    expect(find.text('Goa'), findsOneWidget);
    expect(find.text('My first reel'), findsNothing);
  });

  test(
    "a run's only real writes are its two flags, each only its own row "
    '(a plain test: a practice flag write hung under runAsync, Task 7)',
    () async {
      final folder = Directory.systemTemp.createTempSync('practice_flags');
      addTearDown(() => folder.deleteSync(recursive: true));
      final file = File('${folder.path}/taketray.sqlite');
      final h = VmHarness(database: openRealDatabase(file));
      await seedRealData(h);
      // The real controller, on the real file: setup has just ended.
      final onboarding = h.container.read(
        onboardingControllerProvider.notifier,
      );
      await h.container.read(onboardingControllerProvider.future);
      await onboarding.finish();
      await onboarding.markIntroPlayed();

      Future<Map<String, List<Map<String, Object?>>>> dump() =>
          dumpDatabase(h.media.db);
      Map<String, Object?>? flagRow(
        Map<String, List<Map<String, Object?>>> d,
        String key,
      ) => d['settings']!.where((r) => r['key'] == key).firstOrNull;
      void onlyNewRow(
        Map<String, List<Map<String, Object?>>> before,
        Map<String, List<Map<String, Object?>>> after,
        String key,
      ) {
        for (final table in before.keys) {
          if (table == 'settings') continue;
          expect(after[table], before[table], reason: 'table $table');
        }
        expect(flagRow(before, key), isNull);
        expect(flagRow(after, key), isNotNull);
        expect(
          after['settings']!.where((r) => r['key'] != key).toList(),
          before['settings'],
          reason: 'another setting changed',
        );
      }

      final seeded = await dump();
      // Start (from the card or Settings) marks the guide offered.
      await onboarding.markPracticeGuideOffered();
      final started = await dump();
      onlyNewRow(seeded, started, PhoneStateRepository.practiceGuideOfferedKey);
      // Finish marks Home's tip seen.
      await onboarding.markHomeTipSeen();
      final finished = await dump();
      onlyNewRow(started, finished, PhoneStateRepository.homeTipSeenKey);
      // A second run (Replay the guide) writes nothing at all.
      await onboarding.markPracticeGuideOffered();
      await onboarding.markHomeTipSeen();
      expect(await dump(), finished);
    },
  );

  testApp('nothing to MediaStore, no notification, no editor intent, no '
      'copy, no backup during the run', (tester) async {
    final p = await _real(tester);
    final before = _calls(p);
    final copyStarts = p.h.copy.starts.length;

    await p.startFromCard(tester);
    await p.runWholeGuide(tester);

    final after = _calls(p);
    // MediaStore: no camera, no picker, no access asked; only the zone
    // reads the practice's clips are dated with.
    expect(
      _since(
        before.media,
        after.media,
      ).difference({'currentZoneId', 'zoneOffsetsMs'}),
      isEmpty,
    );
    // No editor intent: nothing sent, shared or opened; only which editors
    // are installed was read.
    expect(p.h.editors.sent, isEmpty);
    expect(p.h.editors.chooserShares, isEmpty);
    expect(p.h.editors.openedApps, isEmpty);
    expect(p.h.editors.openedListings, isEmpty);
    expect(_since(before.editors, after.editors).difference({'apps'}), isEmpty);
    // No notification, no background state.
    expect(_since(before.background, after.background), isEmpty);
    // No copy (only `current`, the engine's job read).
    expect(_since(before.copy, after.copy).difference({'current'}), isEmpty);
    expect(p.h.copy.starts, hasLength(copyStarts));
    // No backup, no file, no link, no share.
    expect(_since(before.files, after.files), isEmpty);
    expect(after.links, before.links);
    expect(_since(before.share, after.share), isEmpty);
  });

  testApp('every stand-in refused nothing in a normal run', (tester) async {
    final p = await _real(tester);
    await p.startFromCard(tester);
    final standIns = p.standIns();
    expect(standIns.keys, [
      'media',
      'editors',
      'background',
      'copy',
      'files',
      'links',
      'share',
      'billing',
    ]);

    await p.runWholeGuide(tester);

    for (final MapEntry(key: name, value: standIn) in standIns.entries) {
      expect(standIn.refused, isEmpty, reason: '$name refused');
    }
  });

  testApp('Leave at step 5 over real data: byte-identical; practice folder '
      'gone', (tester) async {
    final p = await _real(tester);
    final before = await _snapshot(tester, p);
    _expectSeeded(before);
    await p.startFromCard(tester);
    // Step 5, clip 2: four of the samples still to sort, one in the reel.
    await p.runWholeGuide(tester, until: PracticeBeat.tag, occurrence: 2);
    expect(p.practiceFolder.existsSync(), isTrue);

    await tester.binding.handlePopRoute();
    await p.settle(tester);
    expect(find.text('Leave the practice run?'), findsOneWidget);
    await tester.tap(find.text('Leave'));
    await p.untilEnded(tester);

    await _expectUntouched(tester, p, before);
    // The run marked the guide offered, and nothing else. Home's tip is
    // then due, and the real Home marks it seen itself because the person's
    // own Shooting mode is on (D-142's rule), after the run.
    expect(p.realOnboarding.marks.first, 'practiceGuideOffered');
    expect(p.realOnboarding.marks.skip(1), everyElement('homeTipSeen'));
    expect(
      find.text('Guide closed. Replay it any time from Settings.'),
      findsOneWidget,
    );
    expect(find.text('Goa'), findsOneWidget);
  });

  testApp('a kill mid-guide leaves <cache>/practice/; the next start sweeps '
      'it; the real data is untouched (R14-18)', (tester) async {
    final p = await _real(tester);
    final before = await _snapshot(tester, p);
    await p.startFromCard(tester);
    await p.runWholeGuide(tester, until: PracticeBeat.skip);
    final dying = await _snapshot(tester, p);
    expect(dying.dump, before.dump);
    expect(dying.bytes, before.bytes);

    await p.kill(tester);
    // The process is gone; its folder is not.
    expect(p.practiceFolder.existsSync(), isTrue);
    expect(
      p.cacheListing().where((e) => e.startsWith('$practiceFolderName/')),
      isNotEmpty,
    );

    final again = await _real(tester, restartOf: p);
    expect(again.cache.path, p.cache.path);
    expect(again.practiceFolder.existsSync(), isFalse);
    expect(again.cacheListing(), before.cache);
    expect(again.run, isNull);
    expect(find.text('My first reel'), findsNothing);
    expect(find.text('Goa'), findsOneWidget);
    final afterRestart = (await tester.runAsync(again.realDump))!;
    // Every table, not part of them (T11-M).
    expect(afterRestart.keys, before.dump.keys);
    for (final table in before.dump.keys) {
      expect(afterRestart[table], before.dump[table], reason: 'table $table');
    }
  });

  testApp('real Shooting mode stays on and real To tag keeps its 2 clips; '
      'the guide never shows them', (tester) async {
    final p = await _real(tester);
    final phone = p.h.media.phoneState;
    final shooting = (await tester.runAsync(phone.loadShooting))!;
    expect(shooting.on, isTrue);
    expect(shooting.baselines, isNotEmpty);
    Future<List<int>> realToTag() async => [
      for (final clip in (await tester.runAsync(p.h.media.toTag))!) clip.id,
    ];
    final toTag = await realToTag();
    expect(toTag, hasLength(2));
    final skipped = (await tester.runAsync(p.h.media.skipped))!;
    expect(skipped, hasLength(1));

    await p.startFromCard(tester);
    final samples = p.practice.read(practiceSampleFilesProvider);
    final sampleUris = {
      for (final s in practiceSamples) samples.uriOf(s).toString(),
    };
    await p.runWholeGuide(
      tester,
      onBeat: (beat) async {
        // The person's own Shooting mode, at every beat.
        expect(
          await tester.runAsync(phone.loadShooting),
          shooting,
          reason: 'real Shooting mode at $beat',
        );
        // None of the person's reels is on screen.
        for (final name in realReelNames) {
          expect(find.text(name), findsNothing, reason: '$name at $beat');
        }
        if (beat == PracticeBeat.tab) {
          // The badge counts the 5 samples, not the person's 2 clips.
          final pill = find.byType(TtNavPill);
          expect(
            find.descendant(of: pill, matching: find.text('5')),
            findsOneWidget,
          );
          expect(
            find.descendant(of: pill, matching: find.text('7')),
            findsNothing,
          );
          expect(
            find.descendant(of: pill, matching: find.text('2')),
            findsNothing,
          );
        }
        if (beat == PracticeBeat.startTagging) {
          final waiting = p.practice.read(pendingClipsProvider).value!;
          expect(waiting, hasLength(practiceSampleCount));
          expect({for (final c in waiting) c.pickerUri}, sampleUris);
        }
      },
    );

    expect(await tester.runAsync(phone.loadShooting), shooting);
    expect(await realToTag(), toTag);
    expect(await tester.runAsync(p.h.media.skipped), skipped);
  });

  for (final how in PracticeEnd.values) {
    testApp('a copy result arriving mid-guide waits on the real router and '
        'shows after the guide ends (${how.name})', (tester) async {
      FakeVideoPlayerPlatform.install();
      tester.view
        ..physicalSize = _phone * 3
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final h = reelHarness();
      h.copy.allowAll();
      h.editors
        ..allow({
          'freeBytes',
          'copyFolderNames',
          'filesInCopyFolders',
          'existingCopies',
          'deleteCopies',
        })
        ..bytesFree = 64000 * 1000000;
      final p = await PracticeHarness.pump(tester, vm: h);
      final (reel, ids) = await reelWithClips(tester, h);
      // Started in the test's zone and pumped (not in `runAsync`): the app's
      // own streams are listening on the same database.
      final service = p.real.read(editSessionServiceProvider);
      late final VnJob job;
      await p.waitFor(
        tester,
        Future(() async {
          final plan = await service.planCopy(reel.id, EditorApp.vn, ids);
          final jobId = await service.startCopy(plan);
          job = VnJob(reel, plan.clipIds, jobId, h.copy.starts.last);
        }),
      );
      await p.settle(tester);
      // A running job's own events never open a screen.
      expect(find.byType(CopyProgressScreen), findsNothing);

      await p.start(tester);
      await p.tapAndSettle(tester, PracticeHarness.shootingSwitch);
      expect(p.beat, PracticeBeat.film);

      // The copy finishes while the guide is on.
      h.copy.emit(job.report(state: CopyState.finished, copied: [0, 1, 2, 3]));
      await p.settle(tester);

      // It waits on the real router; the guide goes on, undisturbed.
      // (The real router's information provider: its Router is not mounted
      // while the practice router is shown, and reads it when it is again.)
      expect(
        p.real
            .read(appRouterProvider)
            .routeInformationProvider
            .value
            .uri
            .toString(),
        Routes.copyProgressOf(job.jobId),
      );
      expect(find.byType(CopyProgressScreen), findsNothing);
      expect(find.byType(CopyReadyScreen), findsNothing);
      expect(p.beat, PracticeBeat.film);
      expect(find.text('Now film like you normally do.'), findsOneWidget);

      if (how == PracticeEnd.skip) {
        await tester.tap(find.text('Skip guide'));
      } else {
        unawaited(
          p.run!.container.read(practiceEnderProvider).end(PracticeEnd.finish),
        );
      }
      await p.untilEnded(tester);

      // The finished copy's screen: Ready for VN.
      expect(find.byType(CopyReadyScreen), findsOneWidget);
      expect(find.text('Ready for VN'), findsOneWidget);
      expect(find.text('My first reel'), findsNothing);
    });
  }

  for (final e in EditorPick.values) {
    testApp('the whole guide picking ${e.name}: byte-identical', (
      tester,
    ) async {
      final p = await _real(tester);
      final before = await _snapshot(tester, p);
      _expectSeeded(before);
      await p.startFromCard(tester);
      final standIns = p.standIns();

      await p.runWholeGuide(tester, editor: e);

      await _expectUntouched(tester, p, before);
      expect(p.h.editors.sent, isEmpty);
      expect(p.h.editors.chooserShares, isEmpty);
      for (final MapEntry(key: name, value: standIn) in standIns.entries) {
        expect(standIn.refused, isEmpty, reason: '$name refused');
      }
    });
  }
}
