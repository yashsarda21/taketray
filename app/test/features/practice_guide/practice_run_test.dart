import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:taketray/core/clock.dart';
import 'package:taketray/data/database/connection.dart';
import 'package:taketray/data/media/thumbnail_cache.dart';
import 'package:taketray/data/repositories/phone_state_repository.dart';
import 'package:taketray/data/repositories/reels_repository.dart';
import 'package:taketray/domain/models/clip.dart';
import 'package:taketray/domain/models/clip_fingerprint.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/domain/models/enums.dart';
import 'package:taketray/features/onboarding/view_models/onboarding_controller.dart';
import 'package:taketray/features/practice_guide/practice_samples.dart';
import 'package:taketray/features/practice_guide/practice_scope.dart';
import 'package:taketray/features/practice_guide/practice_seams.dart';
import 'package:taketray/features/practice_guide/practice_stand_ins.dart';
import 'package:taketray/features/practice_guide/view_models/practice_run.dart';
import 'package:taketray/features/practice_guide/views/practice_done_screen.dart';
import 'package:taketray/features/practice_guide/views/practice_handoff_screen.dart';
import 'package:taketray/features/reels/views/reel_detail_screen.dart';
import 'package:taketray/features/reels/views/reels_screen.dart';
import 'package:taketray/features/reels/views/undo_snacks.dart';
import 'package:taketray/features/settings/views/settings_screen.dart';
import 'package:taketray/features/shell/views/root_messenger.dart';
import 'package:taketray/features/shooting_mode/view_models/shooting_mode_controller.dart';
import 'package:taketray/features/tagging/views/to_tag_screen.dart';
import 'package:taketray/platform/background_bridge.dart';
import 'package:taketray/platform/copy_bridge.dart';
import 'package:taketray/platform/editors_bridge.dart';
import 'package:taketray/platform/files_bridge.dart';
import 'package:taketray/platform/links_bridge.dart';
import 'package:taketray/platform/media_bridge.dart';
import 'package:taketray/platform/share_bridge.dart';
import 'package:taketray/router/app_router.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../support/fixed_onboarding.dart';
import '../../support/statement_log.dart';
import '../../support/test_app.dart';
import '../../support/vm_harness.dart';
import 'practice_support.dart';

const _closed = 'Guide closed. Replay it any time from Settings.';
const _leaveTitle = 'Leave the practice run?';

/// A bundle that refuses the bad take, the way a missing asset fails.
class _BrokenBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) {
    if (key.contains('bad_take')) {
      return Future.error(FlutterError('Unable to load asset: "$key".'));
    }
    return rootBundle.load(key);
  }
}

/// A bundle whose posters wait for [gate] once it is set: a thumbnail load
/// that is still going on when the run ends.
class _GatedPosters extends CachingAssetBundle {
  Completer<void>? gate;
  final Completer<void> asked = Completer<void>();

  @override
  Future<ByteData> load(String key) async {
    final held = gate;
    if (held != null && key.endsWith('.jpg')) {
      if (!asked.isCompleted) asked.complete();
      await held.future;
    }
    return await rootBundle.load(key);
  }
}

/// Onboarding whose Home tip mark fails (an errored read, say).
class _BrokenTip extends FixedOnboarding {
  _BrokenTip() : super(done: true, introPlayed: true, homeTipSeen: false);

  @override
  Future<void> markHomeTipSeen() => Future.error(StateError('no flags'));
}

/// Onboarding whose Home tip mark waits for [gate]: a Finish that is still
/// running.
class _SlowTip extends FixedOnboarding {
  _SlowTip(this.gate)
    : super(done: true, introPlayed: true, homeTipSeen: false);

  final Completer<void> gate;

  @override
  Future<void> markHomeTipSeen() async {
    await gate.future;
    await super.markHomeTipSeen();
  }
}

/// The person's own reel, on the real database.
Future<int> _realReel(
  WidgetTester tester,
  PracticeHarness p,
  String name,
) async {
  final reel = await tester.runAsync(
    () => p.real.read(reelsRepositoryProvider).create(name),
  );
  await p.settle(tester);
  return reel!.id;
}

Future<List<String>> _reelNames(
  WidgetTester tester,
  ProviderContainer container,
) async {
  final reels = await tester.runAsync(
    () => container.read(reelsRepositoryProvider).watchAll().first,
  );
  return [for (final r in reels!) r.name];
}

