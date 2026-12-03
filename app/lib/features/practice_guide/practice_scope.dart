import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:taketray/core/clock.dart';
import 'package:taketray/core/guarded.dart';
import 'package:taketray/data/database/app_database.dart';
import 'package:taketray/data/database/connection.dart';
import 'package:taketray/data/media/thumbnail_cache.dart';
import 'package:taketray/features/onboarding/view_models/onboarding_controller.dart';
import 'package:taketray/features/practice_guide/practice_router.dart';
import 'package:taketray/features/practice_guide/practice_samples.dart';
import 'package:taketray/features/practice_guide/practice_seams.dart';
import 'package:taketray/features/practice_guide/practice_stand_ins.dart';
import 'package:taketray/features/practice_guide/view_models/practice_run.dart';
import 'package:taketray/features/shell/views/root_messenger.dart';
import 'package:taketray/features/shooting_mode/view_models/shooting_mode_controller.dart';
import 'package:taketray/platform/background_bridge.dart';
import 'package:taketray/platform/copy_bridge.dart';
import 'package:taketray/platform/editors_bridge.dart';
import 'package:taketray/platform/files_bridge.dart';
import 'package:taketray/platform/links_bridge.dart';
import 'package:taketray/platform/media_bridge.dart';
import 'package:taketray/platform/share_bridge.dart';
import 'package:taketray/router/app_router.dart';
import 'package:taketray/router/routes.dart';

part 'practice_scope.g.dart';

/// The app's cache folder, `getApplicationCacheDirectory()`: a run's sample
/// copies and its thumbnails go to `<cache>/practice/` in it, and the app's
/// start sweeps a leftover one (R14-18). Tests point it at a temp folder
/// through the path provider's channel. A failed read is not retried (it is
/// the phone's fixed folder): the sweep logs it, and a run does not start.
@Riverpod(keepAlive: true, retry: noRetry)
Future<Directory> practiceCacheDir(Ref ref) => getApplicationCacheDirectory();

/// Where the sample clips and posters are read from: the app's own assets.
/// A test gives a bundle that fails, to see a run that cannot start.
@Riverpod(keepAlive: true)
AssetBundle practiceAssetBundle(Ref ref) => rootBundle;

/// The run's copies of the sample clips. Only a practice container has them.
@Riverpod(keepAlive: true)
PracticeSampleFiles practiceSampleFiles(Ref ref) =>
    throw UnimplementedError('practice only: the practice container sets it');

/// The overrides of a practice run's container (R14-1, D-219).
///
/// The container is made with these and **no parent**: no provider in the
/// app declares `dependencies`, so a child of the real container would
/// resolve every provider not named here in the real one, against the real
/// database. Without a parent, every provider is new in the practice, and
/// what it reads is the memory database [db], the stand-ins and these values.
///
/// From [real] it takes only the clock and two read-only things the
/// stand-ins pass through: the phone's time zone (the media bridge) and which
/// editors are installed (the editors bridge). [reelId] is "My first reel"
/// in [db]; [files] are the run's sample copies; [thumbnailDir] is
/// `<cache>/practice/thumbs`, so no practice thumbnail is written into the
/// person's own thumbnail folder (F19); [messengerKey] is the practice's
/// silent messenger; [exit] ends the run.
///
/// Returns the run's [ThumbnailCache] as well: the run closes it before it
/// deletes [thumbnailDir]'s folder, so a load that is still going on cannot
/// write into the folder after the delete (D-219 amended).
({List<Override> overrides, ThumbnailCache thumbnails}) practiceOverrides({
  required ProviderContainer real,
  required AppDatabase db,
  required int reelId,
  required PracticeSampleFiles files,
  required Directory thumbnailDir,
  required GlobalKey<ScaffoldMessengerState> messengerKey,
  required PracticeExit exit,
}) {
  final clock = real.read(clockProvider);
  final media = PracticeMediaBridge(real.read(mediaBridgeProvider), files);
  final thumbnails = ThumbnailCache(media, thumbnailDir, clock: clock);
  return (
    overrides: _overrides(
      db: db,
      reelId: reelId,
      files: files,
      real: real,
      clock: clock,
      media: media,
      thumbnails: thumbnails,
      messengerKey: messengerKey,
      exit: exit,
    ),
    thumbnails: thumbnails,
  );
}

List<Override> _overrides({
  required ProviderContainer real,
  required AppDatabase db,
  required int reelId,
  required PracticeSampleFiles files,
  required Clock clock,
  required PracticeMediaBridge media,
  required ThumbnailCache thumbnails,
  required GlobalKey<ScaffoldMessengerState> messengerKey,
  required PracticeExit exit,
}) => [
  appDatabaseProvider.overrideWithValue(db),
  clockProvider.overrideWithValue(clock),
  mediaBridgeProvider.overrideWithValue(media),
  editorsBridgeProvider.overrideWithValue(
    PracticeEditorsBridge(real.read(editorsBridgeProvider)),
  ),
  backgroundBridgeProvider.overrideWithValue(PracticeBackgroundBridge()),
  copyBridgeProvider.overrideWithValue(PracticeCopyBridge()),
  filesBridgeProvider.overrideWithValue(PracticeFilesBridge()),
  linksBridgeProvider.overrideWithValue(PracticeLinksBridge()),
  shareBridgeProvider.overrideWithValue(PracticeShareBridge()),
  thumbnailCacheProvider.overrideWith((ref) async => thumbnails),
  shootingModeControllerProvider.overrideWith(
    PracticeShootingModeController.new,
  ),
  onboardingControllerProvider.overrideWith(PracticeOnboarding.new),
  rootMessengerKeyProvider.overrideWithValue(messengerKey),
  appRouterProvider.overrideWith(buildPracticeRouter),
  practiceModeProvider.overrideWithValue(true),
  practiceReelIdProvider.overrideWithValue(reelId),
  practiceExitProvider.overrideWithValue(exit),
  practiceSampleFilesProvider.overrideWithValue(files),
  practiceHandOffProvider.overrideWith((ref) {
    final router = ref.watch(appRouterProvider);
    return (pick) => router.push(Routes.practiceSendOf(pick));
  }),
  // Settings' Replay the guide inside the practice starts nothing (F16).
  practiceRunnerProvider.overrideWith(_InertPracticeRunner.new),
];

/// The runner a practice container has: no run starts inside a run, and
/// nothing ends from here (the run is ended through `practiceExit`).
class _InertPracticeRunner extends PracticeRunner {
  @override
  Future<bool> start(PracticeFrom from) async => false;

  @override
  Future<void> end(PracticeEnd how) async {}
}
