import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:logging/logging.dart';
import 'package:taketray/core/guarded.dart';
import 'package:taketray/data/repositories/phone_state_repository.dart';
import 'package:taketray/domain/models/clip_ref.dart';
import 'package:taketray/domain/models/copy_root.dart';
import 'package:taketray/domain/models/media.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/models/zone_entry.dart';
import 'package:taketray/features/onboarding/view_models/onboarding_controller.dart';
import 'package:taketray/features/practice_guide/practice_samples.dart';
import 'package:taketray/features/shooting_mode/view_models/shooting_mode_controller.dart';
import 'package:taketray/platform/background_bridge.dart';
import 'package:taketray/platform/billing_bridge.dart';
import 'package:taketray/platform/copy_bridge.dart';
import 'package:taketray/platform/editors_bridge.dart';
import 'package:taketray/platform/files_bridge.dart';
import 'package:taketray/platform/links_bridge.dart';
import 'package:taketray/platform/media_bridge.dart';
import 'package:taketray/platform/share_bridge.dart';

// The method's name only: never an argument, which can hold a path, an
// address, a folder or a name (D-10).
final Logger _log = Logger('practiceStandIns');

/// The Android version the practice tells the screens it runs on (the app's
/// target SDK, D-143): only "is this Android 13 or later" is ever asked of
/// it, and the answer must never lead to a permission ask, which the
/// stand-ins refuse anyway.
const int practiceSdkInt = 36;

/// The practice run's stand-ins for the phone (Phase 14, D-219): each one
/// records the methods it refused, by name, in order.
///
/// A refusal logs "Practice refused" and the method's name, and answers
/// what "nothing happened" is for that method (false, null, an empty list, a
/// report with nothing in it); it never throws into a screen.
mixin PracticeRefusals {
  final List<String> _refused = [];

  /// The methods refused so far, in order.
  List<String> get refused => List.unmodifiable(_refused);

  @protected
  Future<T> refuse<T>(String method, T answer) {
    _refused.add(method);
    _log.info('Practice refused $method');
    return Future.value(answer);
  }
}

/// The media library in a practice run: full access without asking, no
/// videos, the sample copies as the only readable clips, and their posters
/// as their thumbnails.
///
/// The phone's time zone and its zone rules are read from [_real] (read
/// only: the practice's clips get the phone's real zone). The camera, the
/// pickers and the app's settings page are refused.
class PracticeMediaBridge with PracticeRefusals implements MediaBridge {
  new(this._real, this._files);

  final MediaBridge _real;
  final PracticeSampleFiles _files;

  static const MediaAccess _full = MediaAccess(
    level: MediaAccessLevel.full,
    canAskAgain: false,
    sdkInt: practiceSdkInt,
  );

  List<String> get _sampleUris => [
    for (final sample in practiceSamples) _files.uriOf(sample).toString(),
  ];

  @override
  Future<MediaAccess> accessReport() async => _full;

  /// Asks Android nothing: the practice already has full access.
  @override
  Future<MediaAccess> requestAccess() async => _full;

  @override
  Future<void> openAppSettings() => refuse('openAppSettings', null);

  @override
  Future<List<MediaVolume>> volumes() async => const [];

  @override
  Future<List<MediaVideo>> videosAddedAfter(
    String volumeName,
    int afterGeneration,
    List<String> folders,
    int limit,
  ) async => const [];

  @override
  Future<List<MediaVideo>> videosByIds(
    String volumeName,
    List<int> ids,
  ) async => const [];

  @override
  Future<List<MediaVideo>> allVideos(String volumeName) async => const [];

  @override
  Future<List<MediaVideo>> videosShotSince(
    String volumeName,
    List<String> folders,
    int sinceMs,
  ) async => const [];

  @override
  Future<List<VideoFolder>> videoFolders() async => const [];

  @override
  Future<Uint8List?> thumbnail(
    String volumeName,
    int mediaStoreId,
    int widthPx,
    int heightPx,
  ) async => null;

  @override
  Future<String> currentZoneId() => _real.currentZoneId();

  @override
  Future<List<int?>> zoneOffsetsMs(
    List<String> zoneIds,
    List<int> instantsMs,
  ) => _real.zoneOffsetsMs(zoneIds, instantsMs);

  @override
  Future<List<ZoneEntry>> pendingZoneChanges() async => const [];

  @override
  Future<void> clearZoneChangesUpTo(int atMs) async {}

  @override
  Future<bool> openVideoCamera() => refuse('openVideoCamera', false);

  @override
  Future<List<MediaVideo>> videosInFolder(
    String volumeName,
    String relativePath,
    int limit,
    int offset,
  ) async => const [];

  @override
  Future<List<PickedVideo>> pickVideos() =>
      refuse('pickVideos', const <PickedVideo>[]);

  @override
  Future<List<PickedVideo>> pickPhotos() =>
      refuse('pickPhotos', const <PickedVideo>[]);

  /// A sample's poster JPEG; null for anything else.
  @override
  Future<Uint8List?> thumbnailOfUri(String uri, int widthPx, int heightPx) =>
      _files.posterOf(uri);

