import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:taketray/core/locale.dart';
import 'package:taketray/data/repositories/clips_repository.dart';
import 'package:taketray/data/repositories/reels_repository.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/features/practice_guide/practice_seams.dart';
import 'package:taketray/features/practice_guide/views/practice_done_screen.dart';
import 'package:taketray/features/practice_guide/views/practice_handoff_screen.dart';
import 'package:taketray/features/reels/view_models/reel_detail_controller.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../support/reel_videos.dart';
import '../../support/vm_harness.dart';
import '../editors/copy_support.dart';

/// A practice reel of four clips in a [VmHarness], and a container with the
/// practice seams set, as the practice run's own container will have them.
///
/// The clips are put in the reel **out of shooting order**: the clip saved
/// first (the lowest id) was filmed third. So a page that lists the clips by
/// id, or in the order they were added, shows a different order from one that
/// lists them as they were filmed.
class PracticeRig {
  PracticeRig(this.h);

  final VmHarness h;

  /// How the practice run was ended, in order.
  final List<PracticeEnd> ends = [];

  /// Set by a test that wants Finish or Skip guide to fail.
  Exception? exitError;

  /// Set by a test that wants the exit to wait.
  Completer<void>? exitGate;

  /// Set before [setUp] by a test that wants the practice reel's clips to
  /// reach the page only once it completes (the loading state).
  Completer<void>? clipsGate;

  late final int reelId;

  /// The clips' ids, in the order they were saved.
  late final List<int> savedIds;

  /// The clips' ids in shooting order.
  List<int> get shootingIds => [
    savedIds[1],
    savedIds[3],
    savedIds[0],
    savedIds[2],
  ];

  late final ProviderContainer container;

  /// Makes "My first reel" with four clips ([colours] are their thumbnails,
  /// in shooting order, or none).
  Future<void> setUp(
    WidgetTester tester, {
    List<Uint8List>? colours,
    bool clips = true,
  }) async {
    final reel = (await tester.runAsync(
      () => h.container.read(reelsRepositoryProvider).create('My first reel'),
    ))!;
    reelId = reel.id;
    // Saved first to last; filmed third, first, fourth and second.
    final shots = [
      DateTime.utc(2026, 10, 28, 10, 3),
      DateTime.utc(2026, 10, 28, 10, 1),
      DateTime.utc(2026, 10, 28, 10, 4),
      DateTime.utc(2026, 10, 28, 10, 2),
    ];
    final videos = [
      for (var i = 0; i < 4; i++) reelVideo(11 + i, shot: shots[i]),
    ];
    if (colours != null) {
      // colours[k] is the k-th clip filmed.
      final byShot = [...videos]
        ..sort((a, b) => a.dateTakenMs!.compareTo(b.dateTakenMs!));
      for (var k = 0; k < 4; k++) {
        h.bridge.thumbnails[(phone, byShot[k].mediaStoreId)] = colours[k];
      }
    }
    savedIds = clips
        ? (await tester.runAsync(() => putInReel(h, reel.id, videos)))!
        : const [0, 0, 0, 0];
    container = ProviderContainer.test(
      overrides: [
        ...h.appOverrides,
        if (clipsGate case final gate?)
          reelClipsProvider(reelId).overrideWith((ref) async* {
            await gate.future;
            yield* ref.watch(clipsRepositoryProvider).watchReelClips(reelId);
          }),
        practiceModeProvider.overrideWithValue(true),
        practiceReelIdProvider.overrideWithValue(reelId),
        practiceExitProvider.overrideWithValue((how) async {
          ends.add(how);
          final gate = exitGate;
          if (gate != null) await gate.future;
          final error = exitError;
          if (error != null) throw error;
        }),
      ],
    );
  }
}

/// A flat picture for a thumbnail.
Future<Uint8List> flatPicture(Color from, Color to) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const size = Size(240, 320);
  canvas.drawRect(
    Offset.zero & size,
    Paint()
      ..shader = ui.Gradient.linear(Offset.zero, const Offset(240, 320), [
        from,
        to,
      ]),
  );
  final image = await recorder.endRecording().toImage(240, 320);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

/// The practice router's two pages, as Task 9 will register them.
GoRouter practicePagesRouter(String location) => GoRouter(
  initialLocation: location,
  routes: [
    GoRoute(
      path: Routes.practiceSend,
      builder: (context, state) => PracticeHandoffScreen(
        editor: EditorPick.values.byName(
          state.uri.queryParameters[Routes.practiceEditorParameter]!,
        ),
      ),
    ),
    GoRoute(
      path: Routes.practiceDone,
      builder: (context, state) => const PracticeDoneScreen(),
    ),
  ],
);

/// Pumps the practice page at [location] in [rig]'s container.
///
/// "Remove animations" is on unless [animations] is true (the typed
/// `disableAnimations`, which `tt.motion` follows).
Future<GoRouter> pumpPracticePage(
  WidgetTester tester,
  PracticeRig rig, {
  required String location,
  double textScale = 1,
  Brightness brightness = Brightness.light,
  bool animations = false,
  Size size = const Size(360, 800),
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = practicePagesRouter(location);
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: rig.container,
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        localeListResolutionCallback: resolvePhoneLocale,
        theme: TakeTrayTheme.light(),
        darkTheme: TakeTrayTheme.dark(),
        themeMode: brightness == Brightness.dark
            ? ThemeMode.dark
            : ThemeMode.light,
        debugShowCheckedModeBanner: false,
        builder: (context, app) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: !animations,
          ),
          child: app!,
        ),
      ),
    ),
  );
  if (settle) await settleApp(tester);
  return router;
}
