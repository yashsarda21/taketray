import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:taketray/data/backup/backup_service.dart';
import 'package:taketray/data/database/app_database.dart';
import 'package:taketray/data/repositories/phone_state_repository.dart';
import 'package:taketray/data/repositories/settings_repository.dart';
import 'package:taketray/domain/models/copy_job_plan.dart';
import 'package:taketray/domain/models/copy_root.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/domain/models/media.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/rules/rematch_window.dart';

import '../../support/fixed_clock.dart';
import '../../support/test_database.dart';

final DateTime _t0 = DateTime.utc(2026, 10, 28, 9);
const Duration _minute = Duration(minutes: 1);

const _phone = VolumeBaseline(version: 'v1', generation: 40);
const _card = VolumeBaseline(version: 'c1', generation: 7);

late AppDatabase db;
late FixedClock clock;
late PhoneStateRepository repo;

Future<void> _put(String key, String value) => db
    .into(db.settings)
    .insertOnConflictUpdate(SettingsCompanion.insert(key: key, value: value));

Future<String?> _raw(String key) async => (await (db.select(
  db.settings,
)..where((s) => s.key.equals(key))).getSingleOrNull())?.value;

/// Captures log lines (the raw message, so a leak cannot hide).
List<LogRecord> _record() {
  final records = <LogRecord>[];
  final sub = Logger.root.onRecord.listen(records.add);
  addTearDown(sub.cancel);
  return records;
}

