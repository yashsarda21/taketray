import 'dart:convert';

import 'package:logging/logging.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:taketray/core/clock.dart';
import 'package:taketray/data/database/app_database.dart';
import 'package:taketray/data/database/connection.dart';
import 'package:taketray/domain/models/copy_job_plan.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/domain/models/media.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/rules/rematch_window.dart';

part 'phone_state_repository.g.dart';

// Counts only. A key's name may be logged, its value never: a MediaStore
// version, a volume's baseline or a time says nothing the log needs (D-10).
final Logger _log = Logger('phoneState');

/// What belongs to this phone, not to the user: whether Shooting mode is on,
/// where each volume stood when it was switched on, whether the app ever had
/// full access to the videos, whether it ever asked for the notification
/// permission, which rebuilt volumes have clips to match again, whether
/// Add videos' folder tip was dismissed, which row of the editor sheet
/// was used last, whether the practice guide was offered, and where the free
/// week and the subscription stand.
///
/// It lives in the `settings` table under nineteen keys, `shootingMode`,
/// `mediaAccessWasFull`, `mediaVolumeVersions`, `notificationsAsked`,
/// `mediaRematchWindows`, `folderTipSeen`, `copyJobPlan` (the running copy
/// job's plan, D-123), the three first-launch flags `onboardingDone`,
/// `introPlayed` and `homeTipSeen` (D-135), `lastExport` (when a backup
/// file was last saved, D-145) and `lastEditor` (the editor sheet's last
/// pick, D-189) and `practiceGuideOffered` (the start card was answered, or
/// the guide was started, D-222), and the six of Phase 15 (D-228):
/// `freeWeekStartedAt` and `latestSeenAt` (the free week's clock, UTC
/// milliseconds), `lastKnownPlan` (the plan Google Play last confirmed, with
/// when), `purchaseEverSeen` (a verified purchase was seen, R15-5) and the
/// once-only flags `freeWeekSheetShown` and `plansAtEndShown`. None is in
/// `SettingsRepository.exportedKeys`, so a backup never holds them. An import
/// keeps them, the six plan keys among them, except `shootingMode` and
/// `copyJobPlan` (D-146): after a restore Shooting mode is off (its
/// baselines belong to the old clips, D-71), and no copy job is saved (an
/// import is refused while one is). The volume versions and re-match windows
/// stay: they belong to the phone's own media library, not to the backup.
///
/// `shootingMode` holds the whole [ShootingState] as one JSON value, so
/// switching on, the start time and the baselines change together or not at
/// all. A missing or unreadable value is [ShootingState.off]; only the key's
/// name is logged.
class PhoneStateRepository {
  new(this._db, this._clock);

  final AppDatabase _db;
  final Clock _clock;

  static const shootingModeKey = 'shootingMode';
  static const mediaAccessWasFullKey = 'mediaAccessWasFull';
  static const volumeVersionsKey = 'mediaVolumeVersions';
  static const notificationsAskedKey = 'notificationsAsked';
  static const rematchWindowsKey = 'mediaRematchWindows';
  static const folderTipSeenKey = 'folderTipSeen';
  static const onboardingDoneKey = 'onboardingDone';
  static const introPlayedKey = 'introPlayed';
  static const homeTipSeenKey = 'homeTipSeen';
  static const practiceGuideOfferedKey = 'practiceGuideOffered';
  static const copyJobPlanKey = 'copyJobPlan';
  static const lastExportKey = 'lastExport';
  static const lastEditorKey = 'lastEditor';
  static const freeWeekStartedAtKey = 'freeWeekStartedAt';
  static const latestSeenAtKey = 'latestSeenAt';
  static const lastKnownPlanKey = 'lastKnownPlan';
  static const purchaseEverSeenKey = 'purchaseEverSeen';
  static const freeWeekSheetShownKey = 'freeWeekSheetShown';
  static const plansAtEndShownKey = 'plansAtEndShown';

  /// The four keys [watchPlan] follows.
  static const List<String> _planKeys = [
    freeWeekStartedAtKey,
    latestSeenAtKey,
    lastKnownPlanKey,
    purchaseEverSeenKey,
  ];

  /// The MediaStore version last seen for each volume, by volume name: the
  /// version the stored clips' numbers belong to (D-72, Ruling V). Kept
  /// whether Shooting mode is on or off; a missing or unreadable value is
  /// empty (only the key's name is logged, never a version).
  Future<Map<String, String>> volumeVersions() async {
    final text = await _rawValue(volumeVersionsKey);
    if (text == null) return const {};
    try {
      final json = jsonDecode(text);
      if (json is Map<String, dynamic> &&
          json.values.every((v) => v is String)) {
        return json.cast<String, String>();
      }
    } on FormatException {
      // Not JSON: fall through to the log line.
    }
    _log.warning('Setting $volumeVersionsKey is corrupt, reading it as none');
    return const {};
  }

