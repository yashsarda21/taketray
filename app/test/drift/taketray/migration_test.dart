// dart format width=80
// Generated once by `drift_dev make-migrations` (schema v2), then filled in by
// hand: make-migrations never rewrites this file once it exists, and
// tool/check_generated keeps it (D-120). The schema helpers in generated/ are
// regenerated. The v2 to v3 tests were added by hand (D-204).
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/data/database/app_database.dart';
import 'package:taketray/domain/models/copy_root.dart';

import 'generated/schema.dart';
import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v2.dart' as v2;
import 'generated/schema_v3.dart' as v3;

// Times as the database stores them: UTC milliseconds.
final int _t = DateTime.utc(
  2026,
  10,
  26,
  9,
  30,
  15,
  123,
).millisecondsSinceEpoch;
final int _t2 = DateTime.utc(2026, 11, 2, 18, 5).millisecondsSinceEpoch;
const int _hour = 3600 * 1000;

/// Wraps the database's opener so that "the process dies" right after the
/// migrations ran and `beforeOpen` finished, before Drift writes the new
/// `user_version` (it does that after `beforeOpen`, outside any transaction).
class _DieBeforeVersionWrite extends QueryInterceptor {
  @override
  Future<bool> ensureOpen(QueryExecutor executor, QueryExecutorUser user) =>
      executor.ensureOpen(_DyingUser(user));
}

class _DyingUser implements QueryExecutorUser {
  _DyingUser(this._inner);

  final QueryExecutorUser _inner;

  @override
  int get schemaVersion => _inner.schemaVersion;

  @override
  Future<void> beforeOpen(
    QueryExecutor executor,
    OpeningDetails details,
  ) async {
    await _inner.beforeOpen(executor, details);
    throw StateError('killed before the version was written');
  }
}

/// Makes drift's `beforeOpen` think the file was just created, though it
/// already has a version: what `onCreate` finds when another engine made the
/// file between this one's read of the version and its transaction (D-164).
class _PretendNew extends QueryInterceptor {
  @override
  Future<bool> ensureOpen(QueryExecutor executor, QueryExecutorUser user) =>
      executor.ensureOpen(_PretendNewUser(user));
}

class _PretendNewUser implements QueryExecutorUser {
  _PretendNewUser(this._inner);

  final QueryExecutorUser _inner;

  @override
  int get schemaVersion => _inner.schemaVersion;

  @override
  Future<void> beforeOpen(QueryExecutor executor, OpeningDetails details) =>
      _inner.beforeOpen(executor, OpeningDetails(null, details.versionNow));
}

/// Hands the migrations an executor on which the v3 step fails half way:
/// its `ADD COLUMN copy_root` runs, then the statement reports a failure, so
/// the column exists when the transaction has to roll back. (The migrations
/// run on the executor `beforeOpen` is given, so the opener's user is
/// wrapped. Drift ignores a failed `user_version` write, so that is no place
/// for the failure.)
class _FailV3 extends QueryInterceptor {
  @override
  Future<bool> ensureOpen(QueryExecutor executor, QueryExecutorUser user) =>
      executor.ensureOpen(_FailV3User(user));
}

class _FailV3User implements QueryExecutorUser {
  _FailV3User(this._inner);

  final QueryExecutorUser _inner;

  @override
  int get schemaVersion => _inner.schemaVersion;

  @override
  Future<void> beforeOpen(QueryExecutor executor, OpeningDetails details) =>
      _inner.beforeOpen(executor.interceptWith(_FailAfterAddColumn()), details);
}

class _FailAfterAddColumn extends QueryInterceptor {
  @override
  Future<void> runCustom(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    await executor.runCustom(statement, args);
    if (statement.contains('copy_root')) {
      throw StateError('injected: the v3 step failed after its column');
    }
  }
}

/// Opens a raw connection: no migrations, no version.
class _NoMigrations implements QueryExecutorUser {
  @override
  int get schemaVersion => 0;

  @override
  Future<void> beforeOpen(QueryExecutor executor, OpeningDetails details) =>
      Future.value();
}

