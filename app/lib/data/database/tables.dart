import 'package:drift/drift.dart';
import 'package:taketray/data/database/converters.dart';
import 'package:taketray/domain/models/copy_root.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/domain/models/enums.dart';

// The schema, version 3 (spec §8.1, D-54, D-120, D-204). Changing anything here
// changes the tables on users' phones: bump `AppDatabase.schemaVersion`, write
// the migration step and run `dart run drift_dev make-migrations` (docs/flow.md,
// "Database open and migrations").
//
// Rules for every table:
// - Times are UTC milliseconds in int columns, through UtcMillisConverter.
// - Enums are stored by name (`textEnum`), so reordering values is safe.
// - Row classes end in `Row`; the domain models (Reel, Clip, …) keep the
//   plain names, and repositories convert between the two.
// - Text limits (a reel name's 40 characters) are counted in characters by
//   the domain rules, not here: SQL cannot count emoji as one character.

/// A reel the user is collecting clips for.
@DataClassName('ReelRow')
class Reels extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get description => text().nullable()();
  TextColumn get status => textEnum<ReelStatus>()();
  IntColumn get createdAt => integer().map(const UtcMillisConverter())();
  IntColumn get updatedAt => integer().map(const UtcMillisConverter())();
}

/// A video TakeTray knows about. It holds facts about the video, never the
/// video itself.
///
/// Its identity is `volumeName` + `mediaStoreId` for a detected clip, or
/// `pickerUri` for a picked one. SQLite treats NULLs as distinct in a unique
/// key, so a picked clip (no MediaStore identity) never collides with
/// another. The `CHECK`s make sure the identity of a clip's source is never
/// half empty, which would let it slip past the unique keys.
@DataClassName('ClipRow')
@TableIndex(name: 'clips_date_taken_utc', columns: {#dateTakenUtc})
class Clips extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get source => textEnum<ClipSource>()();
  IntColumn get mediaStoreId => integer().nullable()();
  TextColumn get volumeName => text().nullable()();
  TextColumn get pickerUri => text().nullable()();
  IntColumn get sizeBytes => integer()();
  IntColumn get durationMs => integer()();
  IntColumn get dateTakenUtc => integer().map(const UtcMillisConverter())();
  TextColumn get displayName => text()();
  IntColumn get width => integer()();
  IntColumn get height => integer()();
  TextColumn get mimeType => text()();

  /// IANA zone where the clip was shot, e.g. `Europe/London` (spec §8.3a).
  TextColumn get timeZoneId => text().nullable()();
  IntColumn get generationAdded => integer().nullable()();
  IntColumn get firstSeenAt => integer().map(const UtcMillisConverter())();
  BoolColumn get missing => boolean().withDefault(const Constant(false))();
  IntColumn get lastVerifiedAt =>
      integer().map(const UtcMillisConverter()).nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {volumeName, mediaStoreId},
    {pickerUri},
  ];

  @override
  List<String> get customConstraints => [
    // drift_dev reads these at build time and accepts only string literals,
    // so the long one is split with adjacent strings instead of `+`.
    // ignore: no_adjacent_strings_in_list
    "CHECK (source <> 'mediaStore' OR "
        '(volume_name IS NOT NULL AND media_store_id IS NOT NULL))',
    "CHECK (source <> 'picker' OR picker_uri IS NOT NULL)",
  ];
}