  /// Remembers that the stored clips of [volume] now belong to [version].
  /// Other volumes are kept; an unreadable value is replaced.
  Future<void> recordVolumeVersion(String volume, String version) async {
    final changed = await _db.transaction(() async {
      final current = await volumeVersions();
      if (current[volume] == version) return false;
      await _db
          .into(_db.settings)
          .insertOnConflictUpdate(
            SettingsCompanion.insert(
              key: volumeVersionsKey,
              value: jsonEncode({...current, volume: version}),
            ),
          );
      return true;
    });
    if (changed) _log.info('Recorded the version of volume $volume');
  }

  /// Shooting mode now. A missing or corrupt value is [ShootingState.off].
  Future<ShootingState> loadShooting() async =>
      _parseShooting(await _rawValue(shootingModeKey));

  /// Shooting mode now and each time it changes. Writes to other keys, and
  /// writes that change nothing, do not emit.
  Stream<ShootingState> watchShooting() =>
      (_db.select(_db.settings)..where((s) => s.key.equals(shootingModeKey)))
          .watchSingleOrNull()
          .map((row) => _parseShooting(row?.value))
          .distinct();

  /// Switches Shooting mode on: `since` is now, [baselines] are the volumes'
  /// positions (by volume name).
  ///
  /// If Shooting mode is already on, nothing is written and the current state
  /// is returned: the first `since` and the baselines stay, so a second tap
  /// (or a second caller) cannot move the start of the session.
  Future<ShootingState> turnShootingOn(
    Map<String, VolumeBaseline> baselines,
  ) async {
    final (state, started) = await _db.transaction(() async {
      final current = await loadShooting();
      if (current.on) return (current, false);
      final state = ShootingState(
        on: true,
        // Not `storedNow`: this goes into JSON, which keeps the microseconds,
        // so the value read back equals this one.
        since: _clock.now(),
        baselines: Map.unmodifiable(baselines),
      );
      await _putShooting(state);
      return (state, true);
    });
    _log.info(
      started
          ? 'Shooting mode on, ${baselines.length} volumes'
          : 'Shooting mode was already on',
    );
    return state;
  }

  /// Switches Shooting mode off and forgets the baselines, the start time and
  /// the Still shooting? answer.
  Future<void> turnShootingOff() async {
    await _deleteShooting();
    _log.info('Shooting mode off');
  }

  Future<void> _deleteShooting() => (_db.delete(
    _db.settings,
  )..where((s) => s.key.equals(shootingModeKey))).go();

  /// Moves [volume]'s baseline to [next], only if nothing changed since the
  /// caller read the state (compare-and-set, D-71). Returns whether it wrote.
  ///
  /// All of this is checked and written in one transaction, so two scans can
  /// never both pass the checks:
  /// - Shooting mode is on, and its `since` is the one in [expectedSession]
  ///   (a scan that started before an off and on must not write the new
  ///   session's baseline);
  /// - the stored baseline of [volume] equals [expected] (null: none stored);
  /// - when [expected] and [next] have the same version, `next.generation` is
  ///   not below `expected.generation` (a baseline never moves backwards). A
  ///   different version is a resync, whose generations start over, so any
  ///   generation may be written then. So may one under the same version
  ///   when [rebuilt] is true: the scanner resynced the volume because its
  ///   generation went backwards (D-70), and the old numbers mean nothing.
  ///
  /// Other volumes are kept.
  Future<bool> advanceBaseline(
    String volume, {
    required ShootingState expectedSession,
    required VolumeBaseline? expected,
    required VolumeBaseline next,
    bool rebuilt = false,
  }) async {
    final wrote = await _db.transaction(() async {
      final since = expectedSession.since;
      if (!expectedSession.on || since == null) return false;
      final current = await loadShooting();
      final currentSince = current.since;
      if (!current.on ||
          currentSince == null ||
          !currentSince.isAtSameMomentAs(since)) {
        return false;
      }
      if (current.baselines[volume] != expected) return false;
      if (!rebuilt &&
          expected != null &&
          expected.version == next.version &&
          next.generation < expected.generation) {
        return false;
      }
      await _putShooting(
        current.copyWith(baselines: {...current.baselines, volume: next}),
      );
      return true;
    });
    _log.info(wrote ? 'Moved a baseline' : 'Left the baseline: it had changed');
    return wrote;
  }

