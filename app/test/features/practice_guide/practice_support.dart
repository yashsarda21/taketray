import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/app.dart';
import 'package:taketray/data/repositories/clips_repository.dart';
import 'package:taketray/domain/models/clip.dart';
import 'package:taketray/domain/models/clip_fingerprint.dart';
import 'package:taketray/features/onboarding/view_models/onboarding_controller.dart';
import 'package:taketray/features/practice_guide/practice_samples.dart';
import 'package:taketray/features/practice_guide/practice_scope.dart';
import 'package:taketray/features/practice_guide/practice_seams.dart';
import 'package:taketray/features/practice_guide/view_models/practice_run.dart';
import 'package:taketray/platform/share_bridge.dart';

import '../../support/fixed_onboarding.dart';
import '../../support/statement_log.dart';
import '../../support/vm_harness.dart';

const MethodChannel _pathProvider = MethodChannel(
  'plugins.flutter.io/path_provider',
);

/// The whole app over a [VmHarness], with a temp folder as the app's cache,
/// for the practice run's tests (Phase 14, D-219).
///
/// - [cache] is what `getApplicationCacheDirectory` answers (the path
///   provider's channel is mocked), so the real thumbnail cache is
///   `<cache>/thumbs` ([realThumbs]) and a run's samples go to
///   `<cache>/practice/` ([practiceFolder]). Both are on the real disk, so a
///   test can see what was written where.
/// - [real] is the person's own container (the harness's database, bridges
///   and clock), under an `UncontrolledProviderScope` the test owns.
/// - [frameworkHandlesBack] records what the app tells Android about Back
///   (`SystemNavigator.setFrameworkHandlesBack`), in order.
/// - `realLog` (of [pump]), when given, records every statement the real
///   database runs.
/// - [share] is the real share bridge, which records its calls.
/// - The real editors fake answers `apps`, which the practice's editors
///   stand-in passes through (read only); any other real editors call still
///   fails the test.
class PracticeHarness {
  PracticeHarness._(this.h, this.cache, this.real, this.share);

  final VmHarness h;

  /// The real share bridge: a fake that records every call.
  final RecordingShareBridge share;
  final Directory cache;
  final ProviderContainer real;

  /// The values the app sent with `SystemNavigator.setFrameworkHandlesBack`.
  final List<bool> frameworkHandlesBack = [];

  Directory get practiceFolder =>
      Directory('${cache.path}/$practiceFolderName');

  Directory get realThumbs => Directory('${cache.path}/thumbs');

  PracticeRunner get runner => real.read(practiceRunnerProvider.notifier);

  PracticeRun? get run => real.read(practiceRunnerProvider);

  /// Pumps the app. [before] runs on the cache folder before the app starts
  /// (a leftover practice folder); [bundle] replaces the app's assets for
  /// the samples' copy; [runner], when given, is the real container's
  /// practice runner (a test's spy on how the run ends). [vm] is a harness
  /// (its database, bridges and clock) that an earlier pump of the same test
  /// used, so a second app start sees what the first one left on the phone
  /// (a kill and a restart); [onboarding] is then the harness's own.
  static Future<PracticeHarness> pump(
    WidgetTester tester, {
    VmHarness? vm,
    OnboardingController Function()? onboarding,
    AssetBundle? bundle,
    void Function(Directory cache)? before,
    StatementLog? realLog,
    PracticeRunner Function()? runner,
  }) async {
    // The practice run opens a second AppDatabase, on purpose.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    addTearDown(
      () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
    );
    final cache = Directory.systemTemp.createTempSync('practice_run_test');
    addTearDown(() {
      if (cache.existsSync()) cache.deleteSync(recursive: true);
    });
    before?.call(cache);
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(_pathProvider, (call) async {
        if (call.method == 'getApplicationCacheDirectory') return cache.path;
        throw MissingPluginException(call.method);
      });
    addTearDown(() => messenger.setMockMethodCallHandler(_pathProvider, null));

    final h =
        vm ??
        VmHarness(
          onboarding: onboarding ?? FixedOnboarding.onboarded,
          database: realLog == null ? null : loggedTestDatabase(realLog),
        );
    h.editors.allow({'apps'});
    final share = RecordingShareBridge();
    final real = ProviderContainer(
      overrides: [
        ...h.overrides,
        shareBridgeProvider.overrideWithValue(share),
        onboardingControllerProvider.overrideWith(h.onboarding),
        if (bundle != null)
          practiceAssetBundleProvider.overrideWithValue(bundle),
        if (runner != null) practiceRunnerProvider.overrideWith(runner),
      ],
    );
    addTearDown(real.dispose);
    final harness = PracticeHarness._(h, cache, real, share);
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.setFrameworkHandlesBack') {
        harness.frameworkHandlesBack.add(call.arguments as bool);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: real, child: const TakeTrayApp()),
    );
    await harness.settle(tester);
    return harness;
  }

  /// Lets the real event loop and a few frames run: drift, file work and
  /// the snacks' entrances. Not `pumpAndSettle`: Shooting mode's card keeps
  /// animating while it is on.
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(_turns);
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.runAsync(_turns);
    await tester.pump();
  }

  /// Starts a run from [from] and lets it show.
  Future<bool> start(
    WidgetTester tester, [
    PracticeFrom from = PracticeFrom.setup,
  ]) async {
    final started = await tester.runAsync(() => runner.start(from));
    await settle(tester);
    return started!;
  }

  /// Ends the run [how] and lets the swap frame and the clean-up run.
  Future<void> end(WidgetTester tester, PracticeEnd how) =>
      waitFor(tester, runner.end(how));

  /// Settles until [work] is done. Not `runAsync(() => work)`: [work] was
  /// started in the test's zone, so it goes on only while the test pumps.
  Future<void> waitFor(WidgetTester tester, Future<void> work) async {
    var done = false;
    unawaited(work.whenComplete(() => done = true));
    for (var i = 0; i < 20 && !done; i++) {
      await settle(tester);
    }
    expect(done, isTrue, reason: 'the work never finished');
    await work;
  }

  /// Puts the five sample copies of the run into the practice reel, as
  /// picked clips (the way Task 9 lands them), and returns their ids.
  Future<List<int>> putSamplesInReel(WidgetTester tester) async {
    final run = this.run!;
    final files = run.container.read(practiceSampleFilesProvider);
    final reelId = run.container.read(practiceReelIdProvider);
    final ids = await tester.runAsync(
      () => run.container.read(clipsRepositoryProvider).addNewClipsToReel(
        reelId,
        [
          for (var k = 0; k < practiceSamples.length; k++)
            NewClip.picker(
              pickerUri: files.uriOf(practiceSamples[k]).toString(),
              fingerprint: ClipFingerprint(
                sizeBytes: 1000 + k,
                durationMs: practiceSamples[k].durationMs,
                dateTakenUtc: DateTime.utc(2026, 12, 1, 9, 0, k),
                displayName: '${practiceSamples[k].name}.mp4',
              ),
              width: 540,
              height: 960,
              mimeType: 'video/mp4',
            ),
        ],
      ),
    );
    await settle(tester);
    return ids!;
  }
}

/// The real event loop, many turns (the harness's `settle`).
Future<void> _turns() => settle();

/// A share bridge that answers nothing and records every call's name.
class RecordingShareBridge implements ShareBridge {
  final List<String> calls = [];

  @override
  Future<String?> sharedText() async {
    calls.add('sharedText');
    return null;
  }

  @override
  Future<bool> finish() async {
    calls.add('finish');
    return false;
  }

  @override
  Future<bool> openReel(int reelId) async {
    calls.add('openReel');
    return false;
  }
}