  @override
  Future<Uint8List?> photoStill(String uri, int maxSidePx) async => null;

  /// The asked sample addresses whose copy is still there, in the order
  /// asked.
  @override
  Future<List<String>> readableUris(List<String> uris) async {
    final samples = _sampleUris.toSet();
    return [
      for (final uri in uris)
        if (samples.contains(uri) && File.fromUri(Uri.parse(uri)).existsSync())
          uri,
    ];
  }

  @override
  Future<List<String>> persistedUris() async => _sampleUris;

  @override
  Future<void> releaseUris(List<String> uris) async {}
}

/// The editors in a practice run: which editors are installed is read from
/// [_real] (read only, so an editor that is not installed stays greyed out);
/// every send, share, launch and copy-folder call is refused.
class PracticeEditorsBridge with PracticeRefusals implements EditorsBridge {
  new(this._real);

  final EditorsBridge _real;

  @override
  Future<List<InstalledApp>> apps(
    List<String> packageNames, {
    required int iconPx,
  }) => _real.apps(packageNames, iconPx: iconPx);

  @override
  Future<SendResult> sendTo(String packageName, List<ClipRef> clipsInOrder) =>
      refuse('sendTo', SendResult.failed);

  @override
  Future<bool> shareWithChooser(
    List<ClipRef> clipsInOrder,
    String chooserTitle,
  ) => refuse('shareWithChooser', false);

  @override
  Future<bool> openApp(String packageName) => refuse('openApp', false);

  @override
  Future<bool> openStoreListing(String packageName) =>
      refuse('openStoreListing', false);

  @override
  Future<int> freeBytes() => refuse('freeBytes', 0);

  @override
  Future<List<String>> copyFolderNames() =>
      refuse('copyFolderNames', const <String>[]);

  @override
  Future<Set<int>> existingCopies(List<CopyFileRef> refs) =>
      refuse('existingCopies', const <int>{});

  @override
  Future<DeleteReport> deleteCopies(List<CopyFileRef> refs) =>
      refuse('deleteCopies', const DeleteReport());

  @override
  Future<List<CopyFolderFile>> filesInCopyFolders() =>
      refuse('filesInCopyFolders', const <CopyFolderFile>[]);

  @override
  Future<bool> requestDelete(List<CopyFileRef> refs) =>
      refuse('requestDelete', false);
}

/// The background in a practice run: every write does nothing (no job, no
/// alarm, no notification is touched), notifications count as allowed, and
/// asking, the settings pages and the phone's maker are refused. No
/// notification tap ever arrives.
class PracticeBackgroundBridge
    with PracticeRefusals
    implements BackgroundBridge {
  new();

  static const NotificationAccess _granted = NotificationAccess(
    granted: true,
    canAsk: false,
    sdkInt: practiceSdkInt,
  );

  @override
  Future<void> writeState(BackgroundState state) async {}

  @override
  Future<ShadeAction?> pendingShadeAction() async => null;

  @override
  Future<void> clearShadeAction(DateTime at) async {}

  @override
  Future<void> clearNewClipsNotification() async {}

  @override
  Future<NotificationAccess> notificationAccess() async => _granted;

  @override
  Future<NotificationAccess> requestNotificationAccess() =>
      refuse('requestNotificationAccess', _granted);

  @override
  Future<void> openNotificationSettings() =>
      refuse('openNotificationSettings', null);

  @override
  Future<String> phoneMaker() => refuse('phoneMaker', '');

  @override
  Future<bool> openBatterySettings() => refuse('openBatterySettings', false);

  @override
  Stream<Launch> get launchActions => const Stream<Launch>.empty();
}

/// The copy engine in a practice run: no job, ever; every call that would
/// start, change or read copies on the phone is refused.
class PracticeCopyBridge with PracticeRefusals implements CopyBridge {
  new();

  @override
  Future<CopyJob?> current() async => null;

  @override
  Future<void> start(CopyRequest request) => refuse('start', null);

  @override
  Future<CopyJob?> cancel(String jobId) => refuse('cancel', null);

  @override
  Future<void> resume(String jobId) => refuse('resume', null);

  @override
  Future<void> clear(String jobId) => refuse('clear', null);

  @override
  Future<List<FolderRow>> ownRowsIn(CopyRoot root, String folderName) =>
      refuse('ownRowsIn', const <FolderRow>[]);

  @override
  Future<int> deletePendingIn(CopyRoot root, String folderName) =>
      refuse('deletePendingIn', 0);

  @override
  Future<void> keepScreenOn(bool on) => refuse('keepScreenOn', null);

  @override
  Stream<CopyJob> get changes => const Stream<CopyJob>.empty();
}

/// Android's share sheet and document pickers in a practice run: all
/// refused (a cancelled picker; an app version that says nothing).
class PracticeFilesBridge with PracticeRefusals implements FilesBridge {
  new();

  @override
  Future<void> shareFile(
    String path,
    String mimeType,
    String subject,
    String text,
  ) => refuse('shareFile', null);