  /// Remembers that "Still shooting?" was answered with Keep on, only in the
  /// session that started at [since] (compare-and-set, D-106; compared to the
  /// millisecond, [ShootingState.isSession]). Returns whether it wrote:
  /// false when Shooting mode is off, in another session, or already
  /// answered. The baselines and the start time are kept.
  Future<bool> markStillAnswered(DateTime since) async {
    final wrote = await _db.transaction(() async {
      final current = await loadShooting();
      if (!current.isSession(since) || current.stillAnswered) return false;
      await _putShooting(current.copyWith(stillAnswered: true));
      return true;
    });
    _log.info(
      wrote
          ? 'Still shooting? answered: keep on'
          : 'Still shooting? answer not stored: another session, or already '
                'answered',
    );
    return wrote;
  }

  /// Switches Shooting mode off, as [turnShootingOff] does, only if it is on
  /// in the session that started at [since] (compare-and-set, D-106). Returns
  /// whether it did. A session switched off and on again meanwhile is never
  /// ended by an older request.
  Future<bool> endSession(DateTime since) async {
    final ended = await _db.transaction(() async {
      if (!(await loadShooting()).isSession(since)) return false;
      await _deleteShooting();
      return true;
    });
    _log.info(
      ended
          ? 'Shooting mode off (session ended)'
          : 'Session not ended: changed',
    );
    return ended;
  }

  /// Whether TakeTray ever saw full access to the videos on this phone.
  /// Unreadable counts as no.
  Future<bool> accessWasFull() async {
    final text = await _rawValue(mediaAccessWasFullKey);
    if (text == null) return false;
    try {
      final value = jsonDecode(text);
      if (value is bool) return value;
    } on FormatException {
      // Not JSON: fall through to the log line.
    }
    _log.warning('Setting $mediaAccessWasFullKey is corrupt, reading it as no');
    return false;
  }

  /// Remembers that full access was seen. It is never cleared by Shooting
  /// mode going off.
  Future<void> markAccessWasFull() async {
    await _db
        .into(_db.settings)
        .insertOnConflictUpdate(
          SettingsCompanion.insert(
            key: mediaAccessWasFullKey,
            value: jsonEncode(true),
          ),
        );
    _log.info('Marked that access was full');
  }

  /// Whether TakeTray ever asked for the notification permission on this
  /// phone (D-107): it asks once, the first time Shooting mode is turned on.
  /// Unreadable counts as no.
  Future<bool> notificationsAsked() async {
    final text = await _rawValue(notificationsAskedKey);
    if (text == null) return false;
    try {
      final value = jsonDecode(text);
      if (value is bool) return value;
    } on FormatException {
      // Not JSON: fall through to the log line.
    }
    _log.warning('Setting $notificationsAskedKey is corrupt, reading it as no');
    return false;
  }

  /// Remembers that the permission was asked for. It is never cleared by
  /// Shooting mode going off.
  Future<void> markNotificationsAsked() async {
    await _db
        .into(_db.settings)
        .insertOnConflictUpdate(
          SettingsCompanion.insert(
            key: notificationsAskedKey,
            value: jsonEncode(true),
          ),
        );
    _log.info('Marked that notifications were asked for');
  }

  /// Whether the user dismissed Add videos' tip "Keep friends' clips sharp"
  /// with **Got it** on this phone (D-114). Unreadable counts as no.
  Future<bool> folderTipSeen() async {
    final text = await _rawValue(folderTipSeenKey);
    if (text == null) return false;
    try {
      final value = jsonDecode(text);
      if (value is bool) return value;
    } on FormatException {
      // Not JSON: fall through to the log line.
    }
    _log.warning('Setting $folderTipSeenKey is corrupt, reading it as no');
    return false;
  }

  /// Remembers that the tip was dismissed, so it never shows again.
  Future<void> markFolderTipSeen() async {
    await _db
        .into(_db.settings)
        .insertOnConflictUpdate(
          SettingsCompanion.insert(
            key: folderTipSeenKey,
            value: jsonEncode(true),
          ),
        );
    _log.info('Marked the folder tip as seen');
  }

  /// Whether first-launch onboarding was finished on this phone (D-135).
  /// Unreadable counts as no, so the welcome shows again.
  Future<bool> onboardingDone() => _flag(onboardingDoneKey);

