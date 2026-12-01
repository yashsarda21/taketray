import 'dart:async';

import 'package:flutter/foundation.dart'
    show FlutterMemoryAllocations, ObjectCreated, ObjectDisposed, ObjectEvent;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:taketray/core/midnight_tick.dart';
import 'package:taketray/data/repositories/reels_repository.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/domain/models/enums.dart';
import 'package:taketray/domain/models/reel.dart';
import 'package:taketray/features/editors/view_models/status_offers.dart';
import 'package:taketray/features/editors/views/copy_result_opener.dart';
import 'package:taketray/features/shell/view_models/choosing_reel.dart';
import 'package:taketray/features/shell/views/root_messenger.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray/platform/copy_bridge.dart';
import 'package:taketray/router/app_router.dart';
import 'package:taketray/router/popup_route_tracker.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../support/lifecycle_steps.dart';
import '../../support/pump_screen.dart';
import '../../support/reel_videos.dart';
import '../../support/test_app.dart';
import '../../support/vm_harness.dart';

/// What Home shows in this file's small app.
const String _home = 'Home';

/// The reel page's button that opens a sheet over it.
const String _openSheet = 'Open a sheet';

PendingStatusOffer _ready(int reelId, {String? copyJobId}) =>
    PendingStatusOffer(
      reelId: reelId,
      status: ReelStatus.ready,
      armedAt: Uri.parse(Routes.reel(reelId)),
      copyJobId: copyJobId,
    );

PendingStatusOffer _published(int reelId, String armedAt) => PendingStatusOffer(
  reelId: reelId,
  status: ReelStatus.published,
  armedAt: Uri.parse(armedAt),
);

OfferScene _at(String location, {bool popupOpen = false, int? choosing}) =>
    OfferScene(
      location: Uri.parse(location),
      popupOpen: popupOpen,
      choosingReelId: choosing,
    );

/// A copy job [jobId] of reel [reelId] in [state], as the engine reports it.
CopyJob _job(String jobId, int reelId, CopyState state) => CopyJob(
  jobId: jobId,
  reelId: reelId,
  folderName: 'Goa',
  state: state,
  total: 2,
  done: state == CopyState.running ? 0 : 2,
  bytesDone: 0,
  bytesTotal: 2000,
  copied: const [],
  failedClipIds: const [],
  undeleted: const [],
);

Stream<DateTime> _noTick(Ref ref) => const Stream.empty();

/// A reels repository whose `getById` waits while [hold] holds it.
class _GatedReels extends ReelsRepository {
  _GatedReels(VmHarness h) : super(h.media.db, h.media.clock);

  Completer<void>? _gate;

  /// Whether a `getById` is waiting for the gate.
  bool waiting = false;

  /// Holds the next reads until the returned completer completes.
  Completer<void> hold() => _gate = Completer<void>();

  @override
  Future<Reel?> getById(int id) async {
    final gate = _gate;
    if (gate != null) {
      waiting = true;
      await gate.future;
      waiting = false;
    }
    return await super.getById(id);
  }
}

/// This file's small app: Home at `/`, a reel page at `/reels/<id>` (with a
/// button that opens a sheet), and the two copy screens as plain pages.
class _OffersApp {
  _OffersApp(this.container, this.router, this.opener);

  final ProviderContainer container;
  final GoRouter router;

  /// Whether the app's `CopyResultOpener` is mounted.
  final ValueNotifier<bool> opener;

  StatusOffers get offers => container.read(statusOffersProvider);

  NavigatorState get navigator =>
      router.routerDelegate.navigatorKey.currentState!;

  void ready(int reelId, {String? copyJobId}) => offers.offerReadyOnReturn(
    reelId,
    router: router,
    navigator: navigator,
    copyJobId: copyJobId,
  );

  void published(int reelId) =>
      offers.offerPublished(reelId, router: router, navigator: navigator);
}