  @override
  Future<String?> saveDocument(
    String suggestedName,
    String mimeType,
    String text,
  ) => refuse('saveDocument', null);

  @override
  Future<String?> openDocument(List<String> mimeTypes, int maxBytes) =>
      refuse('openDocument', null);

  @override
  Future<String?> pickFolder() => refuse('pickFolder', null);

  @override
  Future<AppInfo> appInfo() =>
      refuse('appInfo', const AppInfo(versionName: '', androidRelease: ''));
}

/// Web links in a practice run: never opened.
class PracticeLinksBridge with PracticeRefusals implements LinksBridge {
  new();

  @override
  Future<bool> openLink(String url) => refuse('openLink', false);
}

/// The share screen's bridge in a practice run: nothing was shared, and
/// nothing closes or opens.
class PracticeShareBridge with PracticeRefusals implements ShareBridge {
  new();

  @override
  Future<String?> sharedText() => refuse('sharedText', null);

  @override
  Future<bool> finish() => refuse('finish', false);

  @override
  Future<bool> openReel(int reelId) => refuse('openReel', false);
}

/// Google Play in a practice run (R15-14, D-230): every call is refused and
/// answers `unavailable` with nothing in it, so nothing is ever asked of
/// Play, bought or restored. No change ever arrives. The practice's own
/// entitlement (`PracticeEntitlement`) never calls it, so a normal run
/// leaves [refused] empty.
class PracticeBillingBridge with PracticeRefusals implements BillingBridge {
  new();

  static const PlayPurchases _none = PlayPurchases(
    status: BillingStatus.unavailable,
    purchases: [],
  );

  @override
  Future<PlayProducts> products() => refuse(
    'products',
    const PlayProducts(status: BillingStatus.unavailable, products: []),
  );

  @override
  Future<PlayPurchases> purchases() => refuse('purchases', _none);

  @override
  Future<PlayPurchases> buy(PlanProduct product, {String? offerId}) =>
      refuse('buy', _none);

  @override
  Stream<PlayPurchases> get changes => const Stream<PlayPurchases>.empty();
}

// Error types only (D-10).
final Logger _shootingLog = Logger('practiceShooting');

/// Shooting mode in a practice run (D-219): the switch only flips the
/// memory database's Shooting mode. No media access is asked for, no
/// notification permission, and no scan runs; the camera is refused by the
/// media stand-in.
///
/// Calls run one after another in the order they were made, as the real
/// switch's do, so two quick taps end in the second one's state.
class PracticeShootingModeController extends ShootingModeController {
  Future<void> _tail = Future<void>.value();

  @override
  Future<void> setOn(bool on) {
    final phone = ref.read(phoneStateRepositoryProvider);
    final run = _tail.then(
      (_) => guarded(
        _shootingLog,
        on ? 'Turning practice Shooting mode on' : 'Turning it off',
        () => on ? phone.turnShootingOn(const {}) : phone.turnShootingOff(),
      ),
    );
    _tail = run;
    return run;
  }
}

/// The first-launch flags in a practice run: all set, and kept in memory
/// only. Onboarding is done, the intro has played and the Home tip was
/// seen, so nothing of onboarding shows inside the guide; a mark sets its
/// flag in the state and writes nothing (F5). The guide counts as offered
/// too, so the start card never shows inside it (D-222).
class PracticeOnboarding extends OnboardingController {
  @override
  Future<OnboardingFlags> build() async => const OnboardingFlags(
    done: true,
    introPlayed: true,
    homeTipSeen: true,
    practiceGuideOffered: true,
  );

  @override
  Future<void> finish() async {}

  @override
  Future<void> markIntroPlayed() async {}

  @override
  Future<void> markHomeTipSeen() async {}

  @override
  Future<void> markPracticeGuideOffered() async {}
}

/// The practice run's own root `ScaffoldMessenger` (D-219): every snack is
/// removed the moment it is shown, so no snack ever shows in practice. Each
/// note already says what happened.
class PracticeSilentMessenger extends ScaffoldMessenger {
  const new({required super.child, super.key});

  @override
  ScaffoldMessengerState createState() => _PracticeSilentMessengerState();
}

class _PracticeSilentMessengerState extends ScaffoldMessengerState {
  @override
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showSnackBar(
    SnackBar snackBar, {
    AnimationStyle? snackBarAnimationStyle,
  }) {
    final controller = super.showSnackBar(
      snackBar,
      snackBarAnimationStyle: snackBarAnimationStyle,
    );
    removeCurrentSnackBar();
    return controller;
  }
}

/// The practice router's Back (R14-10): every system Back, the button or the
/// gesture, goes to [onBack] (which opens the Leave dialog, or closes it when
/// it is open), and is always handled: nothing pops, and the app never
/// closes from the practice.
class PracticeBackButtonDispatcher extends RootBackButtonDispatcher {
  new(this.onBack);

  final Future<void> Function() onBack;

  @override
  Future<bool> didPopRoute() {
    unawaited(onBack());
    return SynchronousFuture(true);
  }
}