  /// Remembers that onboarding was finished.
  Future<void> markOnboardingDone() async {
    await _markFlag(onboardingDoneKey);
    _log.info('Marked onboarding done');
  }

  /// Whether the welcome's intro animation has played on this phone (D-135),
  /// so a later open shows its final frame. Unreadable counts as no.
  Future<bool> introPlayed() => _flag(introPlayedKey);

  /// Remembers that the intro played.
  Future<void> markIntroPlayed() async {
    await _markFlag(introPlayedKey);
    _log.info('Marked the intro played');
  }

  /// Whether Home's first-launch tip was dismissed on this phone (D-135).
  /// Unreadable counts as no.
  Future<bool> homeTipSeen() => _flag(homeTipSeenKey);

  /// Remembers that the Home tip was dismissed.
  Future<void> markHomeTipSeen() async {
    await _markFlag(homeTipSeenKey);
    _log.info('Marked the Home tip seen');
  }

  /// Whether the practice guide was offered on this phone (D-222): the start
  /// card was answered (Start, Skip, a swipe, Back or a tap outside), or the
  /// guide was started from Settings. Unreadable counts as no. Phone state: a
  /// backup never holds it, and an import keeps it.
  Future<bool> practiceGuideOffered() => _flag(practiceGuideOfferedKey);

  /// Remembers that the practice guide was offered.
  Future<void> markPracticeGuideOffered() async {
    await _markFlag(practiceGuideOfferedKey);
    _log.info('Marked the practice guide offered');
  }

  /// The free week's two dates (D-228), read only: when the week started and
  /// the latest time TakeTray has seen. A missing or unreadable date is null
  /// (an unreadable one is logged by key name only, never its value).
  Future<({DateTime? startedAt, DateTime? latestSeenAt})> planClock() async => (
    startedAt: await _instant(freeWeekStartedAtKey),
    latestSeenAt: await _instant(latestSeenAtKey),
  );

  /// Moves the free week's clock to [now] and returns what is stored after,
  /// all in one transaction, so two touches at once write one start:
  /// - the start becomes [now] when none is stored or the stored one is
  ///   unreadable (R15-6: a person who reinstalls, or whose value is lost,
  ///   gets a new week; an install that already had onboarding gets its week
  ///   from this build's first touch);
  /// - the latest time seen becomes the later of the stored one and [now], so
  ///   a clock moved back never moves it back (a missing or unreadable one is
  ///   [now]).
  ///
  /// Both are UTC milliseconds.
  Future<({DateTime startedAt, DateTime latestSeenAt})> touchPlanClock(
    DateTime now,
  ) async {
    final at = DateTime.fromMillisecondsSinceEpoch(
      now.millisecondsSinceEpoch,
      isUtc: true,
    );
    final stored = await _db.transaction(() async {
      final storedStart = await _instant(freeWeekStartedAtKey);
      final storedSeen = await _instant(latestSeenAtKey);
      final startedAt = storedStart ?? at;
      final latestSeenAt = storedSeen != null && storedSeen.isAfter(at)
          ? storedSeen
          : at;
      if (storedStart == null) {
        await _putInstant(freeWeekStartedAtKey, startedAt);
      }
      if (storedSeen != latestSeenAt) {
        await _putInstant(latestSeenAtKey, latestSeenAt);
      }
      return (startedAt: startedAt, latestSeenAt: latestSeenAt);
    });
    _log.info('Touched the plan clock');
    return stored;
  }

  /// **TakeTray Dev's switch only** (D-231): writes the free week's two dates
  /// as given, in one transaction: the start is [startedAt], and the latest
  /// time seen is [now], moved back too if it was ahead (the monotonic rule of
  /// [touchPlanClock] is what a switch needs to undo). Both are UTC
  /// milliseconds. The app never calls it outside a debug build's Settings.
  Future<void> debugSetFreeWeek(
    DateTime startedAt, {
    required DateTime now,
  }) async {
    await _db.transaction(() async {
      await _putInstant(freeWeekStartedAtKey, startedAt);
      await _putInstant(latestSeenAtKey, now);
    });
    _log.info('Set the free week (debug)');
  }

  /// **TakeTray Dev's switch only** (D-231): both once-only moments (the
  /// free-week sheet and Plans at the end of the week) read "not shown yet"
  /// again. Nothing else changes.
  Future<void> debugClearMoments() async {
    await _db.transaction(() async {
      for (final key in const [freeWeekSheetShownKey, plansAtEndShownKey]) {
        await _db
            .into(_db.settings)
            .insertOnConflictUpdate(
              SettingsCompanion.insert(key: key, value: jsonEncode(false)),
            );
      }
    });
    _log.info('Cleared the once-only moments (debug)');
  }