Future<List<String>> _sortedRows(
  AppDatabase db,
  TableInfo<Table, Object?> table,
) async => [for (final row in await db.select(table).get()) '$row']..sort();

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  group('simple database migrations', () {
    // These simple tests verify all possible schema updates with a simple (no
    // data) migration. This is a quick way to ensure that written database
    // migrations properly alter the schema.
    const versions = GeneratedHelper.versions;
    for (final (i, fromVersion) in versions.indexed) {
      group('from $fromVersion', () {
        for (final toVersion in versions.skip(i + 1)) {
          test('to $toVersion', () async {
            final schema = await verifier.schemaAt(fromVersion);
            final db = AppDatabase(schema.newConnection());
            await verifier.migrateAndValidate(db, toVersion);
            await db.close();
          });
        }
      });
    }
  });

  // A phone at v1: two reels, each with a VN session (Goa at T, Lisbon at
  // T2), clips detected and picked, To tag and Skipped rows, a reference,
  // copies (one of a clip that was deleted since, D-54), settings and the
  // zone timeline.
  final oldReels = [
    v1.ReelsData(
      id: 3,
      name: 'Goa 🌴',
      description: 'Beach week',
      status: 'collecting',
      createdAt: _t - 48 * _hour,
      updatedAt: _t - _hour,
    ),
    v1.ReelsData(
      id: 7,
      name: 'Lisbon',
      status: 'ready',
      createdAt: _t - 24 * _hour,
      updatedAt: _t2,
    ),
  ];
  final oldClips = [
    v1.ClipsData(
      id: 10,
      source: 'mediaStore',
      mediaStoreId: 1000000041,
      volumeName: 'external_primary',
      sizeBytes: 3000000000,
      durationMs: 61500,
      dateTakenUtc: _t - 50 * _hour,
      displayName: 'VID_20261024_073015.mp4',
      width: 3840,
      height: 2160,
      mimeType: 'video/mp4',
      timeZoneId: 'Asia/Kolkata',
      generationAdded: 52311,
      firstSeenAt: _t - 49 * _hour,
      missing: 0,
      lastVerifiedAt: _t - _hour,
    ),
    v1.ClipsData(
      id: 11,
      source: 'picker',
      pickerUri: 'content://media/picker/0/com.android.providers.media/42',
      sizeBytes: 8123456,
      durationMs: 4000,
      dateTakenUtc: _t - 30 * _hour,
      displayName: 'friend.mp4',
      width: 1080,
      height: 1920,
      mimeType: 'video/quicktime',
      firstSeenAt: _t - 29 * _hour,
      missing: 1,
    ),
    v1.ClipsData(
      id: 12,
      source: 'mediaStore',
      mediaStoreId: 77,
      volumeName: '1234-abcd',
      sizeBytes: 0,
      durationMs: 0,
      dateTakenUtc: _t - 2 * _hour,
      displayName: 'VID_2.mp4',
      width: 0,
      height: 0,
      mimeType: 'video/mp4',
      firstSeenAt: _t - _hour,
      missing: 0,
    ),
  ];
  final oldLinks = [
    v1.ClipReelsData(clipId: 10, reelId: 3, addedAt: _t - 48 * _hour),
    v1.ClipReelsData(clipId: 10, reelId: 7, addedAt: _t - 20 * _hour),
    v1.ClipReelsData(clipId: 11, reelId: 7, addedAt: _t - 20 * _hour),
  ];
  final oldInbox = [
    v1.InboxData(clipId: 12, state: 'pending', addedAt: _t - _hour),
  ];
  final oldReferences = [
    v1.ReelReferencesData(
      id: 1,
      reelId: 3,
      url: 'https://www.instagram.com/p/ABC123/',
      source: 'instagram',
      label: 'Slow pans',
      createdAt: _t - 40 * _hour,
    ),
  ];
  final oldSessions = [
    v1.VnSessionsData(reelId: 3, folderName: 'Goa', createdAt: _t),
    v1.VnSessionsData(reelId: 7, folderName: 'Lisbon (2)', createdAt: _t2),
  ];
  final oldCopies = [
    const v1.VnCopiesData(
      reelId: 3,
      clipId: 10,
      copyMediaStoreId: 1000000500,
      fileName: '2026-10-24_13-00-15.mp4',
      sizeBytes: 3000000000,
    ),
    // Clip 9 was removed from its last reel and deleted; the copy stays.
    const v1.VnCopiesData(
      reelId: 3,
      clipId: 9,
      copyMediaStoreId: 1000000501,
      fileName: '2026-10-24_13-00-15_2.mp4',
      sizeBytes: 5000,
    ),
    const v1.VnCopiesData(
      reelId: 7,
      clipId: 11,
      copyMediaStoreId: 1000000502,
      fileName: '2026-10-25_03-30-15.mov',
      sizeBytes: 8123456,
    ),
  ];
  final oldSettings = [
    const v1.SettingsData(
      key: 'watchedFolders',
      value: '["DCIM/Camera","Movies/WhatsApp"]',
    ),
    const v1.SettingsData(key: 'shootingMode', value: '{"on":false}'),
  ];
  final oldZones = [
    v1.ZoneTimelineData(at: _t - 100 * _hour, zoneId: 'Asia/Kolkata'),
    v1.ZoneTimelineData(at: _t - 10 * _hour, zoneId: 'Europe/Lisbon'),
  ];

  void insertV1(Batch batch, v1.DatabaseAtV1 oldDb) {
    batch
      ..insertAll(oldDb.reels, oldReels)
      ..insertAll(oldDb.clips, oldClips)
      ..insertAll(oldDb.clipReels, oldLinks)
      ..insertAll(oldDb.inbox, oldInbox)
      ..insertAll(oldDb.reelReferences, oldReferences)
      ..insertAll(oldDb.vnSessions, oldSessions)
      ..insertAll(oldDb.vnCopies, oldCopies)
      ..insertAll(oldDb.settings, oldSettings)
      ..insertAll(oldDb.zoneTimeline, oldZones);
  }

  /// Fills a v1 database the way a phone left it.
  Future<InitializedSchema> phoneAtV1() async {
    final schema = await verifier.schemaAt(1);
    final oldDb = v1.DatabaseAtV1(schema.newConnection());
    await oldDb.batch((b) => insertV1(b, oldDb));
    await oldDb.close();
    return schema;
  }

  /// Every row of every table, as text, sorted.
  Future<String> everyRow(AppDatabase db) async => [
    for (final table in db.allTables)
      '${table.actualTableName}: ${await _sortedRows(db, table)}',
  ].join('\n');

  test('migration from v1 to v2 does not corrupt data', () async {
    // Every v1 row comes through unchanged; the new columns are filled.
    final expectedReels = [
      for (final r in oldReels)
        v2.ReelsData(
          id: r.id,
          name: r.name,
          description: r.description,
          status: r.status,
          createdAt: r.createdAt,
          updatedAt: r.updatedAt,
        ),
    ];
    final expectedClips = [
      for (final c in oldClips)
        v2.ClipsData(
          id: c.id,
          source: c.source,
          mediaStoreId: c.mediaStoreId,
          volumeName: c.volumeName,
          pickerUri: c.pickerUri,
          sizeBytes: c.sizeBytes,
          durationMs: c.durationMs,
          dateTakenUtc: c.dateTakenUtc,
          displayName: c.displayName,
          width: c.width,
          height: c.height,
          mimeType: c.mimeType,
          timeZoneId: c.timeZoneId,
          generationAdded: c.generationAdded,
          firstSeenAt: c.firstSeenAt,
          missing: c.missing,
          lastVerifiedAt: c.lastVerifiedAt,
        ),
    ];
    final expectedLinks = [
      for (final l in oldLinks)
        v2.ClipReelsData(
          clipId: l.clipId,
          reelId: l.reelId,
          addedAt: l.addedAt,
        ),
    ];
    final expectedInbox = [
      for (final i in oldInbox)
        v2.InboxData(clipId: i.clipId, state: i.state, addedAt: i.addedAt),
    ];
    final expectedReferences = [
      for (final r in oldReferences)
        v2.ReelReferencesData(
          id: r.id,
          reelId: r.reelId,
          url: r.url,
          source: r.source,
          label: r.label,
          createdAt: r.createdAt,
        ),
    ];
    // Every v1 session was a VN one.
    final expectedSessions = [
      v2.VnSessionsData(
        reelId: 3,
        editor: 'vn',
        folderName: 'Goa',
        createdAt: _t,
      ),
      v2.VnSessionsData(
        reelId: 7,
        editor: 'vn',
        folderName: 'Lisbon (2)',
        createdAt: _t2,
      ),
    ];
    // Each copy's time is its own session's start: the best v1 knows.
    final sessionStart = {3: _t, 7: _t2};
    final expectedCopies = [
      for (final c in oldCopies)
        v2.VnCopiesData(
          reelId: c.reelId,
          clipId: c.clipId,
          copyMediaStoreId: c.copyMediaStoreId,
          fileName: c.fileName,
          sizeBytes: c.sizeBytes,
          copiedAt: sessionStart[c.reelId]!,
        ),
    ];
    final expectedSettings = [
      for (final s in oldSettings) v2.SettingsData(key: s.key, value: s.value),
    ];
    final expectedZones = [
      for (final z in oldZones) v2.ZoneTimelineData(at: z.at, zoneId: z.zoneId),
    ];

    await verifier.testWithDataIntegrity(
      oldVersion: 1,
      newVersion: 2,
      createOld: v1.DatabaseAtV1.new,
      createNew: v2.DatabaseAtV2.new,
      openTestedDatabase: AppDatabase.new,
      createItems: insertV1,
      validateItems: (newDb) async {
        expect(await newDb.select(newDb.reels).get(), expectedReels);
        expect(await newDb.select(newDb.clips).get(), expectedClips);
        expect(await newDb.select(newDb.clipReels).get(), expectedLinks);
        expect(await newDb.select(newDb.inbox).get(), expectedInbox);
        expect(
          await newDb.select(newDb.reelReferences).get(),
          expectedReferences,
        );
        expect(await newDb.select(newDb.vnSessions).get(), expectedSessions);
        expect(await newDb.select(newDb.vnCopies).get(), expectedCopies);
        expect(await newDb.select(newDb.sentClips).get(), isEmpty);
        expect(await newDb.select(newDb.settings).get(), expectedSettings);
        expect(await newDb.select(newDb.zoneTimeline).get(), expectedZones);
      },
    );
  });

  test('after the upgrade, foreign keys are on and deleting a reel still '
      'cascades its session, copies and sent rows', () async {
    final schema = await phoneAtV1();
    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);

    final fk = await db.customSelect('PRAGMA foreign_keys').getSingle();
    expect(fk.read<int>('foreign_keys'), 1);
    await db
        .into(db.sentClips)
        .insert(
          SentClipsCompanion.insert(
            reelId: 3,
            clipId: 10,
            sentAt: DateTime.utc(2026, 11, 12),
          ),
        );
    await db
        .into(db.sentClips)
        .insert(
          SentClipsCompanion.insert(
            reelId: 7,
            clipId: 10,
            sentAt: DateTime.utc(2026, 11, 12),
          ),
        );
    // A sent row needs its session: the foreign key holds.
    await expectLater(
      db
          .into(db.sentClips)
          .insert(
            SentClipsCompanion.insert(
              reelId: 99,
              clipId: 10,
              sentAt: DateTime.utc(2026, 11, 12),
            ),
          ),
      throwsA(anything),
    );

    await (db.delete(db.reels)..where((r) => r.id.equals(3))).go();

    expect(
      [for (final s in await db.select(db.editSessions).get()) s.reelId],
      [7],
    );
    expect(
      {for (final c in await db.select(db.editCopies).get()) c.reelId},
      {7},
    );
    expect(
      [for (final s in await db.select(db.sentClips).get()) s.reelId],
      [7],
    );
    expect(schema.rawDatabase.userVersion, 3);
  });

  test('a step that fails half way leaves the v1 file exactly as it was, and '
      'the next open migrates it', () async {
    final schema = await phoneAtV1();
    // The copy-time UPDATE fails after both columns were added.
    schema.rawDatabase.execute(
      'CREATE TRIGGER p8_task3_fail BEFORE UPDATE ON vn_copies '
      "BEGIN SELECT RAISE(ABORT, 'injected'); END",
    );
    List<String> columns(String table) => [
      for (final row in schema.rawDatabase.select('PRAGMA table_info($table)'))
        row['name'] as String,
    ];
    final sessionColumns = columns('vn_sessions');
    final copyColumns = columns('vn_copies');

    final failing = AppDatabase(schema.newConnection());
    await expectLater(
      failing.customSelect('SELECT 1').get(),
      throwsA(anything),
    );
    await failing.close();

    expect(schema.rawDatabase.userVersion, 1);
    expect(columns('vn_sessions'), sessionColumns);
    expect(columns('vn_copies'), copyColumns);
    expect(
      schema.rawDatabase.select(
        "SELECT name FROM sqlite_master WHERE name LIKE 'sent_clips%'",
      ),
      isEmpty,
    );

    schema.rawDatabase.execute('DROP TRIGGER p8_task3_fail');
    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await db.validateDatabaseSchema(
      options: const ValidationOptions(validateDropped: true),
    );
    final copies = await db.select(db.editCopies).get();
    expect(copies, hasLength(3));
    expect(
      {for (final c in copies) c.copiedAt.millisecondsSinceEpoch},
      {_t, _t2},
    );
  });

  test('a phone killed after the step but before Drift writes the version '
      'opens normally next time', () async {
    final schema = await phoneAtV1();

    final dying = AppDatabase(
      schema.newConnection().interceptWith(_DieBeforeVersionWrite()),
    );
    await expectLater(dying.customSelect('SELECT 1').get(), throwsStateError);
    await dying.close();

    // Drift's runMigrationSteps wrote the version after each step, inside the
    // steps' transaction, so the next open does not run them again on the v3
    // tables.
    expect(schema.rawDatabase.userVersion, 3);
    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    final before = await everyRow(db);
    await db.validateDatabaseSchema(
      options: const ValidationOptions(validateDropped: true),
    );
    expect(await db.select(db.editSessions).get(), hasLength(2));
    expect(await everyRow(db), before);
  });

  group('onCreate finds the file already has a version (M3, D-164)', () {
    test('a version above the schema is refused with the D-54 error and the '
        'file is left as it was', () async {
      final schema = await verifier.schemaAt(3);
      schema.rawDatabase.execute('PRAGMA user_version = 4');
      final tables = [
        for (final row in schema.rawDatabase.select(
          "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name",
        ))
          row['name'] as String,
      ];

      final db = AppDatabase(
        schema.newConnection().interceptWith(_PretendNew()),
      );
      await expectLater(
        db.customSelect('SELECT 1').get(),
        throwsA(
          isA<UnsupportedError>().having(
            (e) => e.message,
            'message',
            'Cannot open a version 4 database with schema version 3',
          ),
        ),
      );
      await db.close();

      expect(schema.rawDatabase.userVersion, 4, reason: 'not stamped back');
      expect([
        for (final row in schema.rawDatabase.select(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          'ORDER BY name',
        ))
          row['name'] as String,
      ], tables);
    });

    test('a version below the schema is upgraded from that version, with the '
        'data kept, as onUpgrade would', () async {
      final viaCreate = await phoneAtV1();
      final viaUpgrade = await phoneAtV1();

      final db = AppDatabase(
        viaCreate.newConnection().interceptWith(_PretendNew()),
      );
      addTearDown(db.close);
      final expected = AppDatabase(viaUpgrade.newConnection());
      addTearDown(expected.close);

      await db.validateDatabaseSchema(
        options: const ValidationOptions(validateDropped: true),
      );
      expect(viaCreate.rawDatabase.userVersion, 3);
      expect(await everyRow(db), await everyRow(expected));
      expect(await db.select(db.editSessions).get(), hasLength(2));
      expect(await db.select(db.sentClips).get(), isEmpty);
    });

    test('a step that fails on that path rolls the file back to the version it '
        'had, and the next open migrates it', () async {
      final schema = await phoneAtV1();
      schema.rawDatabase.execute(
        'CREATE TRIGGER m3_fail BEFORE UPDATE ON vn_copies '
        "BEGIN SELECT RAISE(ABORT, 'injected'); END",
      );
      final failing = AppDatabase(
        schema.newConnection().interceptWith(_PretendNew()),
      );
      await expectLater(
        failing.customSelect('SELECT 1').get(),
        throwsA(anything),
      );
      await failing.close();

      expect(schema.rawDatabase.userVersion, 1);
      expect(
        schema.rawDatabase.select(
          "SELECT name FROM sqlite_master WHERE name LIKE 'sent_clips%'",
        ),
        isEmpty,
      );

      schema.rawDatabase.execute('DROP TRIGGER m3_fail');
      final db = AppDatabase(schema.newConnection());
      addTearDown(db.close);
      await db.validateDatabaseSchema(
        options: const ValidationOptions(validateDropped: true),
      );
      expect(await db.select(db.editCopies).get(), hasLength(3));
    });

    test('the same version as the schema changes nothing', () async {
      final schema = await verifier.schemaAt(3);
      final before = [
        for (final row in schema.rawDatabase.select(
          "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name",
        ))
          row['name'] as String,
      ];

      final db = AppDatabase(
        schema.newConnection().interceptWith(_PretendNew()),
      );
      addTearDown(db.close);
      await db.validateDatabaseSchema(
        options: const ValidationOptions(validateDropped: true),
      );

      expect(schema.rawDatabase.userVersion, 3);
      expect([
        for (final row in schema.rawDatabase.select(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          'ORDER BY name',
        ))
          row['name'] as String,
      ], before);
    });
  });

  test('a v1 copy row whose session is gone (foreign keys were off) does not '
      'stop the upgrade: it keeps copied_at 0', () async {
    final schema = await phoneAtV1();
    schema.rawDatabase
      ..execute('PRAGMA foreign_keys = OFF')
      ..execute(
        'INSERT INTO vn_copies '
        '(reel_id, clip_id, copy_media_store_id, file_name, size_bytes) '
        "VALUES (55, 1, 2, 'x.mp4', 3)",
      );

    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    final orphan = await (db.select(
      db.editCopies,
    )..where((c) => c.reelId.equals(55))).getSingle();

    expect(orphan.copiedAt.millisecondsSinceEpoch, 0);
    expect(await db.select(db.editCopies).get(), hasLength(4));
  });
  test(
    'a new file gets its version inside the transaction that made the '
    'schema, so a second engine never sees tables without it (D-164)',
    () async {
      final dir = Directory.systemTemp.createTempSync('taketray_new_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/taketray.sqlite');

      final dying = AppDatabase(
        NativeDatabase(file).interceptWith(_DieBeforeVersionWrite()),
      );
      await expectLater(dying.customSelect('SELECT 1').get(), throwsStateError);
      await dying.close();

      // Drift never wrote the version (the open "died" first): only onCreate
      // can have, with the tables.
      final raw = NativeDatabase(file, enableMigrations: false);
      await raw.ensureOpen(_NoMigrations());
      final rows = await raw.runSelect('PRAGMA user_version', []);
      await raw.close();
      expect(rows.single['user_version'], 3);
    },
  );

  // A phone at v2 (Phase 8 to 12): a VN session with copies, a CapCut
  // session with sent clips and an add-later copy, and a reel with none.
  final v2Reels = [
    v2.ReelsData(
      id: 3,
      name: 'Goa 🌴',
      description: 'Beach week',
      status: 'collecting',
      createdAt: _t - 48 * _hour,
      updatedAt: _t - _hour,
    ),
    v2.ReelsData(
      id: 7,
      name: 'Lisbon',
      status: 'ready',
      createdAt: _t - 24 * _hour,
      updatedAt: _t2,
    ),
    v2.ReelsData(
      id: 9,
      name: 'Paris',
      status: 'collecting',
      createdAt: _t2,
      updatedAt: _t2,
    ),
  ];
  final v2Clips = [
    for (final c in oldClips)
      v2.ClipsData(
        id: c.id,
        source: c.source,
        mediaStoreId: c.mediaStoreId,
        volumeName: c.volumeName,
        pickerUri: c.pickerUri,
        sizeBytes: c.sizeBytes,
        durationMs: c.durationMs,
        dateTakenUtc: c.dateTakenUtc,
        displayName: c.displayName,
        width: c.width,
        height: c.height,
        mimeType: c.mimeType,
        timeZoneId: c.timeZoneId,
        generationAdded: c.generationAdded,
        firstSeenAt: c.firstSeenAt,
        missing: c.missing,
        lastVerifiedAt: c.lastVerifiedAt,
      ),
  ];
  final v2Links = [
    v2.ClipReelsData(clipId: 10, reelId: 3, addedAt: _t - 48 * _hour),
    v2.ClipReelsData(clipId: 10, reelId: 7, addedAt: _t - 20 * _hour),
    v2.ClipReelsData(clipId: 11, reelId: 7, addedAt: _t - 20 * _hour),
    v2.ClipReelsData(clipId: 12, reelId: 9, addedAt: _t2),
  ];
  final v2Sessions = [
    v2.VnSessionsData(
      reelId: 3,
      editor: 'vn',
      folderName: 'Goa',
      createdAt: _t,
    ),
    v2.VnSessionsData(
      reelId: 7,
      editor: 'capcut',
      folderName: 'Lisbon (2)',
      createdAt: _t2,
    ),
  ];
  final v2Copies = [
    v2.VnCopiesData(
      reelId: 3,
      clipId: 10,
      copyMediaStoreId: 1000000500,
      fileName: '2026-10-24_13-00-15.mp4',
      sizeBytes: 3000000000,
      copiedAt: _t + _hour,
    ),
    // Clip 9 was removed from its last reel and deleted; the copy stays.
    v2.VnCopiesData(
      reelId: 3,
      clipId: 9,
      copyMediaStoreId: 1000000501,
      fileName: '2026-10-24_13-00-15_2.mp4',
      sizeBytes: 5000,
      copiedAt: _t + _hour,
    ),
    // CapCut's add-later copy (D-129).
    v2.VnCopiesData(
      reelId: 7,
      clipId: 11,
      copyMediaStoreId: 1000000502,
      fileName: '2026-10-25_03-30-15.mov',
      sizeBytes: 8123456,
      copiedAt: _t2 + _hour,
    ),
  ];
  final v2Sent = [
    v2.SentClipsData(reelId: 7, clipId: 10, sentAt: _t2),
    // A sent clip that was deleted since (no foreign key, D-120).
    v2.SentClipsData(reelId: 7, clipId: 44, sentAt: _t2),
  ];
  final v2Settings = [
    for (final s in oldSettings) v2.SettingsData(key: s.key, value: s.value),
    // A copy job's plan saved before the update: it has no root.
    const v2.SettingsData(
      key: 'copyJobPlan',
      value:
          '{"jobId":"3-1","reelId":3,"editor":"vn","folderName":"Goa",'
          '"startedSession":false,"items":[]}',
    ),
  ];
  final v2Zones = [
    for (final z in oldZones) v2.ZoneTimelineData(at: z.at, zoneId: z.zoneId),
  ];
  final v2Inbox = [
    for (final i in oldInbox)
      v2.InboxData(clipId: i.clipId, state: i.state, addedAt: i.addedAt),
  ];
  final v2References = [
    for (final r in oldReferences)
      v2.ReelReferencesData(
        id: r.id,
        reelId: r.reelId,
        url: r.url,
        source: r.source,
        label: r.label,
        createdAt: r.createdAt,
      ),
  ];

  void insertV2(Batch batch, v2.DatabaseAtV2 oldDb) {
    batch
      ..insertAll(oldDb.reels, v2Reels)
      ..insertAll(oldDb.clips, v2Clips)
      ..insertAll(oldDb.clipReels, v2Links)
      ..insertAll(oldDb.inbox, v2Inbox)
      ..insertAll(oldDb.reelReferences, v2References)
      ..insertAll(oldDb.vnSessions, v2Sessions)
      ..insertAll(oldDb.vnCopies, v2Copies)
      ..insertAll(oldDb.sentClips, v2Sent)
      ..insertAll(oldDb.settings, v2Settings)
      ..insertAll(oldDb.zoneTimeline, v2Zones);
  }

  /// Fills a v2 database the way a phone left it.
  Future<InitializedSchema> phoneAtV2() async {
    final schema = await verifier.schemaAt(2);
    final oldDb = v2.DatabaseAtV2(schema.newConnection());
    await oldDb.batch((b) => insertV2(b, oldDb));
    await oldDb.close();
    return schema;
  }

  test('migration from v2 to v3 keeps every row; every session is in '
      'Movies', () async {
    await verifier.testWithDataIntegrity(
      oldVersion: 2,
      newVersion: 3,
      createOld: v2.DatabaseAtV2.new,
      createNew: v3.DatabaseAtV3.new,
      openTestedDatabase: AppDatabase.new,
      createItems: insertV2,
      validateItems: (newDb) async {
        expect(await newDb.select(newDb.reels).get(), [
          for (final r in v2Reels)
            v3.ReelsData(
              id: r.id,
              name: r.name,
              description: r.description,
              status: r.status,
              createdAt: r.createdAt,
              updatedAt: r.updatedAt,
            ),
        ]);
        expect(await newDb.select(newDb.clips).get(), [
          for (final c in v2Clips)
            v3.ClipsData(
              id: c.id,
              source: c.source,
              mediaStoreId: c.mediaStoreId,
              volumeName: c.volumeName,
              pickerUri: c.pickerUri,
              sizeBytes: c.sizeBytes,
              durationMs: c.durationMs,
              dateTakenUtc: c.dateTakenUtc,
              displayName: c.displayName,
              width: c.width,
              height: c.height,
              mimeType: c.mimeType,
              timeZoneId: c.timeZoneId,
              generationAdded: c.generationAdded,
              firstSeenAt: c.firstSeenAt,
              missing: c.missing,
              lastVerifiedAt: c.lastVerifiedAt,
            ),
        ]);
        expect(await newDb.select(newDb.clipReels).get(), [
          for (final l in v2Links)
            v3.ClipReelsData(
              clipId: l.clipId,
              reelId: l.reelId,
              addedAt: l.addedAt,
            ),
        ]);
        expect(await newDb.select(newDb.inbox).get(), [
          for (final i in v2Inbox)
            v3.InboxData(clipId: i.clipId, state: i.state, addedAt: i.addedAt),
        ]);
        expect(await newDb.select(newDb.reelReferences).get(), [
          for (final r in v2References)
            v3.ReelReferencesData(
              id: r.id,
              reelId: r.reelId,
              url: r.url,
              source: r.source,
              label: r.label,
              createdAt: r.createdAt,
            ),
        ]);
        // Every session before Phase 13 copied under Movies (D-204).
        expect(await newDb.select(newDb.vnSessions).get(), [
          for (final s in v2Sessions)
            v3.VnSessionsData(
              reelId: s.reelId,
              editor: s.editor,
              folderName: s.folderName,
              createdAt: s.createdAt,
              copyRoot: 'movies',
            ),
        ]);
        expect(await newDb.select(newDb.vnCopies).get(), [
          for (final c in v2Copies)
            v3.VnCopiesData(
              reelId: c.reelId,
              clipId: c.clipId,
              copyMediaStoreId: c.copyMediaStoreId,
              fileName: c.fileName,
              sizeBytes: c.sizeBytes,
              copiedAt: c.copiedAt,
            ),
        ]);
        expect(await newDb.select(newDb.sentClips).get(), [
          for (final s in v2Sent)
            v3.SentClipsData(
              reelId: s.reelId,
              clipId: s.clipId,
              sentAt: s.sentAt,
            ),
        ]);
        expect(await newDb.select(newDb.settings).get(), [
          for (final s in v2Settings)
            v3.SettingsData(key: s.key, value: s.value),
        ]);
        expect(await newDb.select(newDb.zoneTimeline).get(), [
          for (final z in v2Zones)
            v3.ZoneTimelineData(at: z.at, zoneId: z.zoneId),
        ]);
      },
    );
  });

  test('after the v3 upgrade the app reads every session in Movies, and a '
      'new session can be stored in Pictures', () async {
    final schema = await phoneAtV2();
    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);

    final sessions = await db.select(db.editSessions).get();
    expect(
      {for (final s in sessions) s.reelId: s.copyRoot},
      {3: CopyRoot.movies, 7: CopyRoot.movies},
    );
    await db
        .into(db.editSessions)
        .insert(
          EditSessionsCompanion.insert(
            reelId: const Value(9),
            folderName: 'Paris',
            createdAt: DateTime.utc(2026, 11, 29),
            copyRoot: const Value(CopyRoot.pictures),
          ),
        );
    final raw = schema.rawDatabase.select(
      'SELECT copy_root FROM vn_sessions WHERE reel_id = 9',
    );
    expect(raw.single['copy_root'], 'pictures');
    expect(schema.rawDatabase.userVersion, 3);
  });

  test('a v3 step that fails half way leaves the v2 file as it was, and the '
      'next open migrates it', () async {
    final schema = await phoneAtV2();
    List<String> columns(String table) => [
      for (final row in schema.rawDatabase.select('PRAGMA table_info($table)'))
        row['name'] as String,
    ];
    final sessionColumns = columns('vn_sessions');
    String rows(String table) =>
        '${schema.rawDatabase.select('SELECT * FROM $table ORDER BY 1, 2')}';
    final sessionRows = rows('vn_sessions');
    final copyRows = rows('vn_copies');

    final failing = AppDatabase(
      schema.newConnection().interceptWith(_FailV3()),
    );
    await expectLater(
      failing.customSelect('SELECT 1').get(),
      throwsA(anything),
    );
    await failing.close();

    expect(schema.rawDatabase.userVersion, 2);
    expect(columns('vn_sessions'), sessionColumns);
    expect(columns('vn_sessions'), isNot(contains('copy_root')));
    expect(rows('vn_sessions'), sessionRows);
    expect(rows('vn_copies'), copyRows);

    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await db.validateDatabaseSchema(
      options: const ValidationOptions(validateDropped: true),
    );
    expect(schema.rawDatabase.userVersion, 3);
    expect(await db.select(db.editSessions).get(), hasLength(2));
  });
}