/// Which clips are in which reels. A clip may be in many reels.
@DataClassName('ClipReelRow')
@TableIndex(name: 'clip_reels_reel_id', columns: {#reelId})
class ClipReels extends Table {
  IntColumn get clipId =>
      integer().references(Clips, #id, onDelete: KeyAction.cascade)();
  IntColumn get reelId =>
      integer().references(Reels, #id, onDelete: KeyAction.cascade)();
  IntColumn get addedAt => integer().map(const UtcMillisConverter())();

  @override
  Set<Column> get primaryKey => {clipId, reelId};
}

/// The To tag list (`pending`) and the Skipped list (`skipped`).
@DataClassName('InboxRow')
class Inbox extends Table {
  IntColumn get clipId =>
      integer().references(Clips, #id, onDelete: KeyAction.cascade)();
  TextColumn get state => textEnum<InboxState>()();
  IntColumn get addedAt => integer().map(const UtcMillisConverter())();

  @override
  Set<Column> get primaryKey => {clipId};
}

/// A saved link (an Instagram reel, a video) for a reel. Not called
/// `references`, which is an SQL keyword.
@DataClassName('ReelReferenceRow')
class ReelReferences extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get reelId =>
      integer().references(Reels, #id, onDelete: KeyAction.cascade)();
  TextColumn get url => text()();
  TextColumn get source => textEnum<ReferenceSource>()();
  TextColumn get label => text().nullable()();
  IntColumn get createdAt => integer().map(const UtcMillisConverter())();

  @override
  List<Set<Column>> get uniqueKeys => [
    {reelId, url},
  ];
}

/// A reel being edited: which editor it went to, and the folder under
/// `<root>/TakeTray/` its copies go into (D-120, D-204).
///
/// The SQL name stays `vn_sessions` from schema v1 (spec §8.1): renaming a
/// table on users' phones would need a table rebuild for no gain.
@DataClassName('EditSessionRow')
class EditSessions extends Table {
  @override
  String get tableName => 'vn_sessions';

  IntColumn get reelId =>
      integer().references(Reels, #id, onDelete: KeyAction.cascade)();

  /// Added in v2; every v1 session was a VN one.
  TextColumn get editor =>
      textEnum<EditorApp>().withDefault(const Constant('vn'))();
  TextColumn get folderName => text()();
  IntColumn get createdAt => integer().map(const UtcMillisConverter())();

  /// Added in v3: the root the session's folder is under, `Movies` or
  /// `Pictures` (D-204). Every session before Phase 13 copied under Movies,
  /// so that is the default; a new session is given `newCopyRoot`.
  TextColumn get copyRoot =>
      textEnum<CopyRoot>().withDefault(const Constant('movies'))();

  @override
  Set<Column> get primaryKey => {reelId};
}

/// One copied file of an editing session: the app's only record of a file it
/// created in `<root>/TakeTray/`, under its session's root (D-204). The SQL
/// name stays `vn_copies` (D-120).
///
/// `clipId` is deliberately not a foreign key: the row must outlive the clip
/// row (a clip removed from its last reel is deleted), so the session can
/// still find and delete the copy. Clip ids are `AUTOINCREMENT`, never
/// reused, so a dangling id cannot point at another clip.
@DataClassName('EditCopyRow')
@TableIndex(name: 'vn_copies_clip_id', columns: {#clipId})
class EditCopies extends Table {
  @override
  String get tableName => 'vn_copies';

  IntColumn get reelId => integer().references(
    EditSessions,
    #reelId,
    onDelete: KeyAction.cascade,
  )();
  IntColumn get clipId => integer()();
  IntColumn get copyMediaStoreId => integer()();
  TextColumn get fileName => text()();
  IntColumn get sizeBytes => integer()();

  /// Added in v2. The migration set it to the session's `created_at`; the
  /// default (0) is only for an insert that leaves it out.
  IntColumn get copiedAt => integer()
      .map(const UtcMillisConverter())
      .withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {reelId, clipId};
}

/// A clip sent to the editor of a reel's editing session (D-120, v2).
///
/// `clipId` is not a foreign key, for the same reason as `vn_copies`
/// (D-54): the editor still has the clip after its row is deleted.
@DataClassName('SentClipRow')
@TableIndex(name: 'sent_clips_clip_id', columns: {#clipId})
class SentClips extends Table {
  IntColumn get reelId => integer().references(
    EditSessions,
    #reelId,
    onDelete: KeyAction.cascade,
  )();
  IntColumn get clipId => integer()();
  IntColumn get sentAt => integer().map(const UtcMillisConverter())();

  @override
  Set<Column> get primaryKey => {reelId, clipId};
}

/// Dart-only settings. Each value is JSON-encoded.
@DataClassName('SettingRow')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// The zone timeline (spec §8.3a): from `at` on, the phone was in `zoneId`.
/// A mirror of the native timeline, filled from phase 3.
@DataClassName('ZoneTimelineRow')
class ZoneTimeline extends Table {
  IntColumn get at => integer().map(const UtcMillisConverter())();
  TextColumn get zoneId => text()();

  @override
  Set<Column> get primaryKey => {at};
}