  /// **TakeTray Dev's Patrol support only** (T15 M2): the last known plan and
  /// "a purchase was seen" are removed, so a flow starts from a phone that has
  /// never had a plan. The week's dates, the two once-only moments and every
  /// other key stay. The running app's own memory of them is its caller's to
  /// reset (an `entitlementControllerProvider` invalidate).
  Future<void> debugClearPlan() async {
    await (_db.delete(_db.settings)..where(
          (s) => s.key.isIn(const [lastKnownPlanKey, purchaseEverSeenKey]),
        ))
        .go();
    _log.info('Cleared the last known plan (debug)');
  }

  /// The plan Google Play last confirmed and when (D-228), or null when none
  /// is stored or the value cannot be read (not JSON, an unknown state or
  /// product, a time that is not a time; only the key's name is logged).
  Future<LastKnownPlan?> lastKnownPlan() async {
    final text = await _rawValue(lastKnownPlanKey);
    if (text == null) return null;
    try {
      final json = jsonDecode(text);
      if (json is Map<String, dynamic>) {
        final state = _byName(PlanState.values, json['state']);
        final product = json['product'];
        final checkedAtMs = json['checkedAtMs'];
        final productOk = product == null || product is String;
        final knownProduct = product is String
            ? _byName(PlanProduct.values, product)
            : null;
        if (state != null &&
            productOk &&
            (product == null || knownProduct != null) &&
            checkedAtMs is int &&
            checkedAtMs.abs() <= _maxEpochMs) {
          return LastKnownPlan(
            state: state,
            product: knownProduct,
            checkedAt: DateTime.fromMillisecondsSinceEpoch(
              checkedAtMs,
              isUtc: true,
            ),
          );
        }
      }
    } on FormatException {
      // Not JSON: fall through to the log line.
    }
    _log.warning('Setting $lastKnownPlanKey is corrupt, reading it as none');
    return null;
  }

  /// Remembers what Google Play said, and when, in place of the one before
  /// or an unreadable value. Only the state and the product are logged.
  Future<void> recordPlanCheck(LastKnownPlan plan) async {
    await _db
        .into(_db.settings)
        .insertOnConflictUpdate(
          SettingsCompanion.insert(
            key: lastKnownPlanKey,
            value: jsonEncode({
              'state': plan.state.name,
              'product': plan.product?.name,
              'checkedAtMs': plan.checkedAt.millisecondsSinceEpoch,
            }),
          ),
        );
    _log.info(
      'Recorded a plan check: ${plan.state.name}, '
      '${plan.product?.name ?? 'none'}',
    );
  }

  /// Whether a verified **purchased** purchase was ever seen on this phone
  /// (R15-5, D-228): what separates "Your plan has ended" from "Your free
  /// week has ended". Unreadable counts as no.
  Future<bool> purchaseEverSeen() => _flag(purchaseEverSeenKey);

  /// Remembers that a purchased purchase was seen. The only writer of the
  /// key: a pending payment, a plan check or a clock touch never sets it, so
  /// a declined pending payment is not "a purchase was seen" (R15-5). Its
  /// caller passes only a purchase whose state is purchased.
  Future<void> markPurchaseSeen() async {
    await _markFlag(purchaseEverSeenKey);
    _log.info('Marked that a purchase was seen');
  }

  /// Whether the free-week sheet was shown on this phone (D-228): it shows
  /// once. Unreadable counts as no.
  Future<bool> freeWeekSheetShown() => _flag(freeWeekSheetShownKey);

  /// Remembers that the free-week sheet was shown.
  Future<void> markFreeWeekSheetShown() async {
    await _markFlag(freeWeekSheetShownKey);
    _log.info('Marked the free-week sheet shown');
  }

  /// Whether Plans was opened by itself once the free week ended (D-228): it
  /// opens once. Unreadable counts as no.
  Future<bool> plansAtEndShown() => _flag(plansAtEndShownKey);

  /// Remembers that Plans was shown at the end of the week.
  Future<void> markPlansAtEndShown() async {
    await _markFlag(plansAtEndShownKey);
    _log.info('Marked Plans shown at the end');
  }

