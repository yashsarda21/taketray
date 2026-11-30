import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:logging/logging.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:taketray/core/clock.dart';
import 'package:taketray/data/database/app_database.dart';
import 'package:taketray/data/database/connection.dart';
import 'package:taketray/data/database/converters.dart';
import 'package:taketray/data/repositories/undo_writer.dart'
    show editCopyFromRow, editSessionFromRow;
import 'package:taketray/domain/models/copy_root.dart';
import 'package:taketray/domain/models/edit_copy.dart';
import 'package:taketray/domain/models/edit_session.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/domain/rules/folder_names.dart';
import 'package:taketray/domain/rules/text_limits.dart';

part 'edit_sessions_repository.g.dart';

// Never log a folder name or file name (D-10): ids and counts only.
final Logger _log = Logger('editSessions');

/// Remembers which reels are being edited, in which editor, which folder
/// their copies go into, which files were copied there and which clips were
/// sent (D-120).
///
/// This only keeps the records. The files are the copy engine's and
/// `EditSessionService`'s job: the record is what lets a copy be found again,
/// so the caller deletes the files first and then calls [endSession] (or
/// [removeCopies]).
class EditSessionsRepository {
  new(this._db, this._clock);

  final AppDatabase _db;
  final Clock _clock;

  /// Starts reel [reelId]'s editing session in [editor], in a folder named
  /// after [baseFolderName] under [root], and returns it.
  ///
  /// [root] is Movies when not given, as for every session before Phase 13;
  /// `EditSessionService` gives every new session `newCopyRoot` (D-204).
  ///
  /// The name is trimmed, and made unique with `uniqueFolderName` against the
  /// folders of every other session (whatever its editor and root) and
  /// [alsoTaken] (the folders already in `Movies/TakeTray/` and
  /// `Pictures/TakeTray/`, R13-6): "Goa", then "Goa (2)", ignoring case. A
  /// blank [baseFolderName] throws [ArgumentError]. Throws [StateError],
  /// saving nothing, when there is no reel [reelId] or it
  /// already has a session.
  Future<EditSession> startSession(
    int reelId,
    EditorApp editor,
    String baseFolderName, {
    CopyRoot root = CopyRoot.movies,
    Iterable<String> alsoTaken = const [],
  }) async {
    final base = normalizeName(baseFolderName);
    if (base.isEmpty) {
      throw ArgumentError.value(
        baseFolderName,
        'baseFolderName',
        'must not be blank',
      );
    }
    final session = await _db.transaction(() async {
      final reel = await (_db.select(
        _db.reels,
      )..where((r) => r.id.equals(reelId))).getSingleOrNull();
      if (reel == null) throw StateError('No reel with id $reelId');
      if (await _sessionRow(reelId) != null) {
        throw StateError('Reel $reelId already has an editing session');
      }
      final taken = {
        for (final s in await _db.select(_db.editSessions).get()) s.folderName,
        ...alsoTaken,
      };
      final row = await _db
          .into(_db.editSessions)
          .insertReturning(
            EditSessionsCompanion.insert(
              reelId: Value(reelId),
              editor: Value(editor),
              folderName: uniqueFolderName(base, taken),
              createdAt: _clock.storedNow(),
              copyRoot: Value(root),
            ),
          );
      return editSessionFromRow(row);
    });
    _log.info(
      'Started the ${editor.name} session of reel $reelId in ${root.name}',
    );
    return session;
  }

  /// The editing session of reel [reelId], or null when it has none.
  Future<EditSession?> sessionOf(int reelId) async {
    final row = await _sessionRow(reelId);
    return row == null ? null : editSessionFromRow(row);
  }

  /// Reel [reelId]'s session with its copies and sent clips, read once (one
  /// transaction); null without a session. What [watchEditState] gives, for a
  /// caller that must not hold a stream (`EditSessionService`).
  Future<EditState?> editState(int reelId) => _editState(reelId);

  /// Reel [reelId]'s session with its copies and sent clips, now and again
  /// after every change to them; null while the reel has no session.
  ///
  /// A change to another reel's rows re-reads, but emits only when this
  /// reel's state changed.
  Stream<EditState?> watchEditState(int reelId) => _db
      .customSelect(
        'SELECT 1',
        readsFrom: {_db.editSessions, _db.editCopies, _db.sentClips},
      )
      .watch()
      .asyncMap((_) => _editState(reelId))
      .distinct();

  /// The editor of every reel that has a session (reel id to editor), for
  /// the reel cards, again after every change to that map (a change to a
  /// session row that leaves the map as it was emits nothing).
  Stream<Map<int, EditorApp>> watchEditors() => _db
      .select(_db.editSessions)
      .watch()
      .map((rows) => {for (final row in rows) row.reelId: row.editor})
      .distinct(mapEquals);

  /// Every editing session with its reel's current name and its recorded
  /// copies (how many, their bytes, the newest copy time), newest session
  /// first (ties: highest reel id first), for the storage screen and the
  /// copies reminder. One SQL statement per emission; again after every
  /// change to sessions, copies or reels.
  Stream<List<EditSessionSummary>> watchSummaries() =>
      _summariesQuery().watch().map(_toSummaries);

