import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/app.dart';
import 'package:taketray/data/database/app_database.dart';
import 'package:taketray/data/database/connection.dart';
import 'package:taketray/data/media/thumbnail_cache.dart';
import 'package:taketray/data/repositories/clips_repository.dart';
import 'package:taketray/data/repositories/edit_sessions_repository.dart';
import 'package:taketray/data/repositories/reels_repository.dart';
import 'package:taketray/data/repositories/references_repository.dart';
import 'package:taketray/domain/models/clip.dart';
import 'package:taketray/domain/models/clip_fingerprint.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/domain/rules/media_clip.dart';
import 'package:taketray/features/onboarding/view_models/onboarding_controller.dart';
import 'package:taketray/features/practice_guide/practice_samples.dart';
import 'package:taketray/features/practice_guide/practice_scope.dart';
import 'package:taketray/features/practice_guide/practice_seams.dart';
import 'package:taketray/features/practice_guide/practice_stand_ins.dart';
import 'package:taketray/features/practice_guide/view_models/practice_beats.dart';
import 'package:taketray/features/practice_guide/view_models/practice_guide_controller.dart';
import 'package:taketray/features/practice_guide/view_models/practice_run.dart';
import 'package:taketray/platform/background_bridge.dart';
import 'package:taketray/platform/copy_bridge.dart';
import 'package:taketray/platform/editors_bridge.dart';
import 'package:taketray/platform/files_bridge.dart';
import 'package:taketray/platform/links_bridge.dart';
import 'package:taketray/platform/media_bridge.dart';
import 'package:taketray/platform/share_bridge.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../support/fake_media_bridge.dart';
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
  PracticeHarness._(this.h, this.cache, this.real, this.share, [this.realFile]);

  final VmHarness h;

  /// The real share bridge: a fake that records every call.
  final RecordingShareBridge share;
  final Directory cache;
  final ProviderContainer real;

  /// The real database's file, in a harness [withRealData] made; null
  /// otherwise (the real database is then in memory).
  final File? realFile;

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
  /// (a kill and a restart); [onboarding] is then the harness's own. [cache]
  /// is an app cache folder an earlier pump of the test made (the same
  /// phone), instead of a new one. [realFile] is the file [vm]'s database is
  /// on, when it is one ([withRealData]).
  static Future<PracticeHarness> pump(
    WidgetTester tester, {
    VmHarness? vm,
    Directory? cache,
    File? realFile,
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
    final folder =
        cache ?? Directory.systemTemp.createTempSync('practice_run_test');
    // The run's thumbnail caches, so the tear-down can wait for their writes
    // (see [_quiesce]).
    final caches = <ThumbnailCache>[];
    if (cache == null) {
      addTearDown(() => _removeFolder(tester, folder));
    }
    before?.call(folder);
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(_pathProvider, (call) async {
        if (call.method == 'getApplicationCacheDirectory') return folder.path;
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
    real.listen<PracticeRun?>(practiceRunnerProvider, (_, run) {
      if (run == null) return;
      // Resolved by the time a tile asks for a thumbnail, so a write that is
      // running has its cache here. A cache that never resolved never wrote.
      unawaited(
        run.container
            .read(thumbnailCacheProvider.future)
            .then(caches.add, onError: (Object _) {}),
      );
    });
    final harness = PracticeHarness._(h, folder, real, share, realFile);
    // Registered after the folder's tear-down, so it runs before it.
    addTearDown(() => harness._quiesce(tester, caches));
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
  ///
  /// [shortenedBy] (less than 100 ms) is taken off the first 100 ms step, for
  /// [untilEnded].
  Future<void> settle(
    WidgetTester tester, {
    Duration shortenedBy = Duration.zero,
  }) async {
    await tester.runAsync(_turns);
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await tester.pump(
        i == 0
            ? const Duration(milliseconds: 100) - shortenedBy
            : const Duration(milliseconds: 100),
      );
    }
    await tester.runAsync(_turns);
    await tester.pump();
  }

  /// Ends the file work the run's thumbnail loads may still be doing when a
  /// test is over, before the cache folder is deleted ([_removeFolder]).
  ///
  /// A run's thumbnails are written to `<cache>/practice/thumbs` by loads
  /// that were started in the test's zone. Their steps (create the folder,
  /// write the temp file, rename it) each wait for the real disk, then for
  /// the next pump to go on, so a test that ends mid-load leaves one under
  /// way, with a disk call in flight on another thread. Deleting the folder
  /// then puts a file into the folder being deleted ("Directory not empty"),
  /// or makes the folder again afterwards. So the loads are pumped until
  /// they are done, as [waitFor] does for any work of the test.
  Future<void> _quiesce(
    WidgetTester tester,
    List<ThumbnailCache> caches,
  ) async {
    // A load starts from a tile, and the tree is gone by now, so one round
    // ends them all; the loop is for a cache that was added meanwhile.
    for (var round = 0; round < 3; round++) {
      final waiting = [...caches];
      await waitFor(tester, Future.wait([for (final c in waiting) c.idle()]));
      if (waiting.length == caches.length) break;
    }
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
    // Bounded by real time, not a count of settles: a slow CI machine can
    // take several seconds over the run's file work.
    final limit = DateTime.now().add(const Duration(seconds: 30));
    while (!done && DateTime.now().isBefore(limit)) {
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
              width: practiceSampleWidth,
              height: practiceSampleHeight,
              mimeType: practiceSampleMimeType,
            ),
        ],
      ),
    );
    await settle(tester);
    return ids!;
  }

  // ---------------------------------------------------------------------
  // Real data (Task 11, D-223): the person's own database is a file.

  /// The whole app over a real `AppDatabase(NativeDatabase(File))` in a
  /// temp folder, opened as the app opens it (WAL), and seeded with a
  /// person's own data ([seedRealData]): 3 reels, 12 clips (2 in To tag, 1
  /// skipped), an edit session, references and real Shooting mode on. The
  /// phone has CapCut, Instagram Edits and VN. The first-launch flags are a
  /// [RecordingOnboarding]'s: setup has just ended, so Home shows the start
  /// card.
  ///
  /// [restartOf] is a harness of the same test whose app was [kill]ed: the
  /// app starts again on the same file, phone and cache folder, with no new
  /// seed, the guide offered and Home's tip not seen.
  static Future<PracticeHarness> withRealData(
    WidgetTester tester, {
    PracticeHarness? restartOf,
  }) async {
    final File file;
    if (restartOf == null) {
      final folder = Directory.systemTemp.createTempSync('practice_real_db');
      addTearDown(() {
        if (folder.existsSync()) folder.deleteSync(recursive: true);
      });
      file = File('${folder.path}/taketray.sqlite');
    } else {
      file = restartOf.realFile!;
    }
    final h = VmHarness(
      database: openRealDatabase(file),
      bridge: restartOf?.h.bridge,
      onboarding: restartOf == null
          ? RecordingOnboarding.new
          : () => FixedOnboarding(
              done: true,
              introPlayed: true,
              homeTipSeen: false,
            ),
    );
    if (restartOf == null) await tester.runAsync(() => seedRealData(h));
    h.editors.installed = {
      for (final editor in EditorApp.values) editor.packageName: true,
    };
    // A picture an earlier test of the file decoded is still in Flutter's
    // image cache, under the same key, and would never be asked of the
    // thumbnail cache: start this phone with none.
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    final p = await pump(
      tester,
      vm: h,
      cache: restartOf?.cache,
      realFile: file,
    );
    // The real Home writes its thumbnails (the reels' covers, Shooting
    // mode's newest clip) a moment after it shows: wait until the cache
    // folder holds them and stops changing, so a listing taken now is the
    // one to compare with.
    var last = p.cacheListing();
    for (var i = 0; i < 20; i++) {
      await p.settle(tester);
      final now = p.cacheListing();
      final thumbs = now.where(
        (e) => e.startsWith('thumbs/') && e.endsWith('B)'),
      );
      if (thumbs.isNotEmpty && listEquals(now, last)) break;
      last = now;
    }
    return p;
  }

  /// The first-launch flags of the real app, when [withRealData] made it.
  RecordingOnboarding get realOnboarding =>
      real.read(onboardingControllerProvider.notifier) as RecordingOnboarding;

  /// The real database file's bytes, after its WAL was checkpointed into it
  /// and truncated (F22), so a write that still sits in the `-wal` file is
  /// not missed and a file that only differs by its WAL is not a change.
  /// Run it with `tester.runAsync`.
  Future<Uint8List> realDatabaseBytes() async {
    await _checkpoint();
    return await realFile!.readAsBytes();
  }

  /// The real database's `-wal` file after the same checkpoint: empty when
  /// every write is in the main file (none when the file is not there).
  Future<Uint8List> realWalBytes() async {
    await _checkpoint();
    final wal = File('${realFile!.path}-wal');
    return wal.existsSync() ? await wal.readAsBytes() : Uint8List(0);
  }

  Future<void> _checkpoint() async {
    final rows = await h.media.db
        .customSelect('PRAGMA wal_checkpoint(TRUNCATE)')
        .get();
    // busy, log frames, checkpointed frames: busy must be 0, or the WAL
    // was not folded in.
    expect(rows.single.data.values.first, 0, reason: 'the checkpoint was busy');
  }

  /// Every table of the real database, each row as a column map, in rowid
  /// order; plus the schema (`(schema)`) and `PRAGMA user_version`
  /// (`(user_version)`). The main assertion of "byte-identical" (D-223).
  /// Run it with `tester.runAsync`.
  Future<Map<String, List<Map<String, Object?>>>> realDump() =>
      dumpDatabase(h.media.db);

  /// Every file and folder under the app's cache folder, as paths relative
  /// to it, sorted (with each file's size), so a listing taken before a run
  /// can be compared with one taken after.
  List<String> cacheListing() {
    final root = cache.path.length + 1;
    final out = <String>[];
    for (final entity in cache.listSync(recursive: true)) {
      final path = entity.path.substring(root);
      if (entity is! File) {
        out.add('$path/');
        continue;
      }
      // A thumbnail write of a run that was killed (R14-18) can still rename
      // its temp file between the listing and this read; a file that is gone
      // by then is not part of the folder any more.
      try {
        out.add('$path (${entity.lengthSync()} B)');
      } on PathNotFoundException {
        continue;
      }
    }
    return out..sort();
  }

  /// The app process dies in the middle of a run (R14-18): the tree and
  /// both containers go, the practice's memory database with them, and the
  /// real database file is closed. Nothing of the practice is cleaned up:
  /// `<cache>/practice/` stays where the run left it.
  Future<void> kill(WidgetTester tester) async {
    final run = this.run;
    await tester.pumpWidget(const SizedBox.shrink());
    // Closing waits for the statements the app's streams queued in the
    // test's zone, so it is started here and pumped until it is done (a
    // close awaited inside `runAsync` would wait forever).
    if (run != null) {
      final memory = run.container.read(appDatabaseProvider);
      run.container.dispose();
      run.targets.dispose();
      await waitFor(tester, memory.close());
    }
    real.dispose();
    await waitFor(tester, h.media.db.close());
  }

  // ---------------------------------------------------------------------
  // The guide, beat by beat, with the lit controls' finders (Task 11).

  /// The run's container.
  ProviderContainer get practice => run!.container;

  /// The beat the guide is on.
  PracticeBeat get beat => practice.read(practiceBeatProvider);

  /// "My first reel".
  int get practiceReelId => practice.read(practiceReelIdProvider);

  /// The run's seven stand-ins, by bridge name: each one's `refused` list is
  /// what it turned down. Read them at any time, the run's end included.
  Map<String, PracticeRefusals> standIns() => {
    'media': practice.read(mediaBridgeProvider) as PracticeMediaBridge,
    'editors': practice.read(editorsBridgeProvider) as PracticeEditorsBridge,
    'background':
        practice.read(backgroundBridgeProvider) as PracticeBackgroundBridge,
    'copy': practice.read(copyBridgeProvider) as PracticeCopyBridge,
    'files': practice.read(filesBridgeProvider) as PracticeFilesBridge,
    'links': practice.read(linksBridgeProvider) as PracticeLinksBridge,
    'share': practice.read(shareBridgeProvider) as PracticeShareBridge,
  };

  /// Starts the run the way a person does after setup: **Start** on Home's
  /// start card.
  Future<void> startFromCard(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(TtButton, 'Start'));
    await settle(tester);
    for (var i = 0; i < 30 && run == null; i++) {
      await settle(tester);
    }
    expect(run, isNotNull, reason: 'the run did not start');
    // The practice Home draws a moment after the run is on (slower when the
    // machine is busy): wait for step 1's lit switch.
    await untilShown(tester, shootingSwitch);
  }

  /// Settles until [target] is on screen (at most 20 times), for a screen
  /// that comes a moment after the tap that asked for it, as the real event
  /// loop allows. A target that never shows fails the test where it is
  /// used.
  Future<void> untilShown(WidgetTester tester, Finder target) async {
    for (var i = 0; i < 20 && target.evaluate().isEmpty; i++) {
      await settle(tester);
    }
  }

  /// The Shooting mode switch on Home.
  static Finder get shootingSwitch => find.descendant(
    of: find.byType(TtShootingModeCard),
    matching: find.byType(TtSwitch),
  );

  /// A lit control, by its target id ([PracticeTargets]).
  static Finder lit(String id) => find.byKey(ValueKey(id));

  Future<void> tapAndSettle(WidgetTester tester, Finder target) async {
    await untilShown(tester, target);
    await tester.tap(target);
    await settle(tester);
  }

  /// Step 2: **Add 5 sample clips**; the five land one every 450 ms (all at
  /// once in reduced motion), then step 3 comes by itself 1.6 s later.
  Future<void> addSampleClips(
    WidgetTester tester, {
    bool reduced = false,
  }) async {
    await tester.tap(lit(PracticeTargets.addSamples));
    if (reduced) {
      await tester.pump();
    } else {
      await tester.pump(const Duration(milliseconds: 300));
      for (var k = 1; k < practiceSampleCount; k++) {
        await tester.pump(const Duration(milliseconds: 450));
      }
    }
    await tester.pump(const Duration(milliseconds: 1600));
    await settle(tester);
  }

  /// The row of [editor] in the editor sheet's lit list: its name (the last
  /// match: VN's icon is the letters "VN" too).
  static Finder editorRow(EditorPick editor) => find
      .descendant(
        of: lit(PracticeTargets.editorList),
        matching: find.text(switch (editor) {
          EditorPick.capcut => 'CapCut',
          EditorPick.edits => 'Instagram Edits',
          EditorPick.vn => 'VN',
          EditorPick.other => 'Other app…',
        }),
      )
      .last;

  /// Taps through the whole guide from step 1, every beat with its lit
  /// control's finder, as a person does: the switch on, **Add 5 sample
  /// clips**, the switch off, the To tag tab, **Start tagging**, the reel
  /// chip twice, **Skip** on the bad take, the reel chip twice, **See your
  /// reels**, the reel card, **Edit video**, [editor]'s row, **Next** and
  /// **Finish**; then waits until the run has ended and its folder is gone.
  ///
  /// Each beat is checked on arrival, and [onBeat] (when given) runs there,
  /// with the run still on: a test looks at the screen at every beat.
  ///
  /// [until] stops the run on arrival at that beat (its [occurrence]-th
  /// arrival: the tag beat comes on clips 1, 2, 4 and 5), before its control
  /// is tapped, and leaves the run on.
  Future<void> runWholeGuide(
    WidgetTester tester, {
    EditorPick editor = EditorPick.capcut,
    FutureOr<void> Function(PracticeBeat beat)? onBeat,
    PracticeBeat? until,
    int occurrence = 1,
  }) async {
    final reelId = practiceReelId;
    final seen = <PracticeBeat, int>{};
    Future<void> at(PracticeBeat expected) async {
      // The beat follows the practice database's streams, which run on the
      // real event loop: give a busy machine a few more turns.
      for (var i = 0; i < 10 && beat != expected; i++) {
        await settle(tester);
      }
      expect(beat, expected, reason: 'the guide is not on $expected');
      await onBeat?.call(expected);
      final count = seen[expected] = (seen[expected] ?? 0) + 1;
      if (expected == until && count == occurrence) throw const _Stop();
    }

    try {
      await _guide(tester, editor, reelId, at);
    } on _Stop {
      return;
    }
    await untilEnded(tester);
  }

  Future<void> _guide(
    WidgetTester tester,
    EditorPick editor,
    int reelId,
    Future<void> Function(PracticeBeat expected) at,
  ) async {
    await at(PracticeBeat.on);
    await tapAndSettle(tester, shootingSwitch);
    await at(PracticeBeat.film);
    await addSampleClips(tester);
    await at(PracticeBeat.off);
    await tapAndSettle(tester, shootingSwitch);
    await at(PracticeBeat.tab);
    await tapAndSettle(tester, lit(PracticeTargets.toTagTab));
    await at(PracticeBeat.startTagging);
    await tapAndSettle(tester, lit(PracticeTargets.startTagging));
    for (final next in [
      PracticeBeat.tag,
      PracticeBeat.tag,
      PracticeBeat.skip,
      PracticeBeat.tag,
      PracticeBeat.tag,
    ]) {
      await at(next);
      await tapAndSettle(
        tester,
        lit(
          next == PracticeBeat.skip
              ? PracticeTargets.skip
              : PracticeTargets.reelChip(reelId),
        ),
      );
      await settle(tester);
    }
    await at(PracticeBeat.sorted);
    await tapAndSettle(tester, lit(PracticeTargets.seeReels));
    await at(PracticeBeat.reel);
    await tapAndSettle(tester, lit(PracticeTargets.reelCard(reelId)));
    await at(PracticeBeat.edit);
    await tapAndSettle(tester, lit(PracticeTargets.editVideo));
    await at(PracticeBeat.editor);
    await tapAndSettle(tester, editorRow(editor));
    expect(run!.router.state.uri.toString(), Routes.practiceSendOf(editor));
    await at(PracticeBeat.send);
    await tapAndSettle(tester, find.text('Next'));
    await at(PracticeBeat.done);
    await tester.tap(find.text('Finish'));
  }

  /// Settles until the run has ended: no run, and its folder deleted.
  ///
  /// The first round is a whole [settle]. If the run is not over by then,
  /// the end is waiting for a thumbnail load that was running when the run
  /// ended (it ends the loads before it deletes the folder), and a load needs
  /// a millisecond or two of the test clock to go on. Those are given in
  /// 1 ms steps, and the closing [settle] is shortened by what they took, so
  /// the clock reads what it did when the end took no time: a golden taken
  /// after the end (the Shooting card's pulse in it) is the same picture.
  Future<void> untilEnded(WidgetTester tester) async {
    bool over() => run == null && !practiceFolder.existsSync();
    await settle(tester);
    final extraFrom = tester.binding.clock.now();
    // Bounded by real time, not a count: the end waits for the run's
    // thumbnail writes (up to 2 s), which a slow CI machine can stretch.
    final limit = DateTime.now().add(const Duration(seconds: 30));
    while (!over() && DateTime.now().isBefore(limit)) {
      await tester.runAsync(_turns);
      await tester.pump(const Duration(milliseconds: 1));
    }
    expect(run, isNull, reason: 'the run never ended');
    expect(practiceFolder.existsSync(), isFalse);
    await settle(
      tester,
      shortenedBy: tester.binding.clock.now().difference(extraFrom),
    );
  }
}

