import 'dart:async';

import 'package:flutter/services.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:taketray/domain/models/media.dart';
import 'package:taketray/platform/background_api.g.dart';

part 'background_bridge.freezed.dart';
part 'background_bridge.g.dart';

/// What the Android code that runs while TakeTray is closed needs to know
/// (D-103): the new-clips job and the reminders.
///
/// Dart is the truth. Kotlin keeps this as a mirror, re-written at every app
/// start and on every change, and never writes the database.
///
/// - [since] is when Shooting mode was switched on (null while off);
///   [baselines] holds where each volume's scan stopped, by volume name.
/// - [watchedFolders] are the folders the job counts in.
/// - [waitingShots] are when the clips waiting in To tag were shot (their
///   `dateTakenUtc`); the bridge sends them in ascending order.
/// - [eveningMinutes] is the evening reminder's local time, in minutes after
///   midnight (0 to 1439).
/// - [stillAnswered] is true once "Still shooting?" was answered in this
///   Shooting mode session.
/// - [copiesReminders] has one entry per editing session with copies
///   (Phase 8, D-124), whatever Shooting mode says.
/// - [freeWeekEndsAt] is when the free week ends (a UTC instant), only while
///   the person is in the free week with no plan and no payment pending;
///   null otherwise (Phase 15, D-238). The day-before reminder follows it.
@freezed
abstract class BackgroundState with _$BackgroundState {
  const factory BackgroundState({
    required bool shootingOn,
    required DateTime? since,
    required Map<String, VolumeBaseline> baselines,
    required List<String> watchedFolders,
    required List<DateTime> waitingShots,
    required bool eveningEnabled,
    required int eveningMinutes,
    required bool stillReminderEnabled,
    required bool stillAnswered,
    @Default(<CopiesReminder>[]) List<CopiesReminder> copiesReminders,
    DateTime? freeWeekEndsAt,
  }) = _BackgroundState;
}

/// An editing session with copies on the phone (Phase 8, D-124): what the
/// copies reminder needs, three days after [lastCopiedAt].
///
/// [reelName] is the reel's name now, the one piece of user text a
/// notification holds; never log it (D-10). [copyBytes] is the copies' total
/// size. A new copy batch has a new [lastCopiedAt] and is reminded again.
@freezed
abstract class CopiesReminder with _$CopiesReminder {
  const factory CopiesReminder({
    required int reelId,
    required String reelName,
    required int copyBytes,
    required DateTime lastCopiedAt,
  }) = _CopiesReminder;
}

/// The two "Still shooting?" buttons in the notification shade.
enum ShadeActionKind { turnOff, keepOn }

/// A "Still shooting?" button tapped in the shade while the app was closed.
///
/// [since] names the Shooting mode session it was for: Dart applies it only
/// if that is still the stored session. [at] is when it was tapped (UTC) and
/// identifies it for `clearShadeAction`. [generations] holds each baselined
/// volume's generation at the tap, by volume name (empty for keepOn).
@freezed
abstract class ShadeAction with _$ShadeAction {
  const factory ShadeAction({
    required ShadeActionKind kind,
    required DateTime since,
    required DateTime at,
    required Map<String, int> generations,
  }) = _ShadeAction;
}

/// Whether TakeTray may post notifications.
///
/// [canAsk] is true only when Android would show its permission dialog
/// (Android 13 and later, not granted, not blocked by two denials); otherwise
/// the only way is the app's notification settings. [sdkInt] is the Android
/// API level.
@freezed
abstract class NotificationAccess with _$NotificationAccess {
  const factory NotificationAccess({
    required bool granted,
    required bool canAsk,
    required int sdkInt,
  }) = _NotificationAccess;
}

/// The screen a notification tap opens. An allow-list: never a route.
/// [doneEditing] opens a reel's page (Phase 8, D-124). [openReel] is the share
/// screen's Open reel: the reel's References (Phase 9B, D-165). [plans] is the
/// free week reminder's See plans: Plans, from the reminder (Phase 15, D-238).
enum LaunchAction { toTag, reels, doneEditing, openReel, plans }

/// A notification tap: its [action] and, for [LaunchAction.doneEditing] and
/// [LaunchAction.openReel] only, the reel it is for (null when Android could
/// not name a usable one).
/// Android sends no other payload.
@freezed
abstract class Launch with _$Launch {
  const factory Launch(LaunchAction action, {int? reelId}) = _Launch;
}