  /// The same list as [watchSummaries], once (no stream to cancel): what the
  /// background copy reads for the copies reminder (D-124).
  Future<List<EditSessionSummary>> summaries() async =>
      _toSummaries(await _summariesQuery().get());

  Selectable<QueryRow> _summariesQuery() => _db.customSelect(
    '''
        SELECT s.*, r.name AS reel_name,
               COUNT(c.clip_id) AS copy_count,
               COALESCE(SUM(c.size_bytes), 0) AS copy_bytes,
               MAX(c.copied_at) AS last_copied_at
          FROM vn_sessions s
          JOIN reels r ON r.id = s.reel_id
          LEFT JOIN vn_copies c ON c.reel_id = s.reel_id
         GROUP BY s.reel_id
         ORDER BY s.created_at DESC, s.reel_id DESC
        ''',
    readsFrom: {_db.editSessions, _db.editCopies, _db.reels},
  );

  List<EditSessionSummary> _toSummaries(List<QueryRow> rows) => [
    for (final row in rows) _toSummary(_db.editSessions.map(row.data), row),
  ];

  /// Records that [clipIds] were sent to reel [reelId]'s editor, now, and
  /// returns the ids this call **added**.
  ///
  /// A clip already recorded keeps its first time and is not in the result,
  /// so a caller whose share then fails can hand the result to [removeSent]
  /// and take back exactly what it added. Ids need not be clips that still
  /// exist (D-54). Throws [StateError], saving nothing, when the reel has no
  /// session (also for an empty list).
  Future<Set<int>> recordSent(int reelId, Iterable<int> clipIds) async {
    final ids = clipIds.toSet();
    final added = await _db.transaction(() async {
      if (await _sessionRow(reelId) == null) {
        throw StateError('Reel $reelId has no editing session');
      }
      final already = {
        for (final row in await (_db.select(
          _db.sentClips,
        )..where((s) => s.reelId.equals(reelId) & s.clipId.isIn(ids))).get())
          row.clipId,
      };
      final missing = ids.difference(already);
      final now = _clock.storedNow();
      for (final clipId in missing) {
        await _db
            .into(_db.sentClips)
            .insert(
              SentClipsCompanion.insert(
                reelId: reelId,
                clipId: clipId,
                sentAt: now,
              ),
            );
      }
      return missing;
    });
    _log.info(
      'Recorded ${added.length} new of ${ids.length} sent clips for '
      'reel $reelId',
    );
    return added;
  }

  /// Forgets that [clipIds] were sent to reel [reelId]'s editor: takes back
  /// what a failed share added (the ids [recordSent] returned), and nothing
  /// else. Unknown ids, an empty list, an unknown reel, a reel with no
  /// session and other reels' rows do nothing.
  Future<void> removeSent(int reelId, Iterable<int> clipIds) async {
    final ids = clipIds.toSet();
    if (ids.isEmpty) return;
    final removed = await (_db.delete(
      _db.sentClips,
    )..where((s) => s.reelId.equals(reelId) & s.clipId.isIn(ids))).go();
    _log.info('Removed $removed of ${ids.length} sent clips of reel $reelId');
  }

  /// Records [copies], all or none, in one transaction.
  ///
  /// A copy equal to one already recorded (same reel, clip and
  /// `copyMediaStoreId`) is skipped, so recording a copy twice (a restart
  /// reading the folder back) is safe and keeps the first row. Throws
  /// [StateError], saving none of [copies], when a copy's reel has no
  /// session, its reel and clip already have a copy with another id, or its
  /// reel already has that copy id under another clip, in the stored rows or
  /// earlier in [copies] (two rows for one file: removing one would orphan
  /// the other). A copy's clip need not still exist (D-54).
  Future<void> recordCopies(List<EditCopy> copies) async {
    if (copies.isEmpty) return;
    var added = 0;
    await _db.transaction(() async {
      for (final reelId in {for (final copy in copies) copy.reelId}) {
        if (await _sessionRow(reelId) == null) {
          throw StateError('Reel $reelId has no editing session');
        }
      }
      for (final copy in copies) {
        final existing =
            await (_db.select(_db.editCopies)..where(
                  (c) =>
                      c.reelId.equals(copy.reelId) &
                      c.clipId.equals(copy.clipId),
                ))
                .getSingleOrNull();
        if (existing != null) {
          if (existing.copyMediaStoreId == copy.copyMediaStoreId) continue;
          throw StateError(
            'Reel ${copy.reelId} already has another copy of clip '
            '${copy.clipId}',
          );
        }
        final sameFile =
            await (_db.select(_db.editCopies)..where(
                  (c) =>
                      c.reelId.equals(copy.reelId) &
                      c.copyMediaStoreId.equals(copy.copyMediaStoreId),
                ))
                .get();
        if (sameFile.isNotEmpty) {
          throw StateError(
            'Reel ${copy.reelId} already has copy ${copy.copyMediaStoreId} '
            'for clip ${sameFile.first.clipId}, not clip ${copy.clipId}',
          );
        }
        await _db
            .into(_db.editCopies)
            .insert(
              EditCopiesCompanion.insert(
                reelId: copy.reelId,
                clipId: copy.clipId,
                copyMediaStoreId: copy.copyMediaStoreId,
                fileName: copy.fileName,
                sizeBytes: copy.sizeBytes,
                copiedAt: Value(copy.copiedAt),
              ),
            );
        added++;
      }
    });
    _log.info('Recorded $added new of ${copies.length} copies');
  }