/// Pumps until [done] holds, letting the real event loop run in between.
Future<void> _until(
  WidgetTester tester,
  PracticeHarness p,
  bool Function() done,
) async {
  // Bounded by real time, not a count of settles (a slow CI machine).
  final limit = DateTime.now().add(const Duration(seconds: 30));
  while (!done() && DateTime.now().isBefore(limit)) {
    await p.settle(tester);
  }
}

void main() {
  testApp('start: the practice Home with "My first reel" and no other reel; '
      'the real reels are not shown', (tester) async {
    final p = await PracticeHarness.pump(tester);
    await _realReel(tester, p, 'Goa');
    expect(find.text('Goa'), findsOneWidget);

    expect(await p.start(tester), isTrue);

    expect(find.byType(ReelsScreen), findsOneWidget);
    expect(find.text('My first reel'), findsOneWidget);
    expect(find.text('Goa'), findsNothing);
    final reels = await tester.runAsync(
      () => p.run!.container.read(reelsRepositoryProvider).watchAll().first,
    );
    expect(
      [for (final r in reels!) (r.name, r.status)],
      [('My first reel', ReelStatus.collecting)],
    );
    expect(p.run!.from, PracticeFrom.setup);
    expect([
      for (final f in p.practiceFolder.listSync()) f.uri.pathSegments.last,
    ], unorderedEquals([for (final s in practiceSamples) '${s.name}.mp4']));
  });

  testApp('the practice container has no parent: reelsRepositoryProvider '
      'reads the memory database', (tester) async {
    final p = await PracticeHarness.pump(tester);
    await _realReel(tester, p, 'Goa');
    await p.start(tester);
    final practice = p.run!.container;

    expect(
      identical(practice.read(appDatabaseProvider), p.h.media.db),
      isFalse,
    );
    expect(await _reelNames(tester, practice), ['My first reel']);
    await tester.runAsync(
      () => practice.read(reelsRepositoryProvider).create('Practice two'),
    );

    expect(
      await _reelNames(tester, practice),
      unorderedEquals(['My first reel', 'Practice two']),
    );
    expect(await _reelNames(tester, p.real), ['Goa']);
  });

  testApp('practice Shooting mode on: the memory database is on; the real one '
      'is unchanged; no access or notification ask', (tester) async {
    final p = await PracticeHarness.pump(tester);
    await p.start(tester);
    final mediaCalls = p.h.bridge.calls.length;
    final backgroundCalls = p.h.background.calls.length;

    await tester.tap(
      find.descendant(
        of: find.byType(TtShootingModeCard),
        matching: find.byType(TtSwitch),
      ),
    );
    await p.settle(tester);
    await p.settle(tester);

    final practice = p.run!.container;
    final inPractice = await tester.runAsync(
      () => practice.read(phoneStateRepositoryProvider).loadShooting(),
    );
    final inReal = await tester.runAsync(
      () => p.real.read(phoneStateRepositoryProvider).loadShooting(),
    );
    expect(inPractice!.on, isTrue);
    expect(inReal!.on, isFalse);
    expect(
      tester.widget<TtShootingModeCard>(find.byType(TtShootingModeCard)).on,
      isTrue,
    );
    final newMedia = p.h.bridge.calls.sublist(mediaCalls);
    expect(newMedia, isNot(contains('requestAccess')));
    expect(newMedia, isNot(contains('volumes')));
    expect(newMedia, isNot(contains('videosAddedAfter')));
    expect(
      p.h.background.calls.sublist(backgroundCalls),
      isNot(contains('requestNotificationAccess')),
    );
    final stand = practice.read(mediaBridgeProvider) as PracticeMediaBridge;
    expect(stand.refused, isEmpty);
  });

  testApp('practice thumbnails are written only under the practice folder; '
      'the real cache folder is untouched', (tester) async {
    final p = await PracticeHarness.pump(tester);
    await p.start(tester);
    final thumbs = Directory('${p.practiceFolder.path}/thumbs');

    await p.putSamplesInReel(tester);
    bool written() =>
        thumbs.existsSync() &&
        thumbs.listSync().any((f) => f.path.endsWith('.jpg'));
    await _until(tester, p, written);

    expect(written(), isTrue, reason: 'the cover is cached in practice');
    expect(
      p.realThumbs.existsSync()
          ? p.realThumbs.listSync()
          : const <FileSystemEntity>[],
      isEmpty,
    );
  });

  for (final how in [PracticeEnd.skip, PracticeEnd.finish]) {
    testApp('a thumbnail load still going on when the run ends ($how): the '
        'folder is gone after the end, and the late picture does not make it '
        'again', (tester) async {
      final bundle = _GatedPosters();
      final p = await PracticeHarness.pump(tester, bundle: bundle);
      await p.start(tester);
      final run = p.run!;
      final files = run.container.read(practiceSampleFilesProvider);
      final cache = await tester.runAsync(
        () => run.container.read(thumbnailCacheProvider.future),
      );
      final sample = practiceSamples.first;
      final clip = Clip(
        id: 1,
        source: ClipSource.picker,
        pickerUri: files.uriOf(sample).toString(),
        fingerprint: ClipFingerprint(
          sizeBytes: 1,
          durationMs: sample.durationMs,
          dateTakenUtc: DateTime.utc(2026),
          displayName: '${sample.name}.mp4',
        ),
        width: practiceSampleWidth,
        height: practiceSampleHeight,
        mimeType: practiceSampleMimeType,
        firstSeenAt: DateTime.utc(2026, 5, 2),
        missing: false,
      );
      bundle.gate = Completer<void>();
      final loading = cache!.load(clip, 100);
      await p.waitFor(tester, bundle.asked.future);

      // The run ends while the load waits for its picture.
      var ended = false;
      final ending = p.runner.end(how).whenComplete(() => ended = true);
      await p.settle(tester);
      // The picture arrives: the end has either not deleted yet (it waited)
      // or the load must write nothing.
      bundle.gate!.complete();
      await p.waitFor(tester, ending);
      await p.waitFor(tester, loading);
      await p.settle(tester);
      await p.settle(tester);

      expect(ended, isTrue);
      expect(p.run, isNull);
      expect(
        p.practiceFolder.existsSync(),
        isFalse,
        reason: 'a late write made the folder again',
      );
    });
  }

  testApp('a snack shown in practice is gone at once: no SnackBar in the '
      'tree', (tester) async {
    final p = await PracticeHarness.pump(tester);
    await p.start(tester);
    final context = tester.element(find.byType(ReelsScreen));

    ReelSnacks.of(context).show('Created My first reel');
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Hello')));
    await tester.pump();

    expect(find.byType(SnackBar), findsNothing);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Hello'), findsNothing);
  });

  testApp('Back on the practice Home opens Leave and Android is told Flutter '
      'handles Back', (tester) async {
    final p = await PracticeHarness.pump(tester);
    await p.start(tester);

    expect(p.frameworkHandlesBack, isNotEmpty);
    expect(p.frameworkHandlesBack.last, isTrue);

    final handled = await tester.binding.handlePopRoute();
    await p.settle(tester);

    expect(handled, isTrue);
    expect(find.text(_leaveTitle), findsOneWidget);
    expect(
      find.text(
        'The practice reel and clips will be cleared. You can replay the guide '
        'from Settings.',
      ),
      findsOneWidget,
    );
    expect(find.text('Keep going'), findsOneWidget);
    expect(find.text('Leave'), findsOneWidget);
    expect(p.run, isNotNull);
    expect(p.run!.container.read(practiceLeavingProvider), isTrue);
  });

  testApp('Back over the editor sheet opens Leave; the sheet stays', (
    tester,
  ) async {
    final p = await PracticeHarness.pump(tester);
    await p.start(tester);
    await p.putSamplesInReel(tester);
    final reelId = p.run!.container.read(practiceReelIdProvider);
    p.run!.router.go(Routes.reel(reelId));
    await p.settle(tester);
    await tester.tap(find.text('Edit video'));
    await p.settle(tester);
    expect(find.text('CapCut'), findsOneWidget);

    expect(await tester.binding.handlePopRoute(), isTrue);
    await p.settle(tester);

    expect(find.text(_leaveTitle), findsOneWidget);
    expect(find.text('CapCut'), findsOneWidget);
    expect(find.byType(ReelDetailScreen), findsOneWidget);
  });

  testApp('Back again closes Leave; Keep going closes it; the beat is '
      'unchanged', (tester) async {
    final p = await PracticeHarness.pump(tester);
    await p.start(tester);
    final run = p.run!;
    String location() =>
        run.router.routerDelegate.currentConfiguration.uri.toString();
    expect(location(), Routes.reels);

    await tester.binding.handlePopRoute();
    await p.settle(tester);
    expect(find.text(_leaveTitle), findsOneWidget);
    expect(await tester.binding.handlePopRoute(), isTrue);
    await p.settle(tester);

    expect(find.text(_leaveTitle), findsNothing);
    expect(run.container.read(practiceLeavingProvider), isFalse);
    expect(p.run, same(run));
    expect(location(), Routes.reels);

    await tester.binding.handlePopRoute();
    await p.settle(tester);
    await tester.tap(find.text('Keep going'));
    await p.settle(tester);

    expect(find.text(_leaveTitle), findsNothing);
    expect(run.container.read(practiceLeavingProvider), isFalse);
    expect(p.run, same(run));
    expect(location(), Routes.reels);
    expect(find.text('My first reel'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testApp('a tap outside Leave closes it: the run goes on where it was '
      '(T7-M3)', (tester) async {
    final p = await PracticeHarness.pump(tester);
    await p.start(tester);
    final run = p.run!;
    await tester.binding.handlePopRoute();
    await p.settle(tester);
    expect(find.text(_leaveTitle), findsOneWidget);

    // On the barrier, well away from the dialog.
    await tester.tapAt(const Offset(4, 4));
    await p.settle(tester);

    expect(find.text(_leaveTitle), findsNothing);
    expect(run.container.read(practiceLeavingProvider), isFalse);
    expect(p.run, same(run));
    expect(
      run.router.routerDelegate.currentConfiguration.uri.toString(),
      Routes.reels,
    );
    expect(find.byType(SnackBar), findsNothing);
    // And Back still asks again.
    await tester.binding.handlePopRoute();
    await p.settle(tester);
    expect(find.text(_leaveTitle), findsOneWidget);
  });

  testApp('Leave from setup: the real Home, "Guide closed. Replay it any time '
      'from Settings."', (tester) async {
    final p = await PracticeHarness.pump(tester);
    await _realReel(tester, p, 'Goa');
    await p.start(tester);

    await tester.binding.handlePopRoute();
    await p.settle(tester);
    await tester.tap(find.text('Leave'));
    await _until(tester, p, () => find.text(_closed).evaluate().isNotEmpty);

    expect(p.run, isNull);
    expect(find.byType(ReelsScreen), findsOneWidget);
    expect(find.text('Goa'), findsOneWidget);
    expect(find.text('My first reel'), findsNothing);
    expect(find.text(_closed), findsOneWidget);
    // The snack shows before the clean-up (which first ends the run's
    // thumbnail writes), so the folder is waited for.
    await p.untilEnded(tester);
    expect(p.practiceFolder.existsSync(), isFalse);
  });

  testApp('skip from settings: the real Settings again, with the snack', (
    tester,
  ) async {
    final p = await PracticeHarness.pump(tester);
    p.real.read(appRouterProvider).go(Routes.settings);
    await p.settle(tester);
    await p.start(tester, PracticeFrom.settings);
    expect(find.text('My first reel'), findsOneWidget);
    expect(find.byType(SettingsScreen), findsNothing);

    unawaited(
      p.run!.container.read(practiceEnderProvider).end(PracticeEnd.skip),
    );
    await _until(tester, p, () => find.text(_closed).evaluate().isNotEmpty);

    expect(p.run, isNull);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text(_closed), findsOneWidget);
  });

  testApp('finish: the real Home, no snack, homeTipSeen marked', (
    tester,
  ) async {
    final p = await PracticeHarness.pump(
      tester,
      onboarding: () =>
          FixedOnboarding(done: true, introPlayed: true, homeTipSeen: false),
    );
    p.real.read(appRouterProvider).go(Routes.settings);
    await p.settle(tester);
    await p.start(tester, PracticeFrom.settings);

    unawaited(
      p.run!.container.read(practiceEnderProvider).end(PracticeEnd.finish),
    );
    await _until(tester, p, () => p.run == null);
    await p.settle(tester);

    expect(find.byType(ReelsScreen), findsOneWidget);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(find.text('My first reel'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(
      p.real.read(onboardingControllerProvider).value!.homeTipSeen,
      isTrue,
    );
  });

  testApp('every row of the override table: the practice container gets the '
      'practice value, never the real one', (tester) async {
    final p = await PracticeHarness.pump(tester);
    await p.start(tester);
    final run = p.run!;
    final c = run.container;

    final rows = <String, bool Function()>{
      'appDatabase': () =>
          !identical(c.read(appDatabaseProvider), p.h.media.db),
      'clock': () =>
          identical(c.read(clockProvider), p.real.read(clockProvider)),
      'mediaBridge': () => c.read(mediaBridgeProvider) is PracticeMediaBridge,
      'editorsBridge': () =>
          c.read(editorsBridgeProvider) is PracticeEditorsBridge,
      'backgroundBridge': () =>
          c.read(backgroundBridgeProvider) is PracticeBackgroundBridge,
      'copyBridge': () => c.read(copyBridgeProvider) is PracticeCopyBridge,
      'filesBridge': () => c.read(filesBridgeProvider) is PracticeFilesBridge,
      'linksBridge': () => c.read(linksBridgeProvider) is PracticeLinksBridge,
      'shareBridge': () => c.read(shareBridgeProvider) is PracticeShareBridge,
      'shootingModeController': () =>
          c.read(shootingModeControllerProvider.notifier)
              is PracticeShootingModeController,
      'onboardingController': () =>
          c.read(onboardingControllerProvider.notifier) is PracticeOnboarding,
      'rootMessengerKey': () =>
          identical(c.read(rootMessengerKeyProvider), run.messengerKey),
      'appRouter': () =>
          identical(c.read(appRouterProvider), run.router) &&
          run.router.configuration.routes.whereType<GoRoute>().any(
            (r) => r.path == Routes.practiceDone,
          ),
      'practiceMode': () => c.read(practiceModeProvider),
      'practiceReelId': () => c.read(practiceReelIdProvider) > 0,
      'practiceExit': () => c.read(practiceExitProvider) == p.runner.end,
      'practiceSampleFiles': () =>
          c.read(practiceSampleFilesProvider).folder.path ==
          p.practiceFolder.path,
      'practiceHandOff': () => c.read(practiceHandOffProvider) != null,
      'practiceRunner': () =>
          c.read(practiceRunnerProvider.notifier).runtimeType != PracticeRunner,
    };
    final wrong = [
      for (final MapEntry(:key, :value) in rows.entries)
        if (!value()) key,
    ];
    expect(wrong, isEmpty, reason: 'rows not overridden');

    // The thumbnail cache: the samples' covers land in the practice folder,
    // never in the real one.
    await p.putSamplesInReel(tester);
    final thumbs = Directory('${p.practiceFolder.path}/thumbs');
    bool written() =>
        thumbs.existsSync() &&
        thumbs.listSync().any((f) => f.path.endsWith('.jpg'));
    await _until(tester, p, written);
    expect(written(), isTrue, reason: 'thumbnailCache not overridden');
    expect(
      p.realThumbs.existsSync()
          ? p.realThumbs.listSync()
          : const <FileSystemEntity>[],
      isEmpty,
    );
    // A Replay inside the practice starts nothing.
    expect(
      await tester.runAsync(
        () => c
            .read(practiceRunnerProvider.notifier)
            .start(PracticeFrom.settings),
      ),
      isFalse,
    );
    expect(p.run, same(run));
    // The onboarding flags are all set, and a mark writes nothing.
    final flags = await tester.runAsync(
      () => c.read(onboardingControllerProvider.future),
    );
    expect(
      flags,
      const OnboardingFlags(
        done: true,
        introPlayed: true,
        homeTipSeen: true,
        practiceGuideOffered: true,
      ),
    );
  });

  testApp('a finish whose tip mark fails still swaps back to the real Home and '
      'clears the practice', (tester) async {
    final logs = captureLogs();
    final p = await PracticeHarness.pump(tester, onboarding: _BrokenTip.new);
    p.real.read(appRouterProvider).go(Routes.settings);
    await p.settle(tester);
    await p.start(tester, PracticeFrom.settings);
    final run = p.run!;

    await p.waitFor(tester, p.runner.end(PracticeEnd.finish));

    expect(p.run, isNull);
    expect(find.text('My first reel'), findsNothing);
    expect(find.byType(ReelsScreen), findsOneWidget);
    expect(() => run.container.read(practiceModeProvider), throwsStateError);
    expect(p.practiceFolder.existsSync(), isFalse);
    expect(
      logs.where(
        (r) =>
            r.loggerName == 'practiceRun' && r.message.contains('StateError'),
      ),
      hasLength(1),
    );
    // And a new run can start.
    expect(await p.start(tester), isTrue);
  });

  testApp('end: the container and router are disposed after the swap frame; '
      'the practice folder is gone', (tester) async {
    final p = await PracticeHarness.pump(tester);
    await p.start(tester);
    final run = p.run!;
    final db = run.container.read(appDatabaseProvider);

    final ending = p.runner.end(PracticeEnd.skip);

    // The app shows the real router at once...
    expect(p.run, isNull);
    // ...but the practice is still alive until that frame is drawn.
    expect(run.container.read(practiceModeProvider), isTrue);
    expect(
      ChangeNotifier.debugAssertNotDisposed(run.router.routerDelegate),
      isTrue,
    );
    await tester.pump();
    expect(find.text('My first reel'), findsNothing);
    expect(find.byType(ReelsScreen), findsOneWidget);
    await p.waitFor(tester, ending);

    expect(tester.takeException(), isNull);
    expect(() => run.container.read(practiceModeProvider), throwsStateError);
    expect(
      () => ChangeNotifier.debugAssertNotDisposed(run.router.routerDelegate),
      throwsFlutterError,
    );
    expect(p.practiceFolder.existsSync(), isFalse);
    final afterClose = await tester.runAsync(() async {
      try {
        await db.customSelect('SELECT 1').get();
        return 'open';
      } on Object {
        return 'closed';
      }
    });
    expect(afterClose, 'closed');
  });

  testApp('end twice: one snack, one dispose', (tester) async {
    final p = await PracticeHarness.pump(tester);
    final logs = captureLogs();
    await p.start(tester);

    final first = p.runner.end(PracticeEnd.skip);
    final second = p.runner.end(PracticeEnd.skip);
    await p.waitFor(tester, Future.wait([first, second]));
    await _until(tester, p, () => find.text(_closed).evaluate().isNotEmpty);

    expect(find.text(_closed), findsOneWidget);
    expect(
      logs.where((r) => r.message.startsWith('The practice run ended')),
      hasLength(1),
    );
    // No second snack waits behind the first.
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.text(_closed), findsNothing);
  });

  testApp('start while a run is on: false, nothing new', (tester) async {
    final p = await PracticeHarness.pump(tester);
    final both = await tester.runAsync(
      () => Future.wait([
        p.runner.start(PracticeFrom.setup),
        p.runner.start(PracticeFrom.settings),
      ]),
    );
    await p.settle(tester);
    expect(both, [true, false]);
    final run = p.run!;
    expect(run.from, PracticeFrom.setup);

    expect(await p.start(tester, PracticeFrom.settings), isFalse);

    expect(p.run, same(run));
    expect(await _reelNames(tester, run.container), ['My first reel']);
    expect(find.text('My first reel'), findsOneWidget);
    expect(p.practiceFolder.listSync(), hasLength(practiceSamples.length));
  });

  testApp('a sample copy that fails: start is false; no folder, no container, '
      'the real Home stays', (tester) async {
    final p = await PracticeHarness.pump(tester, bundle: _BrokenBundle());
    final logs = captureLogs();
    await _realReel(tester, p, 'Goa');

    expect(await p.start(tester), isFalse);

    expect(p.run, isNull);
    expect(p.practiceFolder.existsSync(), isFalse);
    expect(find.byType(UncontrolledProviderScope), findsOneWidget);
    expect(find.text('Goa'), findsOneWidget);
    expect(find.text('My first reel'), findsNothing);
    final warnings = [
      for (final r in logs)
        if (r.loggerName == 'practiceRun') r.message,
    ];
    expect(warnings, hasLength(1));
    expect(warnings.single, contains('PracticeSamplesUnavailable'));
    expect(warnings.single, isNot(contains('/')));
    // And it can start once the samples are there again.
  });

  testApp('a failed read of the cache folder is not kept: the next start '
      'reads it again and the guide starts (T7-M5)', (tester) async {
    final p = await PracticeHarness.pump(tester);
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'no-folder');
      });
    // The folder was read at app start; read it fresh, as a first start does.
    p.real.invalidate(practiceCacheDirProvider);

    expect(await p.start(tester), isFalse);
    expect(p.run, isNull);

    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getApplicationCacheDirectory') return p.cache.path;
      throw MissingPluginException(call.method);
    });
    expect(await p.start(tester), isTrue);
    expect(p.run, isNotNull);
  });

  testApp('app start sweeps a leftover practice folder', (tester) async {
    late File leftover;
    late File sibling;
    final p = await PracticeHarness.pump(
      tester,
      before: (cache) {
        leftover = File('${cache.path}/practice/street.mp4')
          ..createSync(recursive: true)
          ..writeAsStringSync('old run');
        sibling = File('${cache.path}/other/keep.txt')
          ..createSync(recursive: true)
          ..writeAsStringSync('keep');
      },
    );
    await _until(tester, p, () => !p.practiceFolder.existsSync());

    expect(leftover.existsSync(), isFalse);
    expect(p.practiceFolder.existsSync(), isFalse);
    expect(sibling.readAsStringSync(), 'keep');
  });

  testApp('a push onto the real router during the guide shows after the guide '
      'ends', (tester) async {
    final p = await PracticeHarness.pump(tester);
    final goa = await _realReel(tester, p, 'Goa');
    await p.start(tester);

    unawaited(p.real.read(appRouterProvider).push(Routes.reel(goa)));
    await p.settle(tester);
    expect(find.byType(ReelDetailScreen), findsNothing);
    expect(find.text('My first reel'), findsOneWidget);

    await p.end(tester, PracticeEnd.skip);

    expect(find.byType(ReelDetailScreen), findsOneWidget);
    expect(find.text('Goa'), findsWidgets);
    expect(find.text('My first reel'), findsNothing);
  });
  testApp('Back while a Finish is running opens no Leave dialog, and the '
      'Finish completes (R-M3)', (tester) async {
    final gate = Completer<void>();
    final p = await PracticeHarness.pump(
      tester,
      onboarding: () => _SlowTip(gate),
    );
    p.real.read(appRouterProvider).go(Routes.settings);
    await p.settle(tester);
    await p.start(tester, PracticeFrom.settings);
    final run = p.run!;

    // Finish is under way: it waits for the tip mark.
    final finishing = run.container
        .read(practiceEnderProvider)
        .end(PracticeEnd.finish);
    await p.settle(tester);
    expect(p.run, same(run));

    expect(await tester.binding.handlePopRoute(), isTrue);
    await p.settle(tester);
    expect(find.text(_leaveTitle), findsNothing);
    expect(run.container.read(practiceLeavingProvider), isFalse);

    gate.complete();
    await p.waitFor(tester, finishing);
    expect(p.run, isNull);
    expect(find.byType(ReelsScreen), findsOneWidget);
    expect(find.text(_leaveTitle), findsNothing);
    expect(p.practiceFolder.existsSync(), isFalse);
    expect(tester.takeException(), isNull);
  });

  testApp('a push onto the real router during the guide shows after a '
      'Finish too (R-M1)', (tester) async {
    final p = await PracticeHarness.pump(tester);
    final goa = await _realReel(tester, p, 'Goa');
    await p.start(tester);

    unawaited(p.real.read(appRouterProvider).push(Routes.reel(goa)));
    await p.settle(tester);
    expect(find.byType(ReelDetailScreen), findsNothing);

    await p.end(tester, PracticeEnd.finish);

    expect(find.byType(ReelDetailScreen), findsOneWidget);
    expect(find.text('Goa'), findsWidgets);
    expect(find.text('My first reel'), findsNothing);
  });

  testApp('a notification tap (a go to another screen) during the guide '
      'shows after a Finish from Settings (R-M1)', (tester) async {
    final p = await PracticeHarness.pump(tester);
    p.real.read(appRouterProvider).go(Routes.settings);
    await p.settle(tester);
    await p.start(tester, PracticeFrom.settings);

    // The To tag reminder's tap: the real router goes to To tag.
    p.real.read(appRouterProvider).go(Routes.toTag);
    await p.settle(tester);
    expect(find.byType(SettingsScreen), findsNothing);

    await p.end(tester, PracticeEnd.finish);

    expect(find.byType(ToTagScreen), findsOneWidget);
    expect(find.byType(ReelsScreen), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  testApp('a Finish with nothing arrived still goes to the real Home, from '
      'setup too (R-M1)', (tester) async {
    final p = await PracticeHarness.pump(tester);
    await _realReel(tester, p, 'Goa');
    await p.start(tester);

    await p.end(tester, PracticeEnd.finish);

    expect(find.byType(ReelsScreen), findsOneWidget);
    expect(find.text('Goa'), findsOneWidget);
    expect(find.text('My first reel'), findsNothing);
  });

  testApp('the practice router: its two pages, and an unknown location or a '
      'hand-off for no editor goes to Reels', (tester) async {
    final p = await PracticeHarness.pump(tester);
    await p.start(tester);
    final router = p.run!.router;
    String location() =>
        router.routerDelegate.currentConfiguration.uri.toString();

    router.go(Routes.practiceSendOf(EditorPick.vn));
    await p.settle(tester);
    expect(find.byType(PracticeHandoffScreen), findsOneWidget);
    router.go(Routes.practiceDone);
    await p.settle(tester);
    expect(find.byType(PracticeDoneScreen), findsOneWidget);

    router.go('${Routes.practiceSend}?editor=imovie');
    await p.settle(tester);
    expect(location(), Routes.reels);
    router.go('/welcome');
    await p.settle(tester);
    expect(location(), Routes.reels);
    expect(find.text('My first reel'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testApp('isolation: a practice run next to the real app reads and writes '
      'nothing of the real database, and its end leaves no trace', (
    tester,
  ) async {
    final log = StatementLog();
    final p = await PracticeHarness.pump(tester, realLog: log);
    await _realReel(tester, p, 'Goa');
    await p.start(tester);
    log.clear();
    final mediaCalls = p.h.bridge.calls.length;
    final otherCalls = (
      background: p.h.background.calls.length,
      editors: List.of(p.h.editors.calls),
      copy: List.of(p.h.copy.calls),
      files: p.h.files.calls.length,
      links: p.h.links.opened.length,
      share: p.share.calls.length,
    );

    // What a practice run writes: Shooting mode, the samples in the reel
    // (and their thumbnails), and a reel.
    await tester.tap(
      find.descendant(
        of: find.byType(TtShootingModeCard),
        matching: find.byType(TtSwitch),
      ),
    );
    await p.settle(tester);
    await p.putSamplesInReel(tester);
    final practice = p.run!.container;
    await tester.runAsync(
      () => practice.read(reelsRepositoryProvider).create('Practice two'),
    );
    await p.settle(tester);
    // Every tab of the practice: To tag and Settings read the bridges.
    for (final tab in [Routes.toTag, Routes.settings, Routes.reels]) {
      p.run!.router.go(tab);
      await p.settle(tester);
    }

    expect(log.writes, isEmpty, reason: 'a practice write reached the real db');
    expect(log.selects, isEmpty, reason: 'the practice read the real db');
    // The only real bridge calls are the read-only zone reads.
    expect(
      p.h.bridge.calls.sublist(mediaCalls).toSet().difference({
        'currentZoneId',
        'zoneOffsetsMs',
      }),
      isEmpty,
    );

    // No other real bridge was called (the editors' `apps` is read only).
    expect(p.h.background.calls, hasLength(otherCalls.background));
    expect(
      p.h.editors.calls.skip(otherCalls.editors.length).toSet().difference({
        'apps',
      }),
      isEmpty,
    );
    expect(p.h.copy.calls, otherCalls.copy);
    expect(p.h.files.calls, hasLength(otherCalls.files));
    expect(p.h.links.opened, hasLength(otherCalls.links));
    expect(p.share.calls, hasLength(otherCalls.share));

    await p.end(tester, PracticeEnd.skip);
    expect(await _reelNames(tester, p.real), ['Goa']);
    final shooting = await tester.runAsync(
      () => p.real.read(phoneStateRepositoryProvider).loadShooting(),
    );
    expect(shooting!.on, isFalse);
    expect(p.practiceFolder.existsSync(), isFalse);
  });
}