void main() {
  group('judgeOffer', () {
    test('ready on /reels/7, no popup, not choosing: ask', () {
      expect(judgeOffer(_ready(7), _at('/reels/7')), OfferVerdict.ask);
      expect(
        judgeOffer(_ready(7, copyJobId: 'j1'), _at('/reels/7')),
        OfferVerdict.ask,
      );
    });

    test('ready on /reels/7 with a popup open: drop; choosing 7: drop', () {
      expect(
        judgeOffer(_ready(7), _at('/reels/7', popupOpen: true)),
        OfferVerdict.drop,
      );
      expect(
        judgeOffer(_ready(7), _at('/reels/7', choosing: 7)),
        OfferVerdict.drop,
      );
      expect(
        judgeOffer(_ready(7), _at('/reels/7', choosing: 8)),
        OfferVerdict.drop,
      );
    });

    test('ready on /edit/copying?job=j1 with copyJobId j1: hold; job j2: '
        'drop', () {
      final offer = _ready(7, copyJobId: 'j1');
      expect(
        judgeOffer(offer, _at(Routes.copyProgressOf('j1'))),
        OfferVerdict.hold,
      );
      // The copy screens' own dialogs do not drop it (rule 5).
      expect(
        judgeOffer(offer, _at(Routes.copyProgressOf('j1'), popupOpen: true)),
        OfferVerdict.hold,
      );
      expect(
        judgeOffer(offer, _at(Routes.copyProgressOf('j2'))),
        OfferVerdict.drop,
      );
      expect(judgeOffer(offer, _at(Routes.copyProgress)), OfferVerdict.drop);
      expect(
        judgeOffer(_ready(7), _at(Routes.copyProgressOf('j1'))),
        OfferVerdict.drop,
      );
    });

    test('ready on /edit/ready?reel=7 with a copy job: hold; reel 8: drop; '
        'no copy job: drop', () {
      expect(
        judgeOffer(_ready(7, copyJobId: 'j1'), _at(Routes.copyReadyOf(7))),
        OfferVerdict.hold,
      );
      expect(
        judgeOffer(
          _ready(7, copyJobId: 'j1'),
          _at(Routes.copyReadyOf(7, clipIds: [3, 4])),
        ),
        OfferVerdict.hold,
      );
      expect(
        judgeOffer(_ready(7, copyJobId: 'j1'), _at(Routes.copyReadyOf(8))),
        OfferVerdict.drop,
      );
      expect(
        judgeOffer(_ready(7), _at(Routes.copyReadyOf(7))),
        OfferVerdict.drop,
      );
    });

    test('ready on /reels/8 or /reels: drop', () {
      for (final location in [
        '/reels/8',
        '/reels',
        '/',
        '/reels/7/clip/3',
        '/reels/70',
        Routes.copySpaceOf(7, EditorApp.vn, [3]),
      ]) {
        expect(
          judgeOffer(_ready(7, copyJobId: 'j1'), _at(location)),
          OfferVerdict.drop,
          reason: location,
        );
      }
    });

    test('published at the armed location /reels/7?done=1, calm: ask; at '
        '/reels/7: drop', () {
      final offer = _published(7, '/reels/7?done=1');
      expect(judgeOffer(offer, _at('/reels/7?done=1')), OfferVerdict.ask);
      expect(judgeOffer(offer, _at('/reels/7')), OfferVerdict.drop);
      expect(
        judgeOffer(offer, _at('/reels/7?done=1', popupOpen: true)),
        OfferVerdict.drop,
      );
      expect(
        judgeOffer(offer, _at('/reels/7?done=1', choosing: 7)),
        OfferVerdict.drop,
      );
      // Published never holds, not even on a copy screen of its reel.
      expect(judgeOffer(offer, _at(Routes.copyReadyOf(7))), OfferVerdict.drop);
      expect(
        judgeOffer(_published(7, '/reels/7'), _at('/reels/7')),
        OfferVerdict.ask,
      );
    });
  });

  group('StatusOffers', () {
    late VmHarness h;
    late ReelsRepository reels;

    setUp(() {
      h = reelHarness();
      reels = h.container.read(reelsRepositoryProvider);
    });

    Future<T> real<T>(WidgetTester tester, Future<T> Function() job) async =>
        (await tester.runAsync(job)) as T;

    /// Lets the database, the bridges and the frames catch up.
    Future<void> settleApp(WidgetTester tester) async {
      await tester.runAsync(settle);
      await tester.pump();
      await tester.pumpAndSettle();
      await tester.runAsync(settle);
      await tester.pumpAndSettle();
    }

    /// Pumps this file's small app on reel [reelId]'s page. With [opener]
    /// the app's `CopyResultOpener` is mounted from the start (as in the
    /// app); without it a test mounts it later (`app.opener.value = true`).
    Future<_OffersApp> pumpApp(
      WidgetTester tester,
      int reelId, {
      bool opener = true,
      List<Override> overrides = const [],
    }) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late final GoRouter router;
      final container = ProviderContainer(
        overrides: [
          localDayProvider.overrideWith(_noTick),
          ...h.appOverrides,
          ...overrides,
          appRouterProvider.overrideWith((ref) => router),
        ],
      );
      addTearDown(container.dispose);
      final showOpener = ValueNotifier<bool>(opener);
      addTearDown(showOpener.dispose);
      router = GoRouter(
        initialLocation: Routes.reel(reelId),
        observers: [
          container.read(popupRouteTrackerProvider).observerForNavigator(),
        ],
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const Scaffold(body: Text(_home)),
          ),
          GoRoute(
            path: '${Routes.reels}/:${Routes.reelIdParameter}',
            builder: (context, state) => Scaffold(
              body: Column(
                children: [
                  Text(
                    reelRouteMarker(
                      state.pathParameters[Routes.reelIdParameter]!,
                    ),
                  ),
                  TextButton(
                    onPressed: () => showTtSheet<void>(
                      context,
                      builder: (_) => const TtSheet(
                        title: 'A sheet',
                        child: SizedBox(height: 80),
                      ),
                    ),
                    child: const Text(_openSheet),
                  ),
                ],
              ),
            ),
          ),
          GoRoute(
            path: Routes.copyProgress,
            builder: (context, state) => Scaffold(
              body: Text(
                copyProgressRouteMarker(
                  state.uri.queryParameters[Routes.copyJobParameter],
                ),
              ),
            ),
          ),
          GoRoute(
            path: Routes.copyReady,
            builder: (context, state) => Scaffold(
              body: Text(
                copyReadyRouteMarker(
                  state.uri.queryParameters[Routes.editReelParameter],
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
            scaffoldMessengerKey: container.read(rootMessengerKeyProvider),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: TakeTrayTheme.light(),
            debugShowCheckedModeBanner: false,
            builder: (context, app) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              // The opener sits beside the router, never around it, so
              // mounting it later keeps the router's state.
              child: Stack(
                children: [
                  Positioned.fill(child: app!),
                  ValueListenableBuilder<bool>(
                    valueListenable: showOpener,
                    builder: (context, show, _) => show
                        ? const CopyResultOpener(child: SizedBox.shrink())
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await settleApp(tester);
      return _OffersApp(container, router, showOpener);
    }

    Future<Reel> goaReel(WidgetTester tester) =>
        real(tester, () => reels.create('Goa'));

    Finder question(String name) => find.text('Mark $name as Ready to edit?');

    Finder anyQuestion() => find.textContaining('Mark ');

    Future<void> notNow(WidgetTester tester) async {
      await tester.tap(find.text('Not now'));
      await settleApp(tester);
    }

    group('Ready to edit', () {
      testApp('paused within 2 s, resumed on the reel page: "Mark Goa as '
          'Ready to edit?"', (tester) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);

        app.ready(goa.id);
        expect(app.offers.pending?.reelId, goa.id);
        expect(app.offers.pending?.status, ReelStatus.ready);
        expect(app.offers.pending?.editorInFront, isFalse);
        // No timer asks it: still nothing a second later.
        await tester.pump(const Duration(seconds: 1));
        expect(anyQuestion(), findsNothing);

        await roundTripToEditor(tester);
        await settleApp(tester);

        expect(question('Goa'), findsOneWidget);
        expect(
          find.text(
            'Helps you find it under Ready to edit. You can change this any '
            'time.',
          ),
          findsOneWidget,
        );
        expect(app.offers.pending, isNull);
        await tester.tap(find.text('Mark as Ready to edit'));
        await settleApp(tester);
        expect(
          (await real(tester, () => reels.getById(goa.id)))!.status,
          ReelStatus.ready,
        );
      });

      testApp('the pause is noted: editorInFront turns true', (tester) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);
        app.ready(goa.id);

        [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ].forEach(tester.binding.handleAppLifecycleStateChanged);
        expect(app.offers.pending?.editorInFront, isTrue);
        // Long after the window: still waiting for the return.
        await tester.pump(const Duration(seconds: 30));
        expect(app.offers.pending?.reelId, goa.id);

        [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ].forEach(tester.binding.handleAppLifecycleStateChanged);
        await settleApp(tester);
        expect(question('Goa'), findsOneWidget);
        await notNow(tester);
      });

      testApp('no paused within 2 s (the editor never came): nothing on '
          'resume, pending null', (tester) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);
        final logs = captureLogs();
        app.ready(goa.id);

        // A blink with no pause (a share sheet that came and went).
        [
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ].forEach(tester.binding.handleAppLifecycleStateChanged);
        await settleApp(tester);
        expect(anyQuestion(), findsNothing);
        await tester.pump(const Duration(milliseconds: 2100));

        expect(app.offers.pending, isNull);
        expect(
          logs.map((r) => r.message),
          contains('Ready offer dropped: the editor never came to the front'),
        );
        expect(logs.map((r) => r.message).join(), isNot(contains('Goa')));
        await roundTripToEditor(tester);
        await settleApp(tester);
        expect(anyQuestion(), findsNothing);
      });

      testApp('paused at 1.9 s: asked', (tester) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);
        app.ready(goa.id);

        await roundTripToEditor(
          tester,
          leaveAfter: const Duration(milliseconds: 1900),
        );
        await settleApp(tester);

        expect(question('Goa'), findsOneWidget);
        await notNow(tester);
      });

      testApp('paused at 2.1 s: dropped', (tester) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);
        app.ready(goa.id);

        await roundTripToEditor(
          tester,
          leaveAfter: const Duration(milliseconds: 2100),
        );
        await settleApp(tester);

        expect(app.offers.pending, isNull);
        expect(anyQuestion(), findsNothing);
      });

      testApp('navigated to Home before the pause: nothing on return', (
        tester,
      ) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);
        app.ready(goa.id);

        app.router.go('/');
        await tester.pump();
        expect(app.offers.pending, isNull);
        // Back on the reel's page before leaving: a dropped question is
        // never asked later.
        app.router.go(Routes.reel(goa.id));
        await tester.pump();
        await roundTripToEditor(tester);
        await settleApp(tester);

        expect(find.text(reelRouteMarker(goa.id)), findsOneWidget);
        expect(anyQuestion(), findsNothing);
      });

      testApp('returned on the reel page with a sheet open: nothing', (
        tester,
      ) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);
        app.ready(goa.id);

        await tester.tap(find.text(_openSheet));
        await tester.pumpAndSettle();
        expect(find.text('A sheet'), findsOneWidget);
        await roundTripToEditor(tester);
        await settleApp(tester);

        expect(find.text('A sheet'), findsOneWidget);
        expect(anyQuestion(), findsNothing);
        expect(app.offers.pending, isNull);
        // Closing the sheet does not bring it back.
        await tester.tapAt(const Offset(180, 40));
        await settleApp(tester);
        expect(find.text('A sheet'), findsNothing);
        expect(anyQuestion(), findsNothing);
      });

      testApp('a sheet opened while the reel is read again: nothing over '
          'it', (tester) async {
        final goa = await goaReel(tester);
        final gatedReels = _GatedReels(h);
        final app = await pumpApp(
          tester,
          goa.id,
          overrides: [reelsRepositoryProvider.overrideWithValue(gatedReels)],
        );
        app.ready(goa.id);

        final read = gatedReels.hold();
        await roundTripToEditor(tester);
        await settleApp(tester);
        // Judged "ask": the question has ended, and the reel's read is out.
        expect(app.offers.pending, isNull);
        expect(gatedReels.waiting, isTrue);
        await tester.tap(find.text(_openSheet));
        await settleApp(tester);
        expect(find.text('A sheet'), findsOneWidget);

        read.complete();
        await settleApp(tester);

        expect(find.text('A sheet'), findsOneWidget);
        expect(anyQuestion(), findsNothing);
      });

      testApp('two returns in a row while the first reel is read: one '
          'question, the later one (T1-M3)', (tester) async {
        final goa = await goaReel(tester);
        final gatedReels = _GatedReels(h);
        final app = await pumpApp(
          tester,
          goa.id,
          overrides: [reelsRepositoryProvider.overrideWithValue(gatedReels)],
        );
        app.ready(goa.id);

        final read = gatedReels.hold();
        await roundTripToEditor(tester);
        await settleApp(tester);
        // The first question is judged "ask" and ended; its read is out.
        expect(app.offers.pending, isNull);
        expect(gatedReels.waiting, isTrue);

        // A second send and return while that read is still out.
        app.ready(goa.id);
        await roundTripToEditor(tester);
        await settleApp(tester);
        expect(app.offers.pending, isNull);

        read.complete();
        await settleApp(tester);

        // One question only: the first was given up when the second armed.
        expect(question('Goa'), findsOneWidget);
        await notNow(tester);
        expect(anyQuestion(), findsNothing);
      });

      testApp('a new send while the first question is read for: the first '
          'is given up at once, the new one waits (T1-M3)', (tester) async {
        final goa = await goaReel(tester);
        final gatedReels = _GatedReels(h);
        final app = await pumpApp(
          tester,
          goa.id,
          overrides: [reelsRepositoryProvider.overrideWithValue(gatedReels)],
        );
        app.ready(goa.id);
        final read = gatedReels.hold();
        await roundTripToEditor(tester);
        await settleApp(tester);
        expect(gatedReels.waiting, isTrue);

        // The second send is armed but its editor has not come back yet.
        app.ready(goa.id);
        read.complete();
        await settleApp(tester);

        expect(anyQuestion(), findsNothing);
        expect(app.offers.pending?.reelId, goa.id);
        // And it asks, once, when its own return comes.
        await roundTripToEditor(tester);
        await settleApp(tester);
        expect(question('Goa'), findsOneWidget);
        await notNow(tester);
      });

      testApp('a question asked while its reel is read ends when the '
          'container goes: nothing shows after (T1-M3)', (tester) async {
        final goa = await goaReel(tester);
        final gatedReels = _GatedReels(h);
        final app = await pumpApp(
          tester,
          goa.id,
          overrides: [reelsRepositoryProvider.overrideWithValue(gatedReels)],
        );
        app.ready(goa.id);
        final read = gatedReels.hold();
        await roundTripToEditor(tester);
        await settleApp(tester);
        expect(gatedReels.waiting, isTrue);

        app.offers.dispose();
        read.complete();
        await settleApp(tester);

        expect(anyQuestion(), findsNothing);
      });

      testApp('choosing starts after the send: dropped', (tester) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);
        app.ready(goa.id);

        app.container.read(choosingReelProvider.notifier).show(goa.id);
        await tester.pump();
        expect(app.offers.pending, isNull);
        app.container.read(choosingReelProvider.notifier).hide(goa.id);
        await roundTripToEditor(tester);
        await settleApp(tester);

        expect(anyQuestion(), findsNothing);
      });

      testApp('choosing when armed (the selection dock) and ending with the '
          'send: the question still comes', (tester) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);
        final choosing = app.container.read(choosingReelProvider.notifier)
          ..show(goa.id);
        await tester.pump();

        app.ready(goa.id);
        choosing.hide(goa.id);
        await tester.pump();
        expect(app.offers.pending?.reelId, goa.id);
        await roundTripToEditor(tester);
        await settleApp(tester);

        expect(question('Goa'), findsOneWidget);
        await notNow(tester);
      });

      testApp("a change on the reel page while the dock's choosing ends "
          'is no start of choosing: the question still comes', (tester) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);
        final choosing = app.container.read(choosingReelProvider.notifier)
          ..show(goa.id);
        await tester.pump();

        app.ready(goa.id);
        // The page's own location changes before choosing has ended.
        app.router.go(Routes.reelReferences(goa.id));
        await tester.pump();
        choosing.hide(goa.id);
        await tester.pump();
        expect(app.offers.pending?.reelId, goa.id);
        await roundTripToEditor(tester);
        await settleApp(tester);

        expect(question('Goa'), findsOneWidget);
        await notNow(tester);
      });

      testApp('still choosing on return: nothing', (tester) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);
        app.container.read(choosingReelProvider.notifier).show(goa.id);
        await tester.pump();

        app.ready(goa.id);
        await roundTripToEditor(tester);
        await settleApp(tester);

        expect(anyQuestion(), findsNothing);
        expect(app.offers.pending, isNull);
      });

      testApp('the reel became Ready to edit meanwhile: nothing', (
        tester,
      ) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);
        app.ready(goa.id);

        await real(tester, () => reels.setStatus(goa.id, ReelStatus.ready));
        await roundTripToEditor(tester);
        await settleApp(tester);

        expect(anyQuestion(), findsNothing);
        expect(app.offers.pending, isNull);
      });

      testApp('the reel deleted meanwhile: nothing, and no error', (
        tester,
      ) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);
        app.ready(goa.id);

        await real(tester, () => reels.delete(goa.id));
        await roundTripToEditor(tester);
        await settleApp(tester);

        expect(anyQuestion(), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testApp('a second send replaces the first question: one dialog, for '
          'the second reel', (tester) async {
        final goa = await goaReel(tester);
        final kerala = await real(tester, () => reels.create('Kerala'));
        final app = await pumpApp(tester, goa.id);

        app
          ..ready(kerala.id)
          ..ready(goa.id);
        expect(app.offers.pending?.reelId, goa.id);
        await roundTripToEditor(tester);
        await settleApp(tester);

        expect(question('Goa'), findsOneWidget);
        expect(question('Kerala'), findsNothing);
        await notNow(tester);
        await roundTripToEditor(tester);
        await settleApp(tester);
        expect(anyQuestion(), findsNothing);
      });

      testApp('the first question is gone once replaced: a send of another '
          'reel leaves nothing for this page', (tester) async {
        final goa = await goaReel(tester);
        final kerala = await real(tester, () => reels.create('Kerala'));
        final app = await pumpApp(tester, goa.id);

        app
          ..ready(goa.id)
          ..ready(kerala.id);
        await roundTripToEditor(tester);
        await settleApp(tester);

        expect(anyQuestion(), findsNothing);
        expect(app.offers.pending, isNull);
      });

      testApp('a dropped question leaves no listener and no timer behind', (
        tester,
      ) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);
        final logs = captureLogs();
        final popups = app.container.read(popupRouteTrackerProvider);
        // ignore: invalid_use_of_protected_member, the test looks inside
        expect(popups.hasListeners, isFalse);

        app.ready(goa.id);
        // ignore: invalid_use_of_protected_member, the test looks inside
        expect(popups.hasListeners, isTrue);
        app.router.go('/');
        await tester.pump();

        // ignore: invalid_use_of_protected_member, the test looks inside
        expect(popups.hasListeners, isFalse);
        // The window's timer went with it: it never says the editor did not
        // come.
        await tester.pump(const Duration(seconds: 3));
        expect(
          logs.map((r) => r.message),
          isNot(
            contains('Ready offer dropped: the editor never came to the front'),
          ),
        );
      });

      testApp('a replaced question leaves no listener behind', (tester) async {
        final goa = await goaReel(tester);
        final kerala = await real(tester, () => reels.create('Kerala'));
        final app = await pumpApp(tester, goa.id);
        final popups = app.container.read(popupRouteTrackerProvider);

        app
          ..ready(kerala.id)
          ..ready(goa.id);
        app.router.go('/');
        await tester.pump();

        expect(app.offers.pending, isNull);
        // ignore: invalid_use_of_protected_member, the test looks inside
        expect(popups.hasListeners, isFalse);
      });

      group('the lifecycle listener (T1-M5)', () {
        /// How many `AppLifecycleListener`s were made and not disposed since
        /// [watch] was called.
        late int Function() alive;

        void watch() {
          final live = <Object>{};
          void heard(ObjectEvent event) {
            if (event is ObjectCreated &&
                event.className == 'AppLifecycleListener') {
              live.add(event.object);
            } else if (event is ObjectDisposed) {
              live.remove(event.object);
            }
          }

          FlutterMemoryAllocations.instance.addListener(heard);
          addTearDown(
            () => FlutterMemoryAllocations.instance.removeListener(heard),
          );
          alive = () => live.length;
        }

        testApp('armed: one; dropped by moving on: none', (tester) async {
          final goa = await goaReel(tester);
          final app = await pumpApp(tester, goa.id);
          watch();

          app.ready(goa.id);
          expect(alive(), 1);
          app.router.go('/');
          await tester.pump();

          expect(app.offers.pending, isNull);
          expect(alive(), 0);
        });

        testApp('replaced: still one; the container going: none and '
            'nothing asked after', (tester) async {
          final goa = await goaReel(tester);
          final app = await pumpApp(tester, goa.id);
          watch();

          app
            ..ready(goa.id)
            ..ready(goa.id);
          expect(alive(), 1);
          app.offers.dispose();

          expect(app.offers.pending, isNull);
          expect(alive(), 0);
          // A pause and resume now ask nothing.
          await roundTripToEditor(tester);
          await settleApp(tester);
          expect(anyQuestion(), findsNothing);
        });

        testApp('the container disposed with a question waiting: none '
            'left', (tester) async {
          final goa = await goaReel(tester);
          final app = await pumpApp(tester, goa.id);
          watch();
          app.ready(goa.id);
          expect(alive(), 1);

          await tester.pumpWidget(const SizedBox.shrink());
          app.container.dispose();

          expect(alive(), 0);
        });

        testApp('asked: none left, and a pause and resume ask no second '
            'time', (tester) async {
          final goa = await goaReel(tester);
          final app = await pumpApp(tester, goa.id);
          watch();
          app.ready(goa.id);
          await roundTripToEditor(tester);
          await settleApp(tester);
          expect(question('Goa'), findsOneWidget);
          expect(alive(), 0);

          await notNow(tester);
          await roundTripToEditor(tester);
          await settleApp(tester);
          expect(anyQuestion(), findsNothing);
        });
      });

      testApp('the question asked leaves no listener behind', (tester) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);
        final popups = app.container.read(popupRouteTrackerProvider);
        app.ready(goa.id);

        await roundTripToEditor(tester);
        await settleApp(tester);
        expect(question('Goa'), findsOneWidget);
        await notNow(tester);

        // ignore: invalid_use_of_protected_member, the test looks inside
        expect(popups.hasListeners, isFalse);
        expect(app.offers.pending, isNull);
      });
    });

    group('the CapCut split (R14-7)', () {
      /// The send's copy job j1 of [goa] is [state] in the engine when
      /// TakeTray comes back (it was not there when the app started, so the
      /// opener opened nothing before).
      void jobWhileAway(Reel goa, CopyState state) =>
          h.copy.job = _job('j1', goa.id, state);

      Finder copyScreen() => find.text(copyProgressRouteMarker('j1'));

      for (final openerFirst in [true, false]) {
        final order = openerFirst
            ? 'the opener listening first'
            : 'StatusOffers listening first';

        /// The app on Goa's page with the question armed for j1, the opener
        /// listening before or after StatusOffers.
        Future<(Reel, _OffersApp)> armed(WidgetTester tester) async {
          final goa = await goaReel(tester);
          final app = await pumpApp(tester, goa.id, opener: openerFirst);
          app.ready(goa.id, copyJobId: 'j1');
          if (!openerFirst) {
            app.opener.value = true;
            await settleApp(tester);
          }
          expect(copyScreen(), findsNothing);
          return (goa, app);
        }

        testApp('CapCut split: on resume the copy screen opens and no '
            'question is over or under it ($order)', (tester) async {
          final (goa, app) = await armed(tester);
          jobWhileAway(goa, CopyState.running);

          await roundTripToEditor(tester);
          await settleApp(tester);

          expect(copyScreen(), findsOneWidget);
          expect(anyQuestion(), findsNothing);
          expect(app.offers.pending?.reelId, goa.id);
        });

        testApp('a slow engine read: nothing is judged until it answers '
            '($order)', (tester) async {
          final (goa, app) = await armed(tester);
          jobWhileAway(goa, CopyState.running);
          final read = h.copy.gate('current');

          await roundTripToEditor(tester);
          await settleApp(tester);
          // The read is still out: no copy screen yet, and no question.
          expect(copyScreen(), findsNothing);
          expect(anyQuestion(), findsNothing);
          expect(app.offers.pending?.reelId, goa.id);

          read.complete();
          await settleApp(tester);

          expect(copyScreen(), findsOneWidget);
          expect(anyQuestion(), findsNothing);
          expect(app.offers.pending?.reelId, goa.id);
        });

        testApp('the copy finished while away: its screen opens, no '
            'question ($order)', (tester) async {
          final (goa, app) = await armed(tester);
          jobWhileAway(goa, CopyState.finished);

          await roundTripToEditor(tester);
          await settleApp(tester);

          expect(copyScreen(), findsOneWidget);
          expect(anyQuestion(), findsNothing);
          expect(app.offers.pending?.reelId, goa.id);
        });
      }

      testApp('then back from the copy screen to the reel page: the question '
          'shows', (tester) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);
        app.ready(goa.id, copyJobId: 'j1');
        jobWhileAway(goa, CopyState.running);
        await roundTripToEditor(tester);
        await settleApp(tester);
        expect(copyScreen(), findsOneWidget);

        // The progress screen hands over to the ready screen, which keeps
        // holding it; its own dialog does too.
        unawaited(app.router.pushReplacement(Routes.copyReadyOf(goa.id)));
        await settleApp(tester);
        expect(find.text(copyReadyRouteMarker('${goa.id}')), findsOneWidget);
        unawaited(
          showTtDialog<bool>(
            app.navigator.overlay!.context,
            title: 'Stop copying?',
            actions: const [TtDialogAction(false, 'Keep copying')],
          ),
        );
        await settleApp(tester);
        await tester.tap(find.text('Keep copying'));
        await settleApp(tester);
        expect(anyQuestion(), findsNothing);
        expect(app.offers.pending?.reelId, goa.id);

        app.router.go(Routes.reel(goa.id));
        await settleApp(tester);

        expect(find.text(reelRouteMarker(goa.id)), findsOneWidget);
        expect(question('Goa'), findsOneWidget);
        await notNow(tester);
      });

      testApp('from the copy screen to Home: dropped', (tester) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);
        app.ready(goa.id, copyJobId: 'j1');
        jobWhileAway(goa, CopyState.running);
        await roundTripToEditor(tester);
        await settleApp(tester);
        expect(copyScreen(), findsOneWidget);

        app.router.go('/');
        await settleApp(tester);
        expect(app.offers.pending, isNull);
        app.router.go(Routes.reel(goa.id));
        await settleApp(tester);

        expect(anyQuestion(), findsNothing);
      });

      testApp('a copy screen of another job: dropped', (tester) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);
        app.ready(goa.id, copyJobId: 'j1');
        h.copy.job = _job('j2', goa.id, CopyState.running);
        await roundTripToEditor(tester);
        await settleApp(tester);
        expect(find.text(copyProgressRouteMarker('j2')), findsOneWidget);

        expect(app.offers.pending, isNull);
        app.router.go(Routes.reel(goa.id));
        await settleApp(tester);
        expect(anyQuestion(), findsNothing);
      });
    });

    group('Published', () {
      Finder published() => find.text('Mark Goa as Published?');

      testApp('published: still on the page at 900 ms: asked; a sheet opened '
          'at 500 ms: never asked', (tester) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);
        app.router.go(Routes.reelDoneEditing(goa.id));
        await settleApp(tester);

        app.published(goa.id);
        expect(app.offers.pending?.status, ReelStatus.published);
        expect(
          app.offers.pending?.armedAt,
          Uri.parse(Routes.reelDoneEditing(goa.id)),
        );
        await tester.pump(const Duration(milliseconds: 800));
        expect(published(), findsNothing);
        await tester.pump(const Duration(milliseconds: 200));
        await settleApp(tester);
        expect(published(), findsOneWidget);
        await notNow(tester);

        app.published(goa.id);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text(_openSheet));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('A sheet'), findsOneWidget);
        expect(app.offers.pending, isNull);
        // Past the 900 ms with the sheet still open: nothing over it.
        await tester.pump(const Duration(milliseconds: 600));
        await settleApp(tester);
        expect(find.text('A sheet'), findsOneWidget);
        expect(published(), findsNothing);
        // Nor once it is closed.
        await tester.tapAt(const Offset(180, 40));
        await settleApp(tester);
        expect(find.text('A sheet'), findsNothing);
        await tester.pump(const Duration(seconds: 2));
        await settleApp(tester);
        expect(published(), findsNothing);
      });

      testApp('published: the page changed at 500 ms: never asked', (
        tester,
      ) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);
        app.router.go(Routes.reelDoneEditing(goa.id));
        await settleApp(tester);

        app.published(goa.id);
        await tester.pump(const Duration(milliseconds: 500));
        app.router.go('/');
        await tester.pump(const Duration(milliseconds: 100));
        expect(app.offers.pending, isNull);
        // Back on the page before 900 ms: still dropped.
        app.router.go(Routes.reelDoneEditing(goa.id));
        await tester.pump(const Duration(seconds: 1));
        await settleApp(tester);

        expect(published(), findsNothing);
      });

      testApp('published: the same page without ?done=1 at 500 ms: never '
          'asked', (tester) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);
        app.router.go(Routes.reelDoneEditing(goa.id));
        await settleApp(tester);

        app.published(goa.id);
        await tester.pump(const Duration(milliseconds: 500));
        app.router.go(Routes.reel(goa.id));
        await tester.pump(const Duration(seconds: 1));
        await settleApp(tester);

        expect(app.offers.pending, isNull);
        expect(published(), findsNothing);
      });

      testApp('published: choosing starts at 500 ms: never asked', (
        tester,
      ) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);
        app.published(goa.id);

        await tester.pump(const Duration(milliseconds: 500));
        app.container.read(choosingReelProvider.notifier).show(goa.id);
        await tester.pump(const Duration(seconds: 1));
        await settleApp(tester);

        expect(app.offers.pending, isNull);
        expect(published(), findsNothing);
      });

      testApp('published replaces a Ready question still waiting', (
        tester,
      ) async {
        final goa = await goaReel(tester);
        final app = await pumpApp(tester, goa.id);
        app
          ..ready(goa.id)
          ..published(goa.id);

        await tester.pump(const Duration(seconds: 1));
        await settleApp(tester);
        expect(published(), findsOneWidget);
        await notNow(tester);
        await roundTripToEditor(tester);
        await settleApp(tester);
        expect(anyQuestion(), findsNothing);
      });

      testApp('an already Published reel: nothing', (tester) async {
        final goa = await goaReel(tester);
        await real(tester, () => reels.setStatus(goa.id, ReelStatus.published));
        final app = await pumpApp(tester, goa.id);
        app.published(goa.id);

        await tester.pump(const Duration(seconds: 1));
        await settleApp(tester);

        expect(published(), findsNothing);
        expect(app.offers.pending, isNull);
      });
    });
  });
}