/// What the app asks Android's background side, in domain types (D-103).
///
/// Every call is a [Future]. A failure on the Kotlin side arrives as a
/// `PlatformException`, unchanged, as from `MediaBridge`: the caller decides
/// what to do with it. Tests use `FakeBackgroundBridge` instead of a phone.
/// Never log a folder, a volume version or the phone maker (D-10).
abstract interface class BackgroundBridge {
  /// Stores [state] natively, then arms the job and the reminders for it.
  Future<void> writeState(BackgroundState state);

  /// The shade action waiting for Dart, if any.
  Future<ShadeAction?> pendingShadeAction();

  /// Forgets the stored shade action only if it was tapped at [at]; a newer
  /// one stays.
  Future<void> clearShadeAction(DateTime at);

  /// Removes the new-clips notification (the app has scanned).
  Future<void> clearNewClipsNotification();

  /// Whether notifications are allowed. Asks the user nothing.
  Future<NotificationAccess> notificationAccess();

  /// Shows Android's permission dialog (Android 13 and later) and returns
  /// the answer; below 13 it returns [notificationAccess]'s answer.
  Future<NotificationAccess> requestNotificationAccess();

  /// Opens this app's notification settings.
  Future<void> openNotificationSettings();

  /// The phone's maker, lower-cased (`samsung`, `xiaomi`), for the help
  /// screen. Never logged.
  Future<String> phoneMaker();

  /// Opens the phone's battery settings; false when nothing could be opened.
  Future<bool> openBatterySettings();

  /// The screens notification taps ask for: first the one the app was
  /// started with (if any), then one per tap while the app runs. Meant for
  /// one listener (the router); the start action is taken once.
  Stream<Launch> get launchActions;
}

/// The [BackgroundBridge] that talks to Kotlin through the Pigeon-generated
/// [BackgroundHostApi] and receives taps through [BackgroundFlutterApi]. It
/// only converts between message and domain types.
class PigeonBackgroundBridge implements BackgroundBridge {
  /// [api] defaults to a real [BackgroundHostApi]; tests pass a stub.
  /// [messenger] is the channel for both directions (the default one when
  /// null).
  new({
    BackgroundHostApi? api,
    BinaryMessenger? messenger,
    this.takeRetryDelay = const Duration(milliseconds: 500),
  }) : _api = api ?? BackgroundHostApi(binaryMessenger: messenger),
       _messenger = messenger;

  /// The wait before taking the start action again after a failed take.
  final Duration takeRetryDelay;

  final BackgroundHostApi _api;
  final BinaryMessenger? _messenger;

  late final StreamController<Launch> _launches =
      StreamController<Launch>.broadcast(onListen: _start);
  bool _started = false;

  /// Taps that arrive while the start action is still being taken: they
  /// follow it. Null once it has arrived.
  List<Launch>? _early;

  @override
  Future<void> writeState(BackgroundState state) => _api.writeState(
    BackgroundStateMsg(
      shootingOn: state.shootingOn,
      sinceMs: state.since?.millisecondsSinceEpoch,
      baselines: [
        for (final name in state.baselines.keys.toList()..sort())
          VolumeBaselineMsg(
            volumeName: name,
            version: state.baselines[name]!.version,
            generation: state.baselines[name]!.generation,
          ),
      ],
      watchedFolders: state.watchedFolders,
      waitingShotMs: [
        for (final shot in state.waitingShots) shot.millisecondsSinceEpoch,
      ]..sort(),
      eveningEnabled: state.eveningEnabled,
      eveningMinutes: state.eveningMinutes,
      stillReminderEnabled: state.stillReminderEnabled,
      stillAnswered: state.stillAnswered,
      copiesReminders: [
        // Sorted by reel, so the same state is the same message.
        for (final reminder in [
          ...state.copiesReminders,
        ]..sort((a, b) => a.reelId.compareTo(b.reelId)))
          CopiesReminderMsg(
            reelId: reminder.reelId,
            reelName: reminder.reelName,
            copyBytes: reminder.copyBytes,
            lastCopiedAtMs: reminder.lastCopiedAt.millisecondsSinceEpoch,
          ),
      ],
      freeWeekEndsAtMs: state.freeWeekEndsAt?.millisecondsSinceEpoch,
    ),
  );