void main() {
  setUp(() {
    db = testDatabase();
    addTearDown(db.close);
    clock = FixedClock(_t0);
    repo = PhoneStateRepository(db, clock);
  });

  Future<ShootingState> turnOn([
    Map<String, VolumeBaseline> baselines = const {'external_primary': _phone},
  ]) => repo.turnShootingOn(baselines);

  group('shooting state', () {
    test('off by default', () async {
      expect(await repo.loadShooting(), ShootingState.off);
      expect(await repo.watchShooting().first, ShootingState.off);
      expect(await repo.accessWasFull(), isFalse);
    });

    test('on stores since=now and baselines', () async {
      final state = await turnOn({
        'external_primary': _phone,
        'ABCD-1234': _card,
      });

      expect(state.on, isTrue);
      expect(state.since, _t0);
      expect(state.baselines, {'external_primary': _phone, 'ABCD-1234': _card});
      expect(await repo.loadShooting(), state);
      // One row holds the whole state, so it changes atomically.
      final json = jsonDecode((await _raw('shootingMode'))!) as Map;
      expect(json['on'], isTrue);
      expect((json['baselines'] as Map).keys, [
        'external_primary',
        'ABCD-1234',
      ]);
    });

    test('turning on twice keeps the first since', () async {
      final first = await turnOn();
      clock.advance(_minute);

      final second = await turnOn({'external_primary': _card});

      expect(second, first);
      expect(await repo.loadShooting(), first);
      expect(second.since, _t0);
    });

    test('already on keeps since and baselines', () async {
      await turnOn();
      clock.advance(_minute);
      final before = await repo.loadShooting();

      final again = await turnOn({'other': _card});

      expect(again, before);
      expect(again.since, _t0);
      expect(again.baselines, {'external_primary': _phone});
    });

    test('off clears baselines', () async {
      await turnOn();

      await repo.turnShootingOff();

      final state = await repo.loadShooting();
      expect(state, ShootingState.off);
      expect(state.baselines, isEmpty);
      expect(state.since, isNull);
    });

    test('off when already off is fine', () async {
      await repo.turnShootingOff();

      expect(await repo.loadShooting(), ShootingState.off);
    });

    test('a new session after off starts fresh', () async {
      await turnOn();
      await repo.turnShootingOff();
      clock.advance(_minute);

      final next = await turnOn({'external_primary': _card});

      expect(next.since, _t0.add(_minute));
      expect(next.baselines, {'external_primary': _card});
    });

    test('watchShooting emits distinct values only', () async {
      final seen = <ShootingState>[];
      final sub = repo.watchShooting().listen(seen.add);
      addTearDown(sub.cancel);
      await pumpEventQueue();

      await turnOn();
      await pumpEventQueue();
      await turnOn(); // already on: no change
      await pumpEventQueue();
      await _put('somethingElse', '1'); // another key
      await pumpEventQueue();
      await repo.turnShootingOff();
      await pumpEventQueue();

      expect(seen.map((s) => s.on), [false, true, false]);
    });

    test('since keeps its microseconds through the JSON', () async {
      final microsecond = DateTime.utc(2026, 10, 28, 9, 0, 0, 123, 456);
      clock = FixedClock(microsecond);
      repo = PhoneStateRepository(db, clock);

      final state = await turnOn();

      expect((await repo.loadShooting()).since, microsecond);
      expect(state.since, microsecond);
    });
  });

  group('corrupt phone state', () {
    const secret = 'SECRET-VALUE-XYZ';

    for (final (name, raw) in [
      ('invalid JSON', '{not json $secret'),
      ('a number', '12345'),
      ('a list', '["$secret"]'),
      ('a string', '"$secret"'),
      ('the old plain true', 'true'),
      ('missing fields', '{"on": true}'),
      ('wrong field types', '{"on": "$secret", "baselines": {}}'),
      ('a baseline of the wrong shape', '{"on": false, "baselines": {"a": 3}}'),
      ('a bad date', '{"on": true, "baselines": {}, "since": "$secret"}'),
      ('on without a start time', '{"on": true, "baselines": {}}'),
      (
        'a stillAnswered that is not a bool',
        '{"on": true, "since": "2026-10-28T09:00:00.000Z", "baselines": {}, '
            '"stillAnswered": "$secret"}',
      ),
      (
        'a generation too big for a double (1e400 is Infinity)',
        '{"on": true, "since": "2026-10-28T09:00:00.000Z", "baselines": '
            '{"a": {"version": "v", "generation": 1e400}}}',
      ),
    ]) {
      test('$name reads as off and logs the key only', () async {
        await _put('shootingMode', raw);
        final records = _record();

        expect(await repo.loadShooting(), ShootingState.off);
        expect(await repo.watchShooting().first, ShootingState.off);

        final lines = records.map((r) => r.message).join('\n');
        expect(lines, contains('shootingMode'));
        expect(lines, isNot(contains(secret)));
        expect(lines, isNot(contains('12345')));
        expect(lines, isNot(contains('not json')));
      });
    }

    test('turning on over a corrupt value starts a session', () async {
      await _put('shootingMode', '{broken');

      final state = await turnOn();

      expect(state.on, isTrue);
      expect(await repo.loadShooting(), state);
    });

    test('a corrupt mediaAccessWasFull reads as false, key only', () async {
      await _put('mediaAccessWasFull', '"$secret"');
      final records = _record();

      expect(await repo.accessWasFull(), isFalse);

      final lines = records.map((r) => r.message).join('\n');
      expect(lines, contains('mediaAccessWasFull'));
      expect(lines, isNot(contains(secret)));
    });
  });

  group('access was full', () {
    test('false until marked, then true, and marking twice is fine', () async {
      expect(await repo.accessWasFull(), isFalse);

      await repo.markAccessWasFull();
      await repo.markAccessWasFull();

      expect(await repo.accessWasFull(), isTrue);
    });

    test('is separate from Shooting mode', () async {
      await repo.markAccessWasFull();
      await turnOn();
      await repo.turnShootingOff();

      expect(await repo.accessWasFull(), isTrue);
    });
  });

  group('notifications asked', () {
    test('false until marked, then true, and marking twice is fine', () async {
      expect(PhoneStateRepository.notificationsAskedKey, 'notificationsAsked');
      expect(await repo.notificationsAsked(), isFalse);

      await repo.markNotificationsAsked();
      await repo.markNotificationsAsked();

      expect(await repo.notificationsAsked(), isTrue);
    });

    test('is separate from Shooting mode and from access', () async {
      await turnOn();
      await repo.markNotificationsAsked();
      await repo.turnShootingOff();

      expect(await repo.notificationsAsked(), isTrue);
      expect(await repo.accessWasFull(), isFalse);
    });

    test(
      'a value that cannot be read counts as not asked, by key only',
      () async {
        const secret = 'private-note';
        await _put('notificationsAsked', '"$secret"');
        final records = _record();

        expect(await repo.notificationsAsked(), isFalse);

        final lines = records.map((r) => r.message).join('\n');
        expect(lines, contains('notificationsAsked'));
        expect(lines, isNot(contains(secret)));
      },
    );

    test('a value that is not JSON counts as not asked', () async {
      await _put('notificationsAsked', '{not json');

      expect(await repo.notificationsAsked(), isFalse);
    });

    test('is not exported, and an import keeps it (D-146)', () async {
      expect(
        SettingsRepository.exportedKeys,
        isNot(contains(PhoneStateRepository.notificationsAskedKey)),
      );
      await repo.markNotificationsAsked();
      expect(
        await BackupService(db, clock).exportJson(),
        isNot(contains('notificationsAsked')),
      );
      final fixture = File('test/data/backup/fixtures/backup_v1.json')
          .readAsStringSync();

      await BackupService(db, clock).importJson(fixture);

      expect(await repo.notificationsAsked(), isTrue);
    });
  });

  group('folder tip seen (Add videos, D-114)', () {
    test('false until marked, then true, and marking twice is fine', () async {
      expect(PhoneStateRepository.folderTipSeenKey, 'folderTipSeen');
      expect(await repo.folderTipSeen(), isFalse);

      await repo.markFolderTipSeen();
      await repo.markFolderTipSeen();

      expect(await repo.folderTipSeen(), isTrue);
      expect(await _raw('folderTipSeen'), 'true');
    });

    test('is separate from Shooting mode, access and notifications', () async {
      await turnOn();
      await repo.markFolderTipSeen();
      await repo.turnShootingOff();

      expect(await repo.folderTipSeen(), isTrue);
      expect(await repo.accessWasFull(), isFalse);
      expect(await repo.notificationsAsked(), isFalse);
    });

    test(
      'a value that cannot be read counts as not seen, by key only',
      () async {
        const secret = 'private-note';
        await _put('folderTipSeen', '"$secret"');
        final records = _record();

        expect(await repo.folderTipSeen(), isFalse);

        final lines = records.map((r) => r.message).join('\n');
        expect(lines, contains('folderTipSeen'));
        expect(lines, isNot(contains(secret)));
      },
    );

    test('a value that is not JSON counts as not seen', () async {
      await _put('folderTipSeen', '{not json');

      expect(await repo.folderTipSeen(), isFalse);
    });

    test('is not exported, and an import keeps it (D-146)', () async {
      expect(
        SettingsRepository.exportedKeys,
        isNot(contains(PhoneStateRepository.folderTipSeenKey)),
      );
      await repo.markFolderTipSeen();
      expect(
        await BackupService(db, clock).exportJson(),
        isNot(contains('folderTipSeen')),
      );
      final fixture = File('test/data/backup/fixtures/backup_v1.json')
          .readAsStringSync();

      await BackupService(db, clock).importJson(fixture);

      expect(await repo.folderTipSeen(), isTrue);
    });
  });

  group('lastExport', () {
    test('the key is the documented name', () {
      expect(PhoneStateRepository.lastExportKey, 'lastExport');
    });

    test('none recorded is null', () async {
      expect(await repo.lastExport(), isNull);
    });

    test('a recorded time reads back as the same UTC instant', () async {
      final at = DateTime.utc(2026, 11, 17, 8, 30, 15, 123);

      await repo.recordExport(at);

      final read = await repo.lastExport();
      expect(read, at);
      expect(read!.isUtc, isTrue);
      expect(await _raw('lastExport'), '${at.millisecondsSinceEpoch}');
    });

    test('a local time is stored as the same instant', () async {
      final local = DateTime.fromMillisecondsSinceEpoch(
        DateTime.utc(2026, 11, 17, 8).millisecondsSinceEpoch,
      );

      await repo.recordExport(local);

      expect(await repo.lastExport(), DateTime.utc(2026, 11, 17, 8));
    });

    test('microseconds are cut to whole milliseconds', () async {
      await repo.recordExport(DateTime.utc(2026, 11, 17, 8, 0, 0, 5, 999));

      expect(await repo.lastExport(), DateTime.utc(2026, 11, 17, 8, 0, 0, 5));
    });

    test('recording again replaces the time, never adds a row', () async {
      await repo.recordExport(DateTime.utc(2026, 11, 17, 8));
      await repo.recordExport(DateTime.utc(2026, 11, 18, 9));

      expect(await repo.lastExport(), DateTime.utc(2026, 11, 18, 9));
      final rows = await (db.select(
        db.settings,
      )..where((s) => s.key.equals('lastExport'))).get();
      expect(rows, hasLength(1));
    });

    test('a time before 1970 survives', () async {
      await repo.recordExport(DateTime.utc(1969, 12, 31, 23));

      expect(await repo.lastExport(), DateTime.utc(1969, 12, 31, 23));
    });

    for (final bad in [
      '{not json',
      '"yesterday"',
      'true',
      '1.5',
      'null',
      '[1]',
      '9999999999999999',
    ]) {
      test('an unreadable value ($bad) is null, with the key name '
          'logged and never the value', () async {
        await _put('lastExport', bad);
        final records = _record();

        expect(await repo.lastExport(), isNull);

        final lines = records.map((r) => r.message).join('\n');
        expect(lines, contains('lastExport'));
        expect(lines, isNot(contains(bad)));
      });
    }

    test('a corrupt value is replaced by a new record', () async {
      await _put('lastExport', '"yesterday"');

      await repo.recordExport(DateTime.utc(2026, 11, 17, 8));

      expect(await repo.lastExport(), DateTime.utc(2026, 11, 17, 8));
    });

    test('is phone state: not exported, and not in a backup file', () async {
      expect(
        SettingsRepository.exportedKeys,
        isNot(contains(PhoneStateRepository.lastExportKey)),
      );
      await repo.recordExport(DateTime.utc(2026, 11, 17, 8));

      expect(
        await BackupService(db, clock).exportJson(),
        isNot(contains('lastExport')),
      );
    });
  });

  group('lastEditor (D-189)', () {
    test('the key is the documented name', () {
      expect(PhoneStateRepository.lastEditorKey, 'lastEditor');
    });

    test('lastEditor: none is null', () async {
      expect(await repo.lastEditor(), isNull);
    });

    test(
      'recordLastEditor then lastEditor reads it back, each value',
      () async {
        for (final pick in EditorPick.values) {
          await repo.recordLastEditor(pick);

          expect(await repo.lastEditor(), pick, reason: pick.name);
          expect(await _raw('lastEditor'), jsonEncode(pick.name));
        }
      },
    );

    test('recording again replaces the pick, never adds a row', () async {
      await repo.recordLastEditor(EditorPick.capcut);
      await repo.recordLastEditor(EditorPick.vn);

      expect(await repo.lastEditor(), EditorPick.vn);
      final rows = await (db.select(
        db.settings,
      )..where((s) => s.key.equals('lastEditor'))).get();
      expect(rows, hasLength(1));
    });

    for (final bad in [
      'banana',
      '3',
      '"banana"',
      '"Capcut"',
      'null',
      'true',
      '["vn"]',
      '{not json',
    ]) {
      test('a corrupt lastEditor ($bad) is none, and only the key is '
          'logged', () async {
        await _put('lastEditor', bad);
        final records = _record();

        expect(await repo.lastEditor(), isNull);

        final lines = records.map((r) => r.message).join('\n');
        expect(lines, contains('lastEditor'));
        expect(lines, isNot(contains(bad)));
      });
    }

    test('a corrupt value is replaced by a new record', () async {
      await _put('lastEditor', 'banana');

      await repo.recordLastEditor(EditorPick.edits);

      expect(await repo.lastEditor(), EditorPick.edits);
    });

    test('recording logs no value', () async {
      final records = _record();

      await repo.recordLastEditor(EditorPick.capcut);

      final lines = records.map((r) => r.message).join('\n');
      expect(lines, isNot(contains('capcut')));
    });

    test('lastEditor is not an exported key', () async {
      expect(
        SettingsRepository.exportedKeys,
        isNot(contains(PhoneStateRepository.lastEditorKey)),
      );
      await repo.recordLastEditor(EditorPick.vn);

      expect(
        await BackupService(db, clock).exportJson(),
        isNot(contains('lastEditor')),
      );
    });
  });

  group('onboarding flags and the guide offer (D-135, D-222)', () {
    final flags =
        <
          ({
            String name,
            String key,
            Future<bool> Function() read,
            Future<void> Function() mark,
          })
        >[
          (
            name: 'onboardingDone',
            key: PhoneStateRepository.onboardingDoneKey,
            read: () => repo.onboardingDone(),
            mark: () => repo.markOnboardingDone(),
          ),
          (
            name: 'introPlayed',
            key: PhoneStateRepository.introPlayedKey,
            read: () => repo.introPlayed(),
            mark: () => repo.markIntroPlayed(),
          ),
          (
            name: 'homeTipSeen',
            key: PhoneStateRepository.homeTipSeenKey,
            read: () => repo.homeTipSeen(),
            mark: () => repo.markHomeTipSeen(),
          ),
          (
            name: 'practiceGuideOffered',
            key: PhoneStateRepository.practiceGuideOfferedKey,
            read: () => repo.practiceGuideOffered(),
            mark: () => repo.markPracticeGuideOffered(),
          ),
        ];

    test('the keys are the documented names', () {
      expect(PhoneStateRepository.onboardingDoneKey, 'onboardingDone');
      expect(PhoneStateRepository.introPlayedKey, 'introPlayed');
      expect(PhoneStateRepository.homeTipSeenKey, 'homeTipSeen');
      expect(
        PhoneStateRepository.practiceGuideOfferedKey,
        'practiceGuideOffered',
      );
    });

    for (final flag in flags) {
      group(flag.name, () {
        test('false on an empty table, true after its mark, once or '
            'twice', () async {
          expect(await flag.read(), isFalse);

          await flag.mark();
          await flag.mark();

          expect(await flag.read(), isTrue);
          expect(await _raw(flag.key), 'true');
        });

        test('marking one leaves the other three false', () async {
          await flag.mark();

          final answers = [
            for (final other in flags)
              if (other.key != flag.key) await other.read(),
          ];
          expect(answers, [false, false, false]);
        });

        test('a JSON value that is not a bool reads as false, key name '
            'only', () async {
          const secret = 'private-note';
          await _put(flag.key, '"$secret"');
          final records = _record();

          expect(await flag.read(), isFalse);

          final lines = records.map((r) => r.message).join('\n');
          expect(lines, contains(flag.key));
          expect(lines, isNot(contains(secret)));
        });

        test('a value that is not JSON reads as false', () async {
          await _put(flag.key, 'not json');
          final records = _record();

          expect(await flag.read(), isFalse);

          expect(records.map((r) => r.message).join('\n'), contains(flag.key));
        });

        test('is not exported, and an import keeps it (D-146)', () async {
          expect(SettingsRepository.exportedKeys, isNot(contains(flag.key)));
          await flag.mark();
          expect(
            await BackupService(db, clock).exportJson(),
            isNot(contains(flag.key)),
          );
          final fixture = File('test/data/backup/fixtures/backup_v1.json')
              .readAsStringSync();

          await BackupService(db, clock).importJson(fixture);

          expect(await flag.read(), isTrue);
        });
      });
    }

    test('marks log what happened, never a value', () async {
      final records = _record();

      await repo.markOnboardingDone();
      await repo.markIntroPlayed();
      await repo.markHomeTipSeen();
      await repo.markPracticeGuideOffered();

      final lines = records.map((r) => r.message).toList();
      expect(lines, contains('Marked onboarding done'));
      expect(lines, contains('Marked the intro played'));
      expect(lines, contains('Marked the Home tip seen'));
      expect(lines, contains('Marked the practice guide offered'));
    });
  });

  group('copy job plan (D-123, p8-task6)', () {
    CopyJobPlan plan(String jobId, {int reelId = 3}) => CopyJobPlan(
      jobId: jobId,
      reelId: reelId,
      editor: EditorApp.vn,
      folderName: 'Goa trip',
      startedSession: true,
      items: const [
        (clipId: 11, fileName: '2026-10-12_14-32-05.mp4', sizeBytes: 900),
        (clipId: 12, fileName: '2026-10-12_14-32-05_2.mov', sizeBytes: 5),
      ],
    );

    test(
      'none until saved; saved, it reads back equal, under its key',
      () async {
        expect(PhoneStateRepository.copyJobPlanKey, 'copyJobPlan');
        expect(await repo.copyJobPlan(), isNull);

        await repo.saveCopyJobPlan(plan('3-100'));

        expect(await repo.copyJobPlan(), plan('3-100'));
        expect(await _raw('copyJobPlan'), contains('"jobId":"3-100"'));
      },
    );

    test('keeps the editor, startedSession and the items in order', () async {
      final other = CopyJobPlan(
        jobId: '4-1',
        reelId: 4,
        editor: EditorApp.capcut,
        folderName: 'Paris',
        startedSession: false,
        items: const [
          (clipId: 9, fileName: 'b.mp4', sizeBytes: 1),
          (clipId: 2, fileName: 'a.mp4', sizeBytes: 3000000000),
        ],
      );
      await repo.saveCopyJobPlan(other);

      final read = (await repo.copyJobPlan())!;
      expect(read.editor, EditorApp.capcut);
      expect(read.startedSession, isFalse);
      expect([for (final i in read.items) i.clipId], [9, 2]);
      expect(read.items.last.sizeBytes, 3000000000);
    });

    test('keeps the root; a plan saved before Phase 13 has none and reads as '
        'Movies; an unknown root is no plan (D-204)', () async {
      final pictures = CopyJobPlan(
        jobId: '3-100',
        reelId: 3,
        editor: EditorApp.vn,
        folderName: 'Goa trip',
        startedSession: true,
        root: CopyRoot.pictures,
        items: const [],
      );
      await repo.saveCopyJobPlan(pictures);
      expect((await repo.copyJobPlan())!.root, CopyRoot.pictures);
      expect(await _raw('copyJobPlan'), contains('"root":"pictures"'));
      expect(await repo.copyJobPlan(), pictures);
      expect(pictures, isNot(plan('3-100')));

      const before =
          '{"jobId":"3-1","reelId":3,"editor":"vn",'
          '"folderName":"Goa trip","startedSession":true,"items":[]}';
      await _put('copyJobPlan', before);
      expect((await repo.copyJobPlan())!.root, CopyRoot.movies);

      for (final bad in ['"dcim"', '"Pictures"', '1', '[]']) {
        await _put(
          'copyJobPlan',
          before.replaceFirst('"items"', '"root":$bad,"items"'),
        );
        expect(await repo.copyJobPlan(), isNull, reason: bad);
      }
    });

    test("saving the same job again replaces it; another job's plan throws "
        'StateError and is not written', () async {
      await repo.saveCopyJobPlan(plan('3-100'));
      final again = CopyJobPlan(
        jobId: '3-100',
        reelId: 3,
        editor: EditorApp.vn,
        folderName: 'Goa trip',
        startedSession: false,
        items: const [],
      );
      await repo.saveCopyJobPlan(again);
      expect(await repo.copyJobPlan(), again);

      await expectLater(
        repo.saveCopyJobPlan(plan('5-200', reelId: 5)),
        throwsStateError,
      );
      expect(await repo.copyJobPlan(), again);
    });

    test(
      'remove takes only the plan of that job, and says whether it did',
      () async {
        await repo.saveCopyJobPlan(plan('3-100'));

        expect(await repo.removeCopyJobPlan('3-999'), isFalse);
        expect(await repo.copyJobPlan(), plan('3-100'));

        expect(await repo.removeCopyJobPlan('3-100'), isTrue);
        expect(await repo.copyJobPlan(), isNull);
        expect(await _raw('copyJobPlan'), isNull);
        expect(await repo.removeCopyJobPlan('3-100'), isFalse);
      },
    );

    test('an unreadable value is no plan, logged by key only, and a save '
        'replaces it', () async {
      final records = _record();
      const goa = '"folderName":"Goa trip"';
      const on = '"startedSession":true';
      const oneBadItem = '"items":[{"clipId":1,"fileName":"x.mp4"}]';
      for (final bad in <String>[
        '{not json',
        '"Goa trip"',
        '{"jobId":"3-1","reelId":3,"editor":"vn",$goa,$on}',
        '{"jobId":"3-1","reelId":3,"editor":"imovie",$goa,$on,"items":[]}',
        '{"jobId":"3-1","reelId":"3","editor":"vn",$goa,$on,"items":[]}',
        '{"jobId":"3-1","reelId":3,"editor":"vn",$goa,$on,$oneBadItem}',
        '{"jobId":"","reelId":3,"editor":"vn",$goa,$on,"items":[]}',
      ]) {
        await _put('copyJobPlan', bad);
        expect(await repo.copyJobPlan(), isNull, reason: bad);
      }
      final lines = records.map((r) => r.message).join('\n');
      expect(lines, contains('copyJobPlan'));
      expect(lines, isNot(contains('Goa trip')));
      expect(lines, isNot(contains('x.mp4')));

      await repo.saveCopyJobPlan(plan('3-100'));
      expect(await repo.copyJobPlan(), plan('3-100'));
    });

    test('logs neither the folder nor a file name', () async {
      final records = _record();
      await repo.saveCopyJobPlan(plan('3-100'));
      await repo.copyJobPlan();
      await repo.removeCopyJobPlan('3-100');

      final lines = records.map((r) => r.message).join('\n');
      expect(lines, isNot(contains('Goa trip')));
      expect(lines, isNot(contains('14-32-05')));
      expect(plan('3-100').toString(), isNot(contains('Goa trip')));
      expect(plan('3-100').toString(), isNot(contains('14-32-05')));
    });

    test('is not exported, and an import forgets it', () async {
      expect(
        SettingsRepository.exportedKeys,
        isNot(contains(PhoneStateRepository.copyJobPlanKey)),
      );
      await repo.saveCopyJobPlan(plan('3-100'));
      expect(
        await BackupService(db, clock).exportJson(),
        isNot(contains('copyJobPlan')),
      );
      final fixture = File('test/data/backup/fixtures/backup_v1.json')
          .readAsStringSync();

      await BackupService(db, clock).importJson(fixture);

      expect(await repo.copyJobPlan(), isNull);
    });
  });

  group('backups', () {
    test('phone-state keys are not exported', () async {
      expect(
        SettingsRepository.exportedKeys,
        isNot(contains(PhoneStateRepository.shootingModeKey)),
      );
      expect(
        SettingsRepository.exportedKeys,
        isNot(contains(PhoneStateRepository.mediaAccessWasFullKey)),
      );
      expect(PhoneStateRepository.shootingModeKey, 'shootingMode');
      expect(PhoneStateRepository.mediaAccessWasFullKey, 'mediaAccessWasFull');

      await turnOn();
      await repo.markAccessWasFull();
      final text = await BackupService(db, clock).exportJson();

      expect(text, isNot(contains('shootingMode')));
      expect(text, isNot(contains('mediaAccessWasFull')));
      expect(text, isNot(contains('external_primary')));
    });

    test(
      'import turns Shooting mode off and keeps the access memory (D-146)',
      () async {
        await turnOn();
        await repo.markAccessWasFull();
        final fixture = File('test/data/backup/fixtures/backup_v1.json')
            .readAsStringSync();

        await BackupService(db, clock).importJson(fixture);

        expect(await repo.loadShooting(), ShootingState.off);
        expect(await repo.accessWasFull(), isTrue);
      },
    );
  });

  group('volume versions (Ruling V)', () {
    test('none by default; recorded per volume', () async {
      expect(await repo.volumeVersions(), isEmpty);

      await repo.recordVolumeVersion('external_primary', 'v1');
      await repo.recordVolumeVersion('ABCD-1234', 'c1');
      await repo.recordVolumeVersion('external_primary', 'v2');

      expect(await repo.volumeVersions(), {
        'external_primary': 'v2',
        'ABCD-1234': 'c1',
      });
    });

    test('kept when Shooting mode goes off', () async {
      await turnOn();
      await repo.recordVolumeVersion('external_primary', 'v1');

      await repo.turnShootingOff();

      expect(await repo.volumeVersions(), {'external_primary': 'v1'});
    });

    test('never exported, and an import keeps them (D-146)', () async {
      expect(PhoneStateRepository.volumeVersionsKey, 'mediaVolumeVersions');
      expect(
        SettingsRepository.exportedKeys,
        isNot(contains(PhoneStateRepository.volumeVersionsKey)),
      );
      await repo.recordVolumeVersion('external_primary', 'secret-version');
      final text = await BackupService(db, clock).exportJson();
      expect(text, isNot(contains('mediaVolumeVersions')));
      expect(text, isNot(contains('secret-version')));

      await BackupService(db, clock).importJson(
        File('test/data/backup/fixtures/backup_v1.json').readAsStringSync(),
      );

      expect(await repo.volumeVersions(), {
        'external_primary': 'secret-version',
      });
    });

    for (final (name, value) in [
      ('not JSON', 'nope'),
      ('a list', '["v1"]'),
      ('a number as a version', '{"external_primary": 3}'),
    ]) {
      test('$name reads as none, logging only the key', () async {
        final records = _record();
        await _put('mediaVolumeVersions', value);

        expect(await repo.volumeVersions(), isEmpty);

        expect(
          records.map((r) => r.message),
          contains(contains('mediaVolumeVersions')),
        );
        for (final r in records) {
          expect(r.message, isNot(contains(value)));
        }
        // Recording over a corrupt value starts a fresh map.
        await repo.recordVolumeVersion('external_primary', 'v1');
        expect(await repo.volumeVersions(), {'external_primary': 'v1'});
      });
    }
  });

  group('re-match windows (D-108)', () {
    const phone = 'external_primary';
    const card = 'ABCD-1234';

    test('none by default; opened, read back, and closed', () async {
      expect(PhoneStateRepository.rematchWindowsKey, 'mediaRematchWindows');
      expect(await repo.rematchWindow(phone), isNull);

      await repo.openRematchWindow(
        phone,
        clipIds: {3, 9},
        generation: 41,
        at: _t0,
      );
      await repo.openRematchWindow(card, clipIds: {5}, generation: 2, at: _t0);

      expect(
        await repo.rematchWindow(phone),
        RematchWindow(openedAt: _t0, clipIds: const {3, 9}, generation: 41),
      );
      expect(
        await repo.rematchWindow(card),
        RematchWindow(openedAt: _t0, clipIds: const {5}, generation: 2),
      );

      await repo.closeRematchWindow(phone);
      expect(await repo.rematchWindow(phone), isNull);
      expect(await repo.rematchWindow(card), isNotNull, reason: 'per volume');

      // Closing the last one removes the key; closing none is fine.
      await repo.closeRematchWindow(card);
      await repo.closeRematchWindow(card);
      expect(await _raw('mediaRematchWindows'), isNull);
    });

    test('the time is kept to the millisecond, in UTC', () async {
      final at = DateTime.utc(2026, 10, 28, 9, 0, 0, 123);
      await repo.openRematchWindow(
        phone,
        clipIds: {1},
        generation: 1,
        at: at.toLocal(),
      );

      final window = (await repo.rematchWindow(phone))!;
      expect(window.openedAt, at);
      expect(window.openedAt.isUtc, isTrue);
    });

    test('a second rebuild while one is open adds its clips and starts the '
        '24 hours again', () async {
      await repo.openRematchWindow(phone, clipIds: {3}, generation: 4, at: _t0);
      final later = _t0.add(const Duration(hours: 20));

      await repo.openRematchWindow(
        phone,
        clipIds: {8},
        generation: 1,
        at: later,
      );

      expect(
        await repo.rematchWindow(phone),
        RematchWindow(openedAt: later, clipIds: const {3, 8}, generation: 1),
      );
    });

    test('a rebuild after the old window ended starts a fresh one', () async {
      await repo.openRematchWindow(phone, clipIds: {3}, generation: 4, at: _t0);
      final later = _t0.add(rematchWindowLength);

      await repo.openRematchWindow(
        phone,
        clipIds: {8},
        generation: 1,
        at: later,
      );

      expect(
        await repo.rematchWindow(phone),
        RematchWindow(openedAt: later, clipIds: const {8}, generation: 1),
      );
    });

    test('a re-match moves the generation, and only of an open '
        'window', () async {
      await repo.openRematchWindow(phone, clipIds: {3}, generation: 4, at: _t0);

      await repo.recordRematch(phone, 9);
      await repo.recordRematch(card, 9);

      expect((await repo.rematchWindow(phone))!.generation, 9);
      expect(await repo.rematchWindow(card), isNull, reason: 'none opened');
    });

    test('kept when Shooting mode goes off', () async {
      await turnOn();
      await repo.openRematchWindow(phone, clipIds: {3}, generation: 4, at: _t0);

      await repo.turnShootingOff();

      expect(await repo.rematchWindow(phone), isNotNull);
    });

    test('never exported, and an import keeps it (D-146)', () async {
      expect(
        SettingsRepository.exportedKeys,
        isNot(contains(PhoneStateRepository.rematchWindowsKey)),
      );
      await repo.openRematchWindow(phone, clipIds: {3}, generation: 4, at: _t0);
      final text = await BackupService(db, clock).exportJson();
      expect(text, isNot(contains('mediaRematchWindows')));

      await BackupService(db, clock).importJson(
        File('test/data/backup/fixtures/backup_v1.json').readAsStringSync(),
      );

      expect(await repo.rematchWindow(phone), isNotNull);
    });

    for (final (name, value) in [
      ('not JSON', 'nope'),
      ('a list', '[1]'),
      ('a volume that is not an object', '{"external_primary": "private"}'),
      (
        'a time that is not a number',
        '{"external_primary": {"openedAtMs": "x", "clipIds": [1], '
            '"generation": 1}}',
      ),
      (
        'clip ids that are not numbers',
        '{"external_primary": {"openedAtMs": 1, "clipIds": ["private"], '
            '"generation": 1}}',
      ),
      (
        'a generation that is missing',
        '{"external_primary": {"openedAtMs": 1, "clipIds": [1]}}',
      ),
      (
        'a time that is not a whole number',
        '{"external_primary": {"openedAtMs": 9e99, "clipIds": [1], '
            '"generation": 1}}',
      ),
      (
        'a time out of range',
        '{"external_primary": {"openedAtMs": 99999999999999999, '
            '"clipIds": [1], "generation": 1}}',
      ),
    ]) {
      test('$name reads as no window, logging only the key', () async {
        final records = _record();
        await _put('mediaRematchWindows', value);

        expect(await repo.rematchWindow(phone), isNull);

        expect(
          records.map((r) => r.message),
          contains(contains('mediaRematchWindows')),
        );
        for (final r in records) {
          expect(r.message, isNot(contains(value)));
          expect(r.message, isNot(contains('private')));
        }
        // Read once, it is dropped: the next read has nothing to log.
        expect(await _raw('mediaRematchWindows'), isNull);
        records.clear();
        expect(await repo.rematchWindow(phone), isNull);
        expect(await repo.rematchWindow(card), isNull);
        expect(records, isEmpty);
        // Opening over it starts a fresh map.
        await repo.openRematchWindow(
          phone,
          clipIds: {1},
          generation: 1,
          at: _t0,
        );
        expect(await repo.rematchWindow(phone), isNotNull);
      });
    }

    test('a readable value is not touched by reading it', () async {
      await repo.openRematchWindow(phone, clipIds: {3}, generation: 4, at: _t0);
      final before = await _raw('mediaRematchWindows');
      final records = _record();

      expect(await repo.rematchWindow(phone), isNotNull);
      expect(await repo.rematchWindow(card), isNull);

      expect(await _raw('mediaRematchWindows'), before);
      expect(records, isEmpty);
    });

    test('a corrupt value met by a write (close, record) is replaced or '
        'left, never half-read', () async {
      await _put('mediaRematchWindows', 'nope');

      await repo.recordRematch(phone, 9);
      await repo.closeRematchWindow(phone);

      expect(await repo.rematchWindow(phone), isNull);
    });
  });

  group('a state stored before D-90', () {
    test('with earlierAdded: true still loads, and the next write drops the '
        'key', () async {
      await _put(
        'shootingMode',
        jsonEncode({
          'on': true,
          'baselines': {
            'external_primary': {'version': 'v1', 'generation': 40},
          },
          'since': '2026-10-28T09:00:00.000Z',
          'earlierAdded': true,
        }),
      );

      final state = await repo.loadShooting();
      expect(state.on, isTrue);
      expect(state.since, _t0);
      expect(state.baselines, {'external_primary': _phone});
      expect(await repo.watchShooting().first, state);

      // A write rewrites the whole value without the old key.
      expect(
        await repo.advanceBaseline(
          'external_primary',
          expectedSession: state,
          expected: _phone,
          next: const VolumeBaseline(version: 'v1', generation: 45),
        ),
        isTrue,
      );
      final json = jsonDecode((await _raw('shootingMode'))!) as Map;
      expect(json.containsKey('earlierAdded'), isFalse);
      expect((await repo.loadShooting()).since, _t0);
    });
  });

  group('advanceBaseline is compare-and-set', () {
    late ShootingState session;
    const next = VolumeBaseline(version: 'v1', generation: 45);

    setUp(() async {
      session = await turnOn();
    });

    Future<bool> advance({
      ShootingState? expectedSession,
      VolumeBaseline? expected = _phone,
      VolumeBaseline to = next,
      String volume = 'external_primary',
    }) => repo.advanceBaseline(
      volume,
      expectedSession: expectedSession ?? session,
      expected: expected,
      next: to,
    );

    test('it writes on a match', () async {
      expect(await advance(), isTrue);

      final state = await repo.loadShooting();
      expect(state.baselines, {'external_primary': next});
      expect(state.since, session.since);
      expect(state.on, isTrue);
    });

    test('it keeps the other volumes', () async {
      await repo.turnShootingOff();
      session = await turnOn({'external_primary': _phone, 'ABCD-1234': _card});

      expect(await advance(), isTrue);

      final state = await repo.loadShooting();
      expect(state.baselines, {'external_primary': next, 'ABCD-1234': _card});
    });

    test('it writes when the generation stays the same', () async {
      expect(await advance(to: _phone), isTrue);
      expect((await repo.loadShooting()).baselines, {
        'external_primary': _phone,
      });
    });

    test('it refuses after off/on (the since differs)', () async {
      await repo.turnShootingOff();
      clock.advance(_minute);
      final newer = await turnOn();

      expect(await advance(), isFalse);

      expect(await repo.loadShooting(), newer);
    });

    test('it refuses when Shooting mode is off', () async {
      await repo.turnShootingOff();

      expect(await advance(), isFalse);

      expect(await repo.loadShooting(), ShootingState.off);
      expect(await _raw('shootingMode'), isNull);
    });

    test('it refuses an expected session that is off', () async {
      expect(await advance(expectedSession: ShootingState.off), isFalse);

      expect(await repo.loadShooting(), session);
    });

    test('it refuses when the stored baseline changed', () async {
      const other = VolumeBaseline(version: 'v1', generation: 41);
      expect(await advance(expected: other), isFalse);
      const otherVersion = VolumeBaseline(version: 'v2', generation: 40);
      expect(await advance(expected: otherVersion), isFalse);

      expect(await repo.loadShooting(), session);
    });

    test('it refuses when moving backwards', () async {
      const back = VolumeBaseline(version: 'v1', generation: 39);

      expect(await advance(to: back), isFalse);

      expect(await repo.loadShooting(), session);
    });

    test(
      'a rebuilt volume may write a lower generation in one version',
      () async {
        const back = VolumeBaseline(version: 'v1', generation: 4);

        expect(
          await repo.advanceBaseline(
            'external_primary',
            expectedSession: session,
            expected: _phone,
            next: back,
            rebuilt: true,
          ),
          isTrue,
        );

        expect((await repo.loadShooting()).baselines, {
          'external_primary': back,
        });
      },
    );

    test('rebuilt still refuses a stale session or baseline', () async {
      const back = VolumeBaseline(version: 'v1', generation: 4);
      const other = VolumeBaseline(version: 'v1', generation: 41);
      expect(
        await repo.advanceBaseline(
          'external_primary',
          expectedSession: session,
          expected: other,
          next: back,
          rebuilt: true,
        ),
        isFalse,
      );
      await repo.turnShootingOff();
      clock.advance(_minute);
      final newer = await turnOn();
      expect(
        await repo.advanceBaseline(
          'external_primary',
          expectedSession: session,
          expected: _phone,
          next: back,
          rebuilt: true,
        ),
        isFalse,
      );

      expect(await repo.loadShooting(), newer);
    });

    test('a version change (Resync) may write a lower generation', () async {
      const resynced = VolumeBaseline(version: 'v2', generation: 3);

      expect(await advance(to: resynced), isTrue);

      expect((await repo.loadShooting()).baselines, {
        'external_primary': resynced,
      });
    });

    test(
      'it writes for a volume with no baseline when expected is null',
      () async {
        expect(
          await advance(volume: 'ABCD-1234', expected: null, to: _card),
          isTrue,
        );

        expect((await repo.loadShooting()).baselines, {
          'external_primary': _phone,
          'ABCD-1234': _card,
        });
      },
    );

    test('a stored baseline with expected null is refused', () async {
      expect(await advance(expected: null), isFalse);

      expect(await repo.loadShooting(), session);
    });

    test('a baseline that is stored while expected is not null and '
        'the volume has none is refused', () async {
      expect(
        await advance(volume: 'ABCD-1234', expected: _card, to: _card),
        isFalse,
      );

      expect(await repo.loadShooting(), session);
    });

    test('two concurrent calls with the same expected: one wins', () async {
      const a = VolumeBaseline(version: 'v1', generation: 50);
      const b = VolumeBaseline(version: 'v1', generation: 60);

      final results = await Future.wait([advance(to: a), advance(to: b)]);

      expect(results.where((r) => r), hasLength(1));
      final winner = results[0] ? a : b;
      expect((await repo.loadShooting()).baselines, {
        'external_primary': winner,
      });
    });

    test('a stale scan cannot overwrite a newer session', () async {
      // Scan A starts in the first session. Meanwhile the user turns Shooting
      // mode off and on, and the new session gets its own baseline.
      await repo.turnShootingOff();
      clock.advance(_minute);
      const fresh = VolumeBaseline(version: 'v9', generation: 1000);
      final newer = await turnOn({'external_primary': fresh});

      expect(await advance(expected: fresh), isFalse);
      expect(await advance(), isFalse);

      expect(await repo.loadShooting(), newer);
    });

    test('logs no versions or names', () async {
      final records = _record();
      await advance();
      await advance(to: const VolumeBaseline(version: 'v1', generation: 1));

      final lines = records.map((r) => r.message).join('\n');
      expect(lines, isNot(contains('v1')));
    });
  });

  group('the Still shooting? answer and the session', () {
    test('old shooting json reads stillAnswered false', () async {
      await _put(
        'shootingMode',
        jsonEncode({
          'on': true,
          'baselines': {
            'external_primary': {'version': 'v1', 'generation': 40},
          },
          'since': '2026-10-28T09:00:00.000Z',
        }),
      );

      final state = await repo.loadShooting();
      expect(state.on, isTrue);
      expect(state.stillAnswered, isFalse);
      // A null is the same as no key.
      await _put(
        'shootingMode',
        jsonEncode({
          'on': true,
          'baselines': <String, Object>{},
          'since': '2026-10-28T09:00:00.000Z',
          'stillAnswered': null,
        }),
      );
      expect((await repo.loadShooting()).stillAnswered, isFalse);
      expect((await repo.loadShooting()).on, isTrue);
    });

    test('a new session is not answered', () async {
      expect((await turnOn()).stillAnswered, isFalse);
    });

    test('advance keeps stillAnswered', () async {
      final session = await turnOn();
      expect(await repo.markStillAnswered(session.since!), isTrue);

      expect(
        await repo.advanceBaseline(
          'external_primary',
          expectedSession: await repo.loadShooting(),
          expected: _phone,
          next: const VolumeBaseline(version: 'v1', generation: 45),
        ),
        isTrue,
      );

      final state = await repo.loadShooting();
      expect(state.stillAnswered, isTrue);
      expect(state.baselines['external_primary']!.generation, 45);
    });

    test('mark answered only for the same session', () async {
      final session = await turnOn();
      final since = session.since!;

      // Another session (a minute earlier): nothing is written.
      expect(await repo.markStillAnswered(since.subtract(_minute)), isFalse);
      expect((await repo.loadShooting()).stillAnswered, isFalse);

      // The session: answered, and nothing else changes.
      expect(await repo.markStillAnswered(since), isTrue);
      final state = await repo.loadShooting();
      expect(state.stillAnswered, isTrue);
      expect(state.since, since);
      expect(state.baselines, session.baselines);
      expect(state.on, isTrue);

      // Already answered: nothing to write.
      expect(await repo.markStillAnswered(since), isFalse);
    });

    test('mark answered does nothing while off', () async {
      expect(await repo.markStillAnswered(_t0), isFalse);
      expect(await _raw('shootingMode'), isNull);
    });

    test('off forgets the answer; the next session asks again', () async {
      final session = await turnOn();
      await repo.markStillAnswered(session.since!);
      await repo.turnShootingOff();
      clock.advance(_minute);

      expect((await turnOn()).stillAnswered, isFalse);
    });

    test('a session with microseconds matches its milliseconds', () async {
      // A real clock keeps microseconds; the phone's copy keeps `sinceMs`.
      clock = FixedClock(_t0.add(const Duration(microseconds: 456)));
      repo = PhoneStateRepository(db, clock);
      final session = await turnOn();
      final fromPhone = DateTime.fromMillisecondsSinceEpoch(
        session.since!.millisecondsSinceEpoch,
        isUtc: true,
      );

      expect(session.isSession(fromPhone), isTrue);
      expect(session.isSession(fromPhone.add(_minute)), isFalse);
      expect(ShootingState.off.isSession(fromPhone), isFalse);
      expect(await repo.markStillAnswered(fromPhone), isTrue);
      expect(await repo.endSession(fromPhone), isTrue);
      expect(await repo.loadShooting(), ShootingState.off);
    });

    test('end session turns off only the same session', () async {
      final session = await turnOn();
      final since = session.since!;

      expect(await repo.endSession(since.add(_minute)), isFalse);
      expect((await repo.loadShooting()).on, isTrue);

      expect(await repo.endSession(since), isTrue);
      expect(await repo.loadShooting(), ShootingState.off);
      expect(await _raw('shootingMode'), isNull);

      // Already off.
      expect(await repo.endSession(since), isFalse);
    });

    test('the answer is logged without a time', () async {
      final records = _record();
      final session = await turnOn();
      await repo.markStillAnswered(session.since!);
      await repo.endSession(session.since!);

      final lines = records.map((r) => r.message).join('\n');
      expect(lines, contains('answered'));
      expect(lines, isNot(contains('2026')));
    });
  });

  test('logs counts only, never values', () async {
    final records = _record();
    await turnOn({'external_primary': _phone});
    await repo.markAccessWasFull();
    await repo.turnShootingOff();

    expect(records, isNotEmpty);
    final lines = records.map((r) => r.message).join('\n');
    expect(lines, isNot(contains('"v1"')));
    expect(lines, isNot(contains('2026')));
  });

  group('the free week and the last known plan (D-228)', () {
    final t0 = DateTime.utc(2026, 12, 2, 9);

    Future<void> touchAt(DateTime at) => repo.touchPlanClock(at);

    test('the keys are the documented names', () {
      expect(PhoneStateRepository.freeWeekStartedAtKey, 'freeWeekStartedAt');
      expect(PhoneStateRepository.latestSeenAtKey, 'latestSeenAt');
      expect(PhoneStateRepository.lastKnownPlanKey, 'lastKnownPlan');
      expect(PhoneStateRepository.purchaseEverSeenKey, 'purchaseEverSeen');
      expect(PhoneStateRepository.freeWeekSheetShownKey, 'freeWeekSheetShown');
      expect(PhoneStateRepository.plansAtEndShownKey, 'plansAtEndShown');
    });

    group('the clock', () {
      test(
        'planClock on an empty store is two nulls and writes nothing',
        () async {
          final clockNow = await repo.planClock();

          expect(clockNow.startedAt, isNull);
          expect(clockNow.latestSeenAt, isNull);
          expect(await db.select(db.settings).get(), isEmpty);
        },
      );

      test('touchPlanClock on an empty store: both dates are now', () async {
        final stored = await repo.touchPlanClock(t0);

        expect(stored.startedAt, t0);
        expect(stored.latestSeenAt, t0);
        expect(stored.startedAt.isUtc, isTrue);
        expect(stored.latestSeenAt.isUtc, isTrue);
        expect(await _raw('freeWeekStartedAt'), '${t0.millisecondsSinceEpoch}');
        expect(await _raw('latestSeenAt'), '${t0.millisecondsSinceEpoch}');
        final read = await repo.planClock();
        expect(read.startedAt, t0);
        expect(read.latestSeenAt, t0);
      });

      test('a second touch keeps the start and moves latestSeenAt only '
          'forward', () async {
        await touchAt(t0);
        final later = t0.add(const Duration(days: 2));

        final stored = await repo.touchPlanClock(later);

        expect(stored.startedAt, t0);
        expect(stored.latestSeenAt, later);
        final read = await repo.planClock();
        expect(read.startedAt, t0);
        expect(read.latestSeenAt, later);
      });

      test('a touch with the clock moved back: latestSeenAt stays', () async {
        await touchAt(t0.add(const Duration(days: 8)));

        final stored = await repo.touchPlanClock(t0);

        expect(stored.startedAt, t0.add(const Duration(days: 8)));
        expect(stored.latestSeenAt, t0.add(const Duration(days: 8)));
        expect(
          (await repo.planClock()).latestSeenAt,
          t0.add(const Duration(days: 8)),
        );
      });

      test('an existing install (onboardingDone, no start): its week starts '
          'at this touch', () async {
        await repo.markOnboardingDone();
        expect((await repo.planClock()).startedAt, isNull);

        final stored = await repo.touchPlanClock(t0);

        expect(stored.startedAt, t0);
        expect(stored.latestSeenAt, t0);
      });

      test('two touches at once write one start', () async {
        final later = t0.add(const Duration(minutes: 1));

        final results = await Future.wait([
          repo.touchPlanClock(t0),
          repo.touchPlanClock(later),
        ]);

        expect(results[0].startedAt, t0);
        expect(results[1].startedAt, t0, reason: 'the second saw the first');
        expect(results[1].latestSeenAt, later);
        final read = await repo.planClock();
        expect(read.startedAt, t0);
        expect(read.latestSeenAt, later);
      });

      test('a touch changes nothing else in the settings', () async {
        await repo.markOnboardingDone();

        await touchAt(t0);

        final keys = [
          for (final row in await db.select(db.settings).get()) row.key,
        ]..sort();
        expect(keys, ['freeWeekStartedAt', 'latestSeenAt', 'onboardingDone']);
      });

      test('microseconds are cut to whole milliseconds', () async {
        final stored = await repo.touchPlanClock(
          DateTime.utc(2026, 12, 2, 9, 0, 0, 5, 999),
        );

        expect(stored.startedAt, DateTime.utc(2026, 12, 2, 9, 0, 0, 5));
        expect(stored.latestSeenAt, DateTime.utc(2026, 12, 2, 9, 0, 0, 5));
      });

      test('a local time is stored as the same instant', () async {
        final local = DateTime.fromMillisecondsSinceEpoch(
          t0.millisecondsSinceEpoch,
        );

        final stored = await repo.touchPlanClock(local);

        expect(stored.startedAt, t0);
        expect(await _raw('freeWeekStartedAt'), '${t0.millisecondsSinceEpoch}');
      });

      for (final bad in [
        '{not json',
        '"yesterday"',
        'true',
        '1.5',
        'null',
        '[1]',
        '9999999999999999',
      ]) {
        test('an unreadable start ($bad) is replaced by now and its key '
            'logged, not its value', () async {
          await _put('freeWeekStartedAt', bad);
          await _put('latestSeenAt', '${t0.millisecondsSinceEpoch}');
          final records = _record();
          final now = t0.add(const Duration(days: 1));

          final stored = await repo.touchPlanClock(now);

          expect(stored.startedAt, now);
          expect(stored.latestSeenAt, now);
          expect(
            await _raw('freeWeekStartedAt'),
            '${now.millisecondsSinceEpoch}',
          );
          final lines = records.map((r) => r.message).join('\n');
          expect(lines, contains('freeWeekStartedAt'));
          expect(lines, isNot(contains(bad)));
        });

        test('an unreadable latestSeenAt ($bad) is replaced by now and its '
            'key logged, not its value; the start stays', () async {
          await _put('freeWeekStartedAt', '${t0.millisecondsSinceEpoch}');
          await _put('latestSeenAt', bad);
          final records = _record();
          final now = t0.add(const Duration(days: 1));

          final stored = await repo.touchPlanClock(now);

          expect(stored.startedAt, t0);
          expect(stored.latestSeenAt, now);
          final lines = records.map((r) => r.message).join('\n');
          expect(lines, contains('latestSeenAt'));
          expect(lines, isNot(contains(bad)));
        });

        test('planClock reads an unreadable value ($bad) as none, key name '
            'only, and writes nothing', () async {
          await _put('freeWeekStartedAt', bad);
          await _put('latestSeenAt', bad);
          final records = _record();

          final read = await repo.planClock();

          expect(read.startedAt, isNull);
          expect(read.latestSeenAt, isNull);
          expect(await _raw('freeWeekStartedAt'), bad);
          final lines = records.map((r) => r.message).join('\n');
          expect(lines, contains('freeWeekStartedAt'));
          expect(lines, contains('latestSeenAt'));
          expect(lines, isNot(contains(bad)));
        });
      }

      test('a time before 1970 survives', () async {
        final old = DateTime.utc(1969, 12, 31, 23);

        await touchAt(old);

        expect((await repo.planClock()).startedAt, old);
      });

      test('touching logs no date', () async {
        final records = _record();

        await touchAt(t0);
        await touchAt(t0.add(const Duration(days: 1)));

        final lines = records.map((r) => r.message).join('\n');
        expect(lines, isNot(contains('2026')));
        expect(lines, isNot(contains('${t0.millisecondsSinceEpoch}')));
      });
    });

    group('the last known plan', () {
      LastKnownPlan plan(
        PlanState state,
        PlanProduct? product, [
        DateTime? at,
      ]) => LastKnownPlan(state: state, product: product, checkedAt: at ?? t0);

      test('none stored is null', () async {
        expect(await repo.lastKnownPlan(), isNull);
      });

      for (final state in PlanState.values) {
        for (final product in [null, ...PlanProduct.values]) {
          test('round trip: ${state.name} / ${product?.name}', () async {
            await repo.recordPlanCheck(plan(state, product));

            final read = await repo.lastKnownPlan();

            expect(read, isNotNull);
            expect(read!.state, state);
            expect(read.product, product);
            expect(read.checkedAt, t0);
            expect(read.checkedAt.isUtc, isTrue);
          });
        }
      }

      test('is stored as one JSON object with the documented names', () async {
        await repo.recordPlanCheck(plan(PlanState.active, PlanProduct.yearly));

        expect(jsonDecode((await _raw('lastKnownPlan'))!), {
          'state': 'active',
          'product': 'yearly',
          'checkedAtMs': t0.millisecondsSinceEpoch,
        });
        await repo.recordPlanCheck(plan(PlanState.ended, null));
        expect(
          (jsonDecode((await _raw('lastKnownPlan'))!) as Map)['product'],
          isNull,
        );
      });

      test('recording again replaces it, never adds a row', () async {
        await repo.recordPlanCheck(plan(PlanState.active, PlanProduct.monthly));
        final later = t0.add(const Duration(days: 3));
        await repo.recordPlanCheck(
          plan(PlanState.cancelled, PlanProduct.monthly, later),
        );

        final read = await repo.lastKnownPlan();
        expect(read!.state, PlanState.cancelled);
        expect(read.checkedAt, later);
        final rows = await (db.select(
          db.settings,
        )..where((s) => s.key.equals('lastKnownPlan'))).get();
        expect(rows, hasLength(1));
      });

      test('microseconds are cut to whole milliseconds', () async {
        await repo.recordPlanCheck(
          plan(
            PlanState.trial,
            null,
            DateTime.utc(2026, 12, 2, 9, 0, 0, 5, 999),
          ),
        );

        expect(
          (await repo.lastKnownPlan())!.checkedAt,
          DateTime.utc(2026, 12, 2, 9, 0, 0, 5),
        );
      });

      for (final bad in [
        '{not json',
        'null',
        '[]',
        '"active"',
        '42',
        '{}',
        '{"state":"active","product":"yearly"}',
        '{"state":"gold","product":"yearly","checkedAtMs":1}',
        '{"state":"active","product":"weekly","checkedAtMs":1}',
        '{"state":"active","product":7,"checkedAtMs":1}',
        '{"state":7,"product":null,"checkedAtMs":1}',
        '{"state":"active","product":"yearly","checkedAtMs":"1"}',
        '{"state":"active","product":"yearly","checkedAtMs":1.5}',
        '{"state":"active","product":"yearly","checkedAtMs":9999999999999999}',
        '{"state":"active","product":"yearly","checkedAtMs":null}',
      ]) {
        test('an unreadable value ($bad) is null, key name only', () async {
          await _put('lastKnownPlan', bad);
          final records = _record();

          expect(await repo.lastKnownPlan(), isNull);

          final lines = records.map((r) => r.message).join('\n');
          expect(lines, contains('lastKnownPlan'));
          expect(lines, isNot(contains(bad)));
          expect(lines, isNot(contains('gold')));
          expect(lines, isNot(contains('weekly')));
        });
      }

      test('a corrupt value is replaced by a new record', () async {
        await _put('lastKnownPlan', '{not json');

        await repo.recordPlanCheck(
          plan(PlanState.pending, PlanProduct.monthly),
        );

        expect((await repo.lastKnownPlan())!.state, PlanState.pending);
      });

      test('recording logs the state and product only', () async {
        final records = _record();

        await repo.recordPlanCheck(plan(PlanState.active, PlanProduct.yearly));

        final lines = records.map((r) => r.message).join('\n');
        expect(lines, contains('active'));
        expect(lines, contains('yearly'));
        expect(lines, isNot(contains('2026')));
        expect(lines, isNot(contains('${t0.millisecondsSinceEpoch}')));
      });
    });

    group('purchaseEverSeen and the two once-only flags', () {
      final flags =
          <
            ({
              String name,
              String key,
              Future<bool> Function() read,
              Future<void> Function() mark,
            })
          >[
            (
              name: 'purchaseEverSeen',
              key: PhoneStateRepository.purchaseEverSeenKey,
              read: () => repo.purchaseEverSeen(),
              mark: () => repo.markPurchaseSeen(),
            ),
            (
              name: 'freeWeekSheetShown',
              key: PhoneStateRepository.freeWeekSheetShownKey,
              read: () => repo.freeWeekSheetShown(),
              mark: () => repo.markFreeWeekSheetShown(),
            ),
            (
              name: 'plansAtEndShown',
              key: PhoneStateRepository.plansAtEndShownKey,
              read: () => repo.plansAtEndShown(),
              mark: () => repo.markPlansAtEndShown(),
            ),
          ];

      for (final flag in flags) {
        group(flag.name, () {
          test('false until marked, true after, once or twice', () async {
            expect(await flag.read(), isFalse);

            await flag.mark();
            await flag.mark();

            expect(await flag.read(), isTrue);
            expect(await _raw(flag.key), 'true');
          });

          test('marking one leaves the other two false', () async {
            await flag.mark();

            final answers = [
              for (final other in flags)
                if (other.key != flag.key) await other.read(),
            ];
            expect(answers, [false, false]);
          });

          for (final bad in ['"yes"', 'not json', '1', 'null']) {
            test(
              'an unreadable value ($bad) is false, key name only',
              () async {
                await _put(flag.key, bad);
                final records = _record();

                expect(await flag.read(), isFalse);

                final lines = records.map((r) => r.message).join('\n');
                expect(lines, contains(flag.key));
                expect(lines, isNot(contains(bad)));
              },
            );
          }
        });
      }

      test('marks log what happened, never a value', () async {
        final records = _record();

        await repo.markPurchaseSeen();
        await repo.markFreeWeekSheetShown();
        await repo.markPlansAtEndShown();

        final lines = records.map((r) => r.message).toList();
        expect(lines, contains('Marked that a purchase was seen'));
        expect(lines, contains('Marked the free-week sheet shown'));
        expect(lines, contains('Marked Plans shown at the end'));
      });

      // R15-5: only a verified PURCHASED purchase sets it, through
      // markPurchaseSeen alone. Task 5 must still pin that its controller
      // calls markPurchaseSeen only for `pending == false`.
      test('purchaseEverSeen is written by markPurchaseSeen alone', () async {
        await repo.touchPlanClock(t0);
        for (final state in PlanState.values) {
          for (final product in [null, ...PlanProduct.values]) {
            await repo.recordPlanCheck(
              LastKnownPlan(state: state, product: product, checkedAt: t0),
            );
          }
        }
        await repo.markFreeWeekSheetShown();
        await repo.markPlansAtEndShown();
        await repo.markOnboardingDone();
        await repo.recordVolumeVersion('external_primary', 'v1');

        expect(await repo.purchaseEverSeen(), isFalse);
        expect(await _raw('purchaseEverSeen'), isNull);

        await repo.markPurchaseSeen();

        expect(await repo.purchaseEverSeen(), isTrue);
      });
    });

    group('watchPlan', () {
      Future<List<int>> collect(Future<void> Function() writes) async {
        var count = 0;
        final counts = <int>[];
        final sub = repo.watchPlan().listen((_) => counts.add(++count));
        addTearDown(sub.cancel);
        await pumpEventQueue();
        counts.clear();
        count = 0;
        await writes();
        await pumpEventQueue();
        return counts;
      }

      test('emits for the start', () async {
        expect(await collect(() => repo.touchPlanClock(t0)), isNotEmpty);
      });

      test('emits when only latestSeenAt moves', () async {
        await repo.touchPlanClock(t0);

        final counts = await collect(
          () => repo.touchPlanClock(t0.add(const Duration(hours: 1))),
        );

        expect(counts, hasLength(1));
      });

      test('emits for lastKnownPlan', () async {
        final counts = await collect(
          () => repo.recordPlanCheck(
            LastKnownPlan(
              state: PlanState.active,
              product: PlanProduct.monthly,
              checkedAt: t0,
            ),
          ),
        );

        expect(counts, hasLength(1));
      });

      test('emits for purchaseEverSeen', () async {
        expect(await collect(() => repo.markPurchaseSeen()), hasLength(1));
      });

      test(
        'does not emit for homeTipSeen, the two flags or other keys',
        () async {
          final counts = await collect(() async {
            await repo.markHomeTipSeen();
            await repo.markFreeWeekSheetShown();
            await repo.markPlansAtEndShown();
            await repo.markOnboardingDone();
            await _put('somethingElse', '1');
          });

          expect(counts, isEmpty);
        },
      );

      test(
        'a touch that changes nothing, and a repeat mark, do not emit',
        () async {
          await repo.touchPlanClock(t0);
          await repo.markPurchaseSeen();

          final counts = await collect(() async {
            await repo.touchPlanClock(t0.subtract(const Duration(days: 1)));
            await repo.markPurchaseSeen();
          });

          expect(counts, isEmpty);
        },
      );

      test('emits once on listening, then only on a change', () async {
        var count = 0;
        final sub = repo.watchPlan().listen((_) => count++);
        addTearDown(sub.cancel);
        await pumpEventQueue();

        expect(count, 1);
      });
    });

    group('the debug switches of TakeTray Dev (D-231)', () {
      test('debugSetFreeWeek writes the start and the time seen as given, '
          'moving the time seen back too', () async {
        await repo.touchPlanClock(t0.add(const Duration(days: 3)));

        await repo.debugSetFreeWeek(
          t0.subtract(const Duration(days: 6)),
          now: t0,
        );

        final stored = await repo.planClock();
        expect(stored.startedAt, t0.subtract(const Duration(days: 6)));
        expect(stored.latestSeenAt, t0);
      });

      test(
        'debugSetFreeWeek on an empty store writes both, nothing else',
        () async {
          await repo.debugSetFreeWeek(t0, now: t0);

          final keys = (await db.select(db.settings).get())
              .map((row) => row.key)
              .toSet();
          expect(keys, {
            PhoneStateRepository.freeWeekStartedAtKey,
            PhoneStateRepository.latestSeenAtKey,
          });
          final stored = await repo.planClock();
          expect(stored.startedAt, t0);
          expect(stored.latestSeenAt, t0);
        },
      );

      test('debugSetFreeWeek keeps whole milliseconds, as touchPlanClock '
          'does (a time with microseconds)', () async {
        await repo.debugSetFreeWeek(
          DateTime.utc(2026, 12, 2, 9, 0, 0, 123, 456),
          now: DateTime.utc(2026, 12, 2, 9, 0, 0, 789, 12),
        );

        final stored = await repo.planClock();
        expect(stored.startedAt, DateTime.utc(2026, 12, 2, 9, 0, 0, 123));
        expect(stored.latestSeenAt, DateTime.utc(2026, 12, 2, 9, 0, 0, 789));
      });

      test('debugClearPlan removes the last known plan and "a purchase was '
          'seen", and touches no other key (T15 M2)', () async {
        await repo.touchPlanClock(t0);
        await repo.recordPlanCheck(
          LastKnownPlan(
            state: PlanState.active,
            product: PlanProduct.yearly,
            checkedAt: t0,
          ),
        );
        await repo.markPurchaseSeen();
        await repo.markFreeWeekSheetShown();
        await repo.markPlansAtEndShown();
        await repo.markPracticeGuideOffered();

        await repo.debugClearPlan();

        expect(await repo.lastKnownPlan(), isNull);
        expect(await repo.purchaseEverSeen(), isFalse);
        // The week's dates, the two moments and the other phone state stay.
        expect((await repo.planClock()).startedAt, t0);
        expect((await repo.planClock()).latestSeenAt, t0);
        expect(await repo.freeWeekSheetShown(), isTrue);
        expect(await repo.plansAtEndShown(), isTrue);
        expect(await repo.practiceGuideOffered(), isTrue);
      });

      test('debugClearPlan on an empty store is harmless, and a plan can be '
          'recorded again after it', () async {
        await repo.debugClearPlan();
        expect(await repo.lastKnownPlan(), isNull);
        expect(await repo.purchaseEverSeen(), isFalse);

        await repo.markPurchaseSeen();
        await repo.debugClearPlan();
        await repo.markPurchaseSeen();
        expect(await repo.purchaseEverSeen(), isTrue);
      });

      test('debugClearMoments makes both once-only flags false and touches '
          'no other key', () async {
        await repo.markFreeWeekSheetShown();
        await repo.markPlansAtEndShown();
        await repo.markPurchaseSeen();
        await repo.markPracticeGuideOffered();
        await repo.touchPlanClock(t0);

        await repo.debugClearMoments();

        expect(await repo.freeWeekSheetShown(), isFalse);
        expect(await repo.plansAtEndShown(), isFalse);
        expect(await repo.purchaseEverSeen(), isTrue);
        expect(await repo.practiceGuideOffered(), isTrue);
        expect((await repo.planClock()).startedAt, t0);
      });

      test('debugClearMoments on an empty store is harmless and the flags '
          'can be marked again', () async {
        await repo.debugClearMoments();
        expect(await repo.freeWeekSheetShown(), isFalse);

        await repo.markFreeWeekSheetShown();
        expect(await repo.freeWeekSheetShown(), isTrue);
        await repo.debugClearMoments();
        await repo.markPlansAtEndShown();
        expect(await repo.freeWeekSheetShown(), isFalse);
        expect(await repo.plansAtEndShown(), isTrue);
      });
    });

    test('none of the six keys is exported', () async {
      const keys = [
        PhoneStateRepository.freeWeekStartedAtKey,
        PhoneStateRepository.latestSeenAtKey,
        PhoneStateRepository.lastKnownPlanKey,
        PhoneStateRepository.purchaseEverSeenKey,
        PhoneStateRepository.freeWeekSheetShownKey,
        PhoneStateRepository.plansAtEndShownKey,
      ];
      await repo.touchPlanClock(t0);
      await repo.recordPlanCheck(
        LastKnownPlan(state: PlanState.trial, product: null, checkedAt: t0),
      );
      await repo.markPurchaseSeen();
      await repo.markFreeWeekSheetShown();
      await repo.markPlansAtEndShown();

      final exported = await BackupService(db, clock).exportJson();

      for (final key in keys) {
        expect(SettingsRepository.exportedKeys, isNot(contains(key)));
        expect(exported, isNot(contains(key)), reason: key);
      }
    });
  });
}