/// Deletes the test's cache folder, after the harness's quiesce. The delete
/// is retried once, in case a file still turned up while it ran; a second
/// failure fails the test.
Future<void> _removeFolder(WidgetTester tester, Directory folder) async {
  await tester.runAsync(() async {
    for (var attempt = 1; folder.existsSync(); attempt++) {
      try {
        await folder.delete(recursive: true);
      } on FileSystemException {
        if (attempt > 1) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  });
}

/// Stops [PracticeHarness.runWholeGuide] at its `until` beat.
class _Stop implements Exception {
  const _Stop();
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

/// The first-launch flags of a phone where setup has just ended (done, the
/// intro played, Home's tip not seen, the guide not offered: the start card
/// is due), with no database, recording each mark the app asks for, in
/// order, by its flag's name.
class RecordingOnboarding extends FixedOnboarding {
  RecordingOnboarding()
    : super(
        done: true,
        introPlayed: true,
        homeTipSeen: false,
        practiceGuideOffered: false,
      );

  final List<String> marks = [];

  @override
  Future<void> finish() {
    marks.add('done');
    return super.finish();
  }

  @override
  Future<void> markIntroPlayed() {
    marks.add('introPlayed');
    return super.markIntroPlayed();
  }

  @override
  Future<void> markHomeTipSeen() {
    marks.add('homeTipSeen');
    return super.markHomeTipSeen();
  }

  @override
  Future<void> markPracticeGuideOffered() {
    marks.add('practiceGuideOffered');
    return super.markPracticeGuideOffered();
  }
}

/// The real database on [file], in WAL mode as the app opens
/// `taketray.sqlite` (`appDatabaseOptions`), so a write may sit in the
/// `-wal` file.
AppDatabase openRealDatabase(File file) => AppDatabase(
  NativeDatabase(file, setup: (db) => db.execute('PRAGMA journal_mode = WAL')),
);

/// The person's own reels in [seedRealData].
const List<String> realReelNames = ['Goa', 'Sunday market', 'Birthday'];

/// What [seedRealData] made: the reels' ids (in [realReelNames]' order),
/// the two clips in To tag and the skipped one.
typedef RealSeed = ({List<int> reels, List<int> toTag, int skipped});

/// A small slate-blue JPEG (8 x 14 px): every real clip's thumbnail, so
/// the real Home writes the real thumbnail cache (`<cache>/thumbs`).
final Uint8List realThumbnail = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAYEBQYFBAYGBQYHBwYIChAKCgkJChQO'
  'DwwQFxQYGBcUFhYaHSUfGhsjHBYWICwgIyYnKSopGR8tMC0oMCUoKSj/2wBDAQcH'
  'BwoIChMKChMoGhYaKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgo'
  'KCgoKCgoKCgoKCgoKCj/wAARCAAOAAgDASIAAhEBAxEB/8QAFgABAQEAAAAAAAAA'
  'AAAAAAAAAAQG/8QAGRABAAIDAAAAAAAAAAAAAAAAAAIUFWFi/8QAFAEBAAAAAAAA'
  'AAAAAAAAAAAABP/EABURAQEAAAAAAAAAAAAAAAAAAAAR/9oADAMBAAIRAxEAPwCb'
  'KdDFX57DhI//2Q==',
);

/// Seeds [h]'s database with a person's own data, the way the app would
/// have stored it:
/// - 12 videos on the phone (in [h]'s media bridge, each with a thumbnail),
///   found by a scan: all 12 in To tag;
/// - 3 reels ([realReelNames]); 9 clips tagged into them (3 each, one also
///   in a second reel), 1 skipped, 2 left in To tag;
/// - an edit session (CapCut) on Goa with two clips sent, and two
///   references on Goa and one on Birthday;
/// - Shooting mode on, with a baseline for the phone's storage.
///
/// A plain function, so a `test()` with no widget tester can seed the same
/// data. Run it with `tester.runAsync` in a widget test.
Future<RealSeed> seedRealData(VmHarness h) async {
  final c = h.container;
  final videos = [
    for (var i = 1; i <= 12; i++)
      fakeVideo(
        id: i,
        generation: i,
        dateTakenMs: DateTime.utc(2026, 5, 30, 8 + i).millisecondsSinceEpoch,
        sizeBytes: 1000000 + i,
      ),
  ];
  h.bridge.put(videos);
  for (final v in videos) {
    h.bridge.thumbnails[(v.volumeName, v.mediaStoreId)] = realThumbnail;
  }
  final clips = c.read(clipsRepositoryProvider);
  final ids = (await clips.addCheckedClips([
    for (final v in videos)
      newClipFrom(v, now: h.media.clock.now(), zoneId: 'UTC'),
  ], sameVideo: (_, _) => true)).ids;
  final reels = c.read(reelsRepositoryProvider);
  final made = [for (final name in realReelNames) await reels.create(name)];
  for (var k = 0; k < 9; k++) {
    await clips.tagClip(ids[k], {made[k ~/ 3].id, if (k == 4) made[0].id});
  }
  await clips.skipClips([ids[9]]);
  await c
      .read(editSessionsRepositoryProvider)
      .startSession(made[0].id, EditorApp.capcut, 'Goa');
  await c
      .read(editSessionsRepositoryProvider)
      .recordSent(made[0].id, ids.take(2));
  final references = c.read(referencesRepositoryProvider);
  await references.add(made[0].id, 'https://www.instagram.com/reel/goa1/');
  await references.add(
    made[0].id,
    'https://www.youtube.com/shorts/goa2',
    label: 'Sunset cut',
  );
  await references.add(made[2].id, 'https://www.tiktok.com/@a/video/123');
  await h.media.turnOnNow();
  return (
    reels: [for (final r in made) r.id],
    toTag: ids.sublist(10),
    skipped: ids[9],
  );
}

/// Every table of [db] in rowid order, the schema and the user version.
Future<Map<String, List<Map<String, Object?>>>> dumpDatabase(
  AppDatabase db,
) async {
  final schema = await db
      .customSelect(
        'SELECT type, name, tbl_name, sql FROM sqlite_master ORDER BY name',
      )
      .get();
  final dump = <String, List<Map<String, Object?>>>{
    '(schema)': [for (final row in schema) row.data],
    '(user_version)': [
      for (final row in await db.customSelect('PRAGMA user_version').get())
        row.data,
    ],
  };
  for (final row in schema) {
    if (row.data['type'] != 'table') continue;
    final name = row.data['name']! as String;
    dump[name] = [
      for (final r
          in await db
              .customSelect('SELECT * FROM "$name" ORDER BY rowid')
              .get())
        r.data,
    ];
  }
  return dump;
}