  /// The plan's own keys now and each time one of them changes: the week's
  /// start, the latest time seen, the last known plan and `purchaseEverSeen`.
  /// It also emits once on listening. Writes to other keys (the two once-only
  /// flags among them), and writes that change nothing, do not emit.
  Stream<void> watchPlan() =>
      (_db.select(_db.settings)..where((s) => s.key.isIn(_planKeys)))
          .watch()
          .map(
            (rows) =>
                (rows.map((row) => '${row.key}=${row.value}').toList()..sort())
                    .join('\n'),
          )
          .distinct()
          .map((_) {});

  /// The instant stored (UTC milliseconds) under [key]: null when there is
  /// none or it cannot be read (logged by key name only).
  Future<DateTime?> _instant(String key) async {
    final text = await _rawValue(key);
    if (text == null) return null;
    try {
      final value = jsonDecode(text);
      if (value is int && value.abs() <= _maxEpochMs) {
        return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
      }
    } on FormatException {
      // Not JSON: fall through to the log line.
    }
    _log.warning('Setting $key is corrupt, reading it as none');
    return null;
  }

  Future<void> _putInstant(String key, DateTime at) => _db
      .into(_db.settings)
      .insertOnConflictUpdate(
        SettingsCompanion.insert(
          key: key,
          value: jsonEncode(at.millisecondsSinceEpoch),
        ),
      );

  /// The value of [values] named [name], or null (also when [name] is not a
  /// string).
  static T? _byName<T extends Enum>(List<T> values, Object? name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return null;
  }

  /// When the last backup file was saved on this phone (D-145), or null when
  /// none was, or the value cannot be read (only the key's name is logged).
  /// Phone state: a backup never holds it.
  Future<DateTime?> lastExport() async {
    final text = await _rawValue(lastExportKey);
    if (text == null) return null;
    try {
      final value = jsonDecode(text);
      if (value is int && value.abs() <= _maxEpochMs) {
        return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
      }
    } on FormatException {
      // Not JSON: fall through to the log line.
    }
    _log.warning('Setting $lastExportKey is corrupt, reading it as none');
    return null;
  }

  /// Remembers that a backup file was saved at [at] (UTC milliseconds), in
  /// place of an earlier time or an unreadable value.
  Future<void> recordExport(DateTime at) async {
    await _db
        .into(_db.settings)
        .insertOnConflictUpdate(
          SettingsCompanion.insert(
            key: lastExportKey,
            value: jsonEncode(at.millisecondsSinceEpoch),
          ),
        );
    _log.info('Recorded the last export');
  }

  /// The row of the editor sheet used last on this phone (D-189): an editor,
  /// or **Other app…**. None, or an unreadable value (not JSON, not a string,
  /// not the name of an [EditorPick]), is null; only the key's name is
  /// logged, never the value. A phone habit, not a setting: a backup never
  /// holds it.
  Future<EditorPick?> lastEditor() async {
    final text = await _rawValue(lastEditorKey);
    if (text == null) return null;
    try {
      final value = jsonDecode(text);
      if (value is String) {
        for (final pick in EditorPick.values) {
          if (pick.name == value) return pick;
        }
      }
    } on FormatException {
      // Not JSON: fall through to the log line.
    }
    _log.warning('Setting $lastEditorKey is corrupt, reading it as none');
    return null;
  }

  /// Remembers that [pick] was used last, in place of an earlier pick or an
  /// unreadable value. Nothing but the key is logged.
  Future<void> recordLastEditor(EditorPick pick) async {
    await _db
        .into(_db.settings)
        .insertOnConflictUpdate(
          SettingsCompanion.insert(
            key: lastEditorKey,
            value: jsonEncode(pick.name),
          ),
        );
    _log.info('Recorded the last editor');
  }

  /// A true/false flag stored as JSON; a missing row is false, an unreadable
  /// one is false and its key (never its value) is logged.
  Future<bool> _flag(String key) async {
    final text = await _rawValue(key);
    if (text == null) return false;
    try {
      final value = jsonDecode(text);
      if (value is bool) return value;
    } on FormatException {
      // Not JSON: fall through to the log line.
    }
    _log.warning('Setting $key is corrupt, reading it as no');
    return false;
  }

  Future<void> _markFlag(String key) => _db
      .into(_db.settings)
      .insertOnConflictUpdate(
        SettingsCompanion.insert(key: key, value: jsonEncode(true)),
      );

  /// The copy job's saved plan (D-123), or null when none is saved. An
  /// unreadable value is none (only the key's name is logged, never a
  /// folder or file name).
  Future<CopyJobPlan?> copyJobPlan() async =>
      _parsePlan(await _rawValue(copyJobPlanKey));