  @override
  Future<ShadeAction?> pendingShadeAction() async {
    final msg = await _api.pendingShadeAction();
    if (msg == null) return null;
    return ShadeAction(
      kind: switch (msg.kind) {
        ShadeActionKindMsg.turnOff => ShadeActionKind.turnOff,
        ShadeActionKindMsg.keepOn => ShadeActionKind.keepOn,
      },
      since: _utc(msg.sinceMs),
      at: _utc(msg.atMs),
      generations: {
        for (final g in msg.generations) g.volumeName: g.generation,
      },
    );
  }

  @override
  Future<void> clearShadeAction(DateTime at) =>
      _api.clearShadeAction(at.millisecondsSinceEpoch);

  @override
  Future<void> clearNewClipsNotification() => _api.clearNewClipsNotification();

  @override
  Future<NotificationAccess> notificationAccess() async =>
      _access(await _api.notificationAccess());

  @override
  Future<NotificationAccess> requestNotificationAccess() async =>
      _access(await _api.requestNotificationAccess());

  @override
  Future<void> openNotificationSettings() => _api.openNotificationSettings();

  @override
  Future<String> phoneMaker() => _api.phoneMaker();

  @override
  Future<bool> openBatterySettings() => _api.openBatterySettings();

  @override
  Stream<Launch> get launchActions => _launches.stream;

  /// On the first listen: set up the Flutter API, then take the start
  /// action. Kotlin sends taps through the Flutter API only after that take,
  /// so none is lost; any that arrive before its answer follow it.
  void _start() {
    if (_started) return;
    _started = true;
    _early = [];
    BackgroundFlutterApi.setUp(
      _TapListener(_onTap),
      binaryMessenger: _messenger,
    );
    unawaited(_takeStartAction());
  }

  /// Takes the start action, trying up to [_takeAttempts] times. Kotlin sends
  /// taps through the Flutter API only after one take reached it (a tap
  /// before is kept), so a take that failed on the way would leave every later
  /// tap kept until the app restarts. The last failure goes to the stream.
  Future<void> _takeStartAction() async {
    try {
      for (var attempt = 1; ; attempt++) {
        try {
          final start = await _api.takeLaunchAction();
          if (start != null && !_launches.isClosed) {
            _launches.add(_launch(start));
          }
          return;
        } on Object catch (e, stack) {
          if (attempt >= _takeAttempts || _launches.isClosed) {
            if (!_launches.isClosed) _launches.addError(e, stack);
            return;
          }
          await Future<void>.delayed(takeRetryDelay);
          if (_launches.isClosed) return;
        }
      }
    } finally {
      final early = _early ?? const [];
      _early = null;
      if (!_launches.isClosed) early.forEach(_launches.add);
    }
  }

  static const _takeAttempts = 3;

  void _onTap(Launch launch) {
    final early = _early;
    if (early != null) {
      early.add(launch);
    } else {
      _launches.add(launch);
    }
  }

  /// Stops receiving taps (the provider is disposed). Kotlin then keeps a
  /// tap for the next take.
  void dispose() {
    if (_started) {
      BackgroundFlutterApi.setUp(null, binaryMessenger: _messenger);
    }
    unawaited(_launches.close());
  }
}

class _TapListener implements BackgroundFlutterApi {
  _TapListener(this._onTap);

  final void Function(Launch) _onTap;

  @override
  void onLaunchAction(LaunchMsg launch) => _onTap(_launch(launch));
}

DateTime _utc(int ms) => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);

NotificationAccess _access(NotificationAccessMsg msg) => NotificationAccess(
  granted: msg.granted,
  canAsk: msg.canAsk,
  sdkInt: msg.sdkInt,
);

/// Only Done editing and Open reel carry a reel: Android sends no payload
/// with the others (Plans among them), and whatever arrives with them is
/// dropped.
Launch _launch(LaunchMsg msg) => switch (msg.action) {
  LaunchActionMsg.toTag => const Launch(LaunchAction.toTag),
  LaunchActionMsg.reels => const Launch(LaunchAction.reels),
  LaunchActionMsg.doneEditing => Launch(
    LaunchAction.doneEditing,
    reelId: msg.reelId,
  ),
  LaunchActionMsg.openReel => Launch(LaunchAction.openReel, reelId: msg.reelId),
  LaunchActionMsg.plans => const Launch(LaunchAction.plans),
};

@Riverpod(keepAlive: true)
BackgroundBridge backgroundBridge(Ref ref) {
  final bridge = PigeonBackgroundBridge();
  ref.onDispose(bridge.dispose);
  return bridge;
}