  /// Forgets the copies of reel [reelId] whose MediaStore ids are in
  /// [copyMediaStoreIds] (the caller deleted the files, or found them gone).
  /// Unknown ids, and other reels' rows, are left alone; sent rows stay.
  Future<void> removeCopies(int reelId, Iterable<int> copyMediaStoreIds) async {
    final ids = copyMediaStoreIds.toSet();
    if (ids.isEmpty) return;
    final removed =
        await (_db.delete(_db.editCopies)..where(
              (c) => c.reelId.equals(reelId) & c.copyMediaStoreId.isIn(ids),
            ))
            .go();
    _log.info('Removed $removed of ${ids.length} copies of reel $reelId');
  }

  /// The copies recorded for reel [reelId], by file name (which starts with
  /// the shooting time), ties by clip id.
  Future<List<EditCopy>> copiesOf(int reelId) async {
    final rows =
        await (_db.select(_db.editCopies)
              ..where((c) => c.reelId.equals(reelId))
              ..orderBy([
                (c) => OrderingTerm.asc(c.fileName),
                (c) => OrderingTerm.asc(c.clipId),
              ]))
            .get();
    return [for (final row in rows) editCopyFromRow(row)];
  }

  /// The pairs of [nameAndSize] (a file name and its size in bytes) that are a
  /// copy recorded in any reel's session: the same name and the same size.
  /// Add photos uses it to refuse a copy of its own that Android's picker
  /// shows (Phase 13 final review I-1, D-210).
  ///
  /// The names are compared exactly (copy names are plain
  /// `yyyy-MM-dd_HH-mm-ss[_n].ext` ones, which MediaStore keeps as written).
  /// A copy forgotten by Done editing, or by a reel's delete, no longer
  /// matches. Nothing is logged, because the pairs are file names (D-10).
  Future<Set<(String, int)>> copiesMatching(
    Iterable<(String, int)> nameAndSize,
  ) async {
    final wanted = nameAndSize.toSet();
    if (wanted.isEmpty) return const {};
    final rows =
        await (_db.select(_db.editCopies)..where(
              (c) => c.fileName.isIn({for (final (name, _) in wanted) name}),
            ))
            .get();
    return {
      for (final row in rows)
        if (wanted.contains((row.fileName, row.sizeBytes)))
          (row.fileName, row.sizeBytes),
    };
  }

  /// Ends reel [reelId]'s session ("Done editing"): deletes the session and,
  /// with it (`ON DELETE CASCADE`), its copy and sent rows. An unknown reel
  /// or a reel with no session does nothing.
  ///
  /// The caller deletes the copy files first: afterwards nothing records
  /// which files were copied.
  Future<void> endSession(int reelId) async {
    final removed = await (_db.delete(
      _db.editSessions,
    )..where((s) => s.reelId.equals(reelId))).go();
    _log.info('Ended the editing session of reel $reelId ($removed removed)');
  }

  Future<EditState?> _editState(int reelId) => _db.transaction(() async {
    final row = await _sessionRow(reelId);
    if (row == null) return null;
    final sent = await (_db.select(
      _db.sentClips,
    )..where((s) => s.reelId.equals(reelId))).get();
    return EditState(
      session: editSessionFromRow(row),
      copies: await copiesOf(reelId),
      sentIds: {for (final s in sent) s.clipId},
    );
  });

  EditSessionSummary _toSummary(EditSessionRow session, QueryRow row) {
    final last = row.read<int?>('last_copied_at');
    return EditSessionSummary(
      reelId: session.reelId,
      reelName: row.read<String>('reel_name'),
      editor: session.editor,
      folderName: session.folderName,
      createdAt: session.createdAt,
      copyCount: row.read<int>('copy_count'),
      copyBytes: row.read<int>('copy_bytes'),
      lastCopiedAt: last == null
          ? null
          : const UtcMillisConverter().fromSql(last),
      root: session.copyRoot,
    );
  }

  Future<EditSessionRow?> _sessionRow(int reelId) => (_db.select(
    _db.editSessions,
  )..where((s) => s.reelId.equals(reelId))).getSingleOrNull();
}

@Riverpod(keepAlive: true)
EditSessionsRepository editSessionsRepository(Ref ref) =>
    EditSessionsRepository(
      ref.watch(appDatabaseProvider),
      ref.watch(clockProvider),
    );