  /// Saves [plan] before its job starts (R4: one at a time). Saving the plan
  /// of the job already saved replaces it; while the plan of **another** job
  /// is saved this throws [StateError] and writes nothing, so a recovery
  /// record is never lost. An unreadable value is replaced.
  Future<void> saveCopyJobPlan(CopyJobPlan plan) async {
    await _db.transaction(() async {
      final current = await copyJobPlan();
      if (current != null && current.jobId != plan.jobId) {
        throw StateError(
          'The plan of job ${current.jobId} is saved; not saving '
          '${plan.jobId}',
        );
      }
      await _db
          .into(_db.settings)
          .insertOnConflictUpdate(
            SettingsCompanion.insert(
              key: copyJobPlanKey,
              value: jsonEncode(plan.toJson()),
            ),
          );
    });
    _log.info(
      'Saved the plan of copy job ${plan.jobId}, ${plan.items.length} items',
    );
  }

  /// Removes the saved plan when it is job [jobId]'s (compare-and-delete), and
  /// returns whether it did. Another job's plan stays.
  Future<bool> removeCopyJobPlan(String jobId) async {
    final removed = await _db.transaction(() async {
      if ((await copyJobPlan())?.jobId != jobId) return false;
      await (_db.delete(
        _db.settings,
      )..where((s) => s.key.equals(copyJobPlanKey))).go();
      return true;
    });
    if (removed) _log.info('Removed the plan of copy job $jobId');
    return removed;
  }

  CopyJobPlan? _parsePlan(String? text) {
    if (text == null) return null;
    try {
      final plan = CopyJobPlan.fromJson(jsonDecode(text));
      if (plan != null) return plan;
    } on FormatException {
      // Not JSON: fall through to the log line.
    }
    _log.warning('Setting $copyJobPlanKey is corrupt, reading it as none');
    return null;
  }

  /// The re-match window open on [volume], or null when there is none
  /// (D-108). Whether it is still open at a given time is the caller's
  /// question ([RematchWindow.isOpenAt]). A missing value is none; an
  /// unreadable one is none for every volume (only the key's name is
  /// logged) and is removed, so it is logged once and not at every scan.
  Future<RematchWindow?> rematchWindow(String volume) async {
    final windows = await _readRematchWindows();
    if (windows == null) {
      await _dropCorruptRematchWindows();
      return null;
    }
    return windows[volume];
  }

  /// Opens a re-match window on [volume] at [at] for [clipIds], the clips a
  /// rebuild resync just detached, last matched at [generation] (D-108).
  ///
  /// A window still open at [at] (a second rebuild within the day) keeps its
  /// clips: the new one has both, and its 24 hours start at [at]. A window
  /// that has ended is replaced. Other volumes are kept; an unreadable value
  /// is replaced.
  Future<void> openRematchWindow(
    String volume, {
    required Set<int> clipIds,
    required int generation,
    required DateTime at,
  }) async {
    final count = await _db.transaction(() async {
      final windows = await _rematchWindows();
      final old = windows[volume];
      final window = RematchWindow(
        openedAt: at.toUtc(),
        clipIds: {
          if (old != null && old.isOpenAt(at)) ...old.clipIds,
          ...clipIds,
        },
        generation: generation,
      );
      await _putRematchWindows({...windows, volume: window});
      return window.clipIds.length;
    });
    _log.info('Opened a re-match window on volume $volume for $count clips');
  }

  /// Notes that [volume] was matched again at [generation]. Nothing is
  /// written when no window is stored for it.
  Future<void> recordRematch(String volume, int generation) async {
    await _db.transaction(() async {
      final windows = await _rematchWindows();
      final old = windows[volume];
      if (old == null) return;
      await _putRematchWindows({
        ...windows,
        volume: RematchWindow(
          openedAt: old.openedAt,
          clipIds: old.clipIds,
          generation: generation,
        ),
      });
    });
  }

  /// Removes [volume]'s re-match window, if any. The key goes with the last
  /// one.
  Future<void> closeRematchWindow(String volume) async {
    final closed = await _db.transaction(() async {
      final windows = await _rematchWindows();
      if (!windows.containsKey(volume)) return false;
      await _putRematchWindows({...windows}..remove(volume));
      return true;
    });
    if (closed) _log.info('Closed the re-match window on volume $volume');
  }

  /// Every stored window, by volume name, for a write. Unreadable: none,
  /// logged by key (the write replaces it).
  Future<Map<String, RematchWindow>> _rematchWindows() async {
    final windows = await _readRematchWindows();
    if (windows != null) return windows;
    _log.warning('Setting $rematchWindowsKey is corrupt, reading it as none');
    return const {};
  }

  /// Every stored window, by volume name; none stored is empty; null when the
  /// value is unreadable (not JSON, or any entry of the wrong shape).
  Future<Map<String, RematchWindow>?> _readRematchWindows() async {
    final text = await _rawValue(rematchWindowsKey);
    if (text == null) return const {};
    try {
      final json = jsonDecode(text);
      if (json is Map<String, dynamic>) {
        final windows = <String, RematchWindow>{};
        for (final MapEntry(:key, :value) in json.entries) {
          final window = _parseWindow(value);
          if (window == null) break;
          windows[key] = window;
        }
        if (windows.length == json.length) return windows;
      }
    } on FormatException {
      // Not JSON: unreadable.
    }
    return null;
  }

  /// Removes an unreadable value after logging it once, if it is still
  /// unreadable inside the transaction (a write may have replaced it).
  Future<void> _dropCorruptRematchWindows() async {
    await _db.transaction(() async {
      if (await _readRematchWindows() != null) return;
      _log.warning(
        'Setting $rematchWindowsKey is corrupt, reading it as none and '
        'removing it',
      );
      await (_db.delete(
        _db.settings,
      )..where((s) => s.key.equals(rematchWindowsKey))).go();
    });
  }

  static RematchWindow? _parseWindow(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final openedAtMs = json['openedAtMs'];
    final clipIds = json['clipIds'];
    final generation = json['generation'];
    if (openedAtMs is! int ||
        generation is! int ||
        clipIds is! List<dynamic> ||
        !clipIds.every((id) => id is int) ||
        openedAtMs.abs() > _maxEpochMs) {
      return null;
    }
    return RematchWindow(
      openedAt: DateTime.fromMillisecondsSinceEpoch(openedAtMs, isUtc: true),
      clipIds: clipIds.cast<int>().toSet(),
      generation: generation,
    );
  }

  /// The largest time `DateTime` can hold, in milliseconds either side of
  /// 1970.
  static const _maxEpochMs = 8640000000000000;

  Future<void> _putRematchWindows(Map<String, RematchWindow> windows) async {
    if (windows.isEmpty) {
      await (_db.delete(
        _db.settings,
      )..where((s) => s.key.equals(rematchWindowsKey))).go();
      return;
    }
    await _db
        .into(_db.settings)
        .insertOnConflictUpdate(
          SettingsCompanion.insert(
            key: rematchWindowsKey,
            value: jsonEncode({
              for (final MapEntry(:key, :value) in windows.entries)
                key: {
                  'openedAtMs': value.openedAt.millisecondsSinceEpoch,
                  'clipIds': (value.clipIds.toList()..sort()),
                  'generation': value.generation,
                },
            }),
          ),
        );
  }

  Future<String?> _rawValue(String key) async => (await (_db.select(
    _db.settings,
  )..where((s) => s.key.equals(key))).getSingleOrNull())?.value;

  Future<void> _putShooting(ShootingState state) => _db
      .into(_db.settings)
      .insertOnConflictUpdate(
        SettingsCompanion.insert(
          key: shootingModeKey,
          value: jsonEncode(state.toJson()),
        ),
      );

  /// The state in [text], or [ShootingState.off] when there is none or it
  /// cannot be read (logged by key name only). A state that says "on" without
  /// a start time is unreadable too: nothing could be compared with it.
  ShootingState _parseShooting(String? text) {
    if (text == null) return ShootingState.off;
    try {
      final json = jsonDecode(text);
      if (json is Map<String, dynamic>) {
        final state = ShootingState.fromJson(json);
        if (!state.on) return ShootingState.off;
        if (state.since != null) return state;
      }
    } on FormatException {
      // Not JSON, or a date that is not a date: fall through.
      // ignore: avoid_catching_errors
    } on TypeError {
      // json_serializable's generated `fromJson` signals JSON of the wrong
      // shape with a cast error, and a number too big for a double (1e400 is
      // Infinity) with `UnsupportedError` from `toInt`. There is no other way
      // to ask "is this readable?", so both are caught: fall through.
      // ignore: avoid_catching_errors
    } on UnsupportedError {
      // See above.
    }
    _log.warning('Setting $shootingModeKey is corrupt, reading it as off');
    return ShootingState.off;
  }
}

@Riverpod(keepAlive: true)
PhoneStateRepository phoneStateRepository(Ref ref) => PhoneStateRepository(
  ref.watch(appDatabaseProvider),
  ref.watch(clockProvider),
);
