import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:taketray/core/locale.dart';
import 'package:taketray/core/midnight_tick.dart';
import 'package:taketray/data/media/thumbnail_cache.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/features/shell/views/app_shell.dart';
import 'package:taketray/features/shell/views/root_messenger.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/features/subscription/view_models/free_week_moments.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray/router/app_router.dart'
    show addVideosRoute, copyRoutes, subscriptionRoutes;
import 'package:taketray/router/popup_route_tracker.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

import 'fake_media_bridge.dart';
import 'fixed_entitlement.dart';
import 'fixed_moments.dart';

/// A thumbnail cache on a bridge with no pictures and a folder that does not
/// exist: every tile shows its placeholder, and nothing reaches the phone.
final Override thumbnailCacheForTests = thumbnailCacheProvider.overrideWith(
  (ref) async => ThumbnailCache(FakeMediaBridge(), Directory('/nonexistent')),
);

/// What the To tag route shows in a test that only has one screen.
const toTagRouteMarker = 'the To tag route';

/// What the tag player's route shows in a test that only has one screen:
/// the clip id it was opened on ("null" for none).
String tagPlayerRouteMarker(Object? from) => 'the tag player from $from';

/// What the Skipped route shows in a test that only has one screen.
const skippedRouteMarker = 'the Skipped route';

/// What the Settings tab shows in a test that puts its screen in the shell
/// (`pumpScreen(…, inShell: true)`).
const settingsRouteMarker = 'the Settings tab';

/// What the notifications help route shows in a test that only has one
/// screen.
const notificationsHelpRouteMarker = 'the notifications help route';

/// What the VN copies route shows in a test that only has one screen.
const copiesStorageRouteMarker = 'the VN copies route';

/// What the watched folders route shows in a test that only has one screen.
const watchedFoldersRouteMarker = 'the watched folders route';

/// What the backup route shows in a test that only has one screen.
const backupRouteMarker = 'the backup route';

/// What the Settings › Subscription route shows in a test that only has one
/// screen (Phase 15, D-236).
const subscriptionRouteMarker = 'the Subscription route';

/// What the Reels route shows in a test that only has one screen.
const reelsRouteMarker = 'the Reels route';

/// What the Terms route shows in a test that only has one screen.
const termsRouteMarker = 'the Terms route';

/// What the Privacy route shows in a test that only has one screen.
const privacyRouteMarker = 'the Privacy route';

/// What the Plans route shows in a test that only has one screen: where it
/// was opened from (`?from=`, "null" for none).
String plansRouteMarker(Object? from) => 'the Plans route from $from';

/// What the Add videos route shows in a test that only has one screen: the
/// reel id of its target (`?reel=`), "null" for To tag.
String addVideosRouteMarker(Object? reel) => 'the Add videos route for $reel';

/// What the route of reel [id] shows in a test that only has one screen.
String reelRouteMarker(Object id) => 'the route of reel $id';

/// What the viewer's route on clip [clipId] of reel [reelId] shows in a test
/// that only has one screen.
String clipRouteMarker(Object reelId, Object clipId) =>
    'the viewer of clip $clipId of reel $reelId';

/// What the clip picking route shows in a test that only has one screen: the
/// reel id (`?reel=`) and the add flag (`&add=`, "null" for none; the real
/// route is add mode only, D-192).
String editSelectRouteMarker(Object? reel, Object? add) =>
    'the picking screen of reel $reel, add $add';

/// What the VN space route shows in a test that only has one screen: the
/// reel id, the editor and the clips, as in its location.
String copySpaceRouteMarker(Object? reel, Object? editor, Object? clips) =>
    'the space check of reel $reel for $editor, clips $clips';

/// What the copy progress route shows in a test that only has one screen:
/// the job id (`?job=`).
String copyProgressRouteMarker(Object? job) => 'the copy progress of job $job';

/// What the ready route shows in a test that only has one screen: the reel id
/// (`?reel=`).
String copyReadyRouteMarker(Object? reel) => 'the ready screen of reel $reel';

/// The router of the app [tester] pumped with [pumpScreen] (to push a route
/// over the screen).
GoRouter routerOf(WidgetTester tester) =>
    GoRouter.of(tester.element(find.byType(Scaffold).first));

/// Pumps [screen] at `/` of a small router (with a `/to-tag` route that shows
/// [toTagRouteMarker], a `/reels` route that shows [reelsRouteMarker] and a
/// `/reels/<id>` route that shows [reelRouteMarker], and a
/// `/reels/<id>/clip/<clipId>` route that shows [clipRouteMarker], and a
/// `/to-tag/play` route that shows [tagPlayerRouteMarker] and a
/// `/to-tag/skipped` route that shows [skippedRouteMarker], and a
/// `/settings/notifications-help` route that shows
/// [notificationsHelpRouteMarker], and a `/settings/vn-copies` route that
/// shows [copiesStorageRouteMarker], and a `/settings/watched-folders` route
/// that shows [watchedFoldersRouteMarker], and a `/settings/backup` route
/// that shows [backupRouteMarker], and a `/settings/subscription` route that
/// shows [subscriptionRouteMarker] (and, outside a shell, a `/settings` route
/// that shows [settingsRouteMarker]), and an `/edit` route that shows
/// [editSelectRouteMarker] with an `/edit/space` route that shows
/// [copySpaceRouteMarker] (Task 10 registers the real space screen), and a
/// `/add-videos` route that shows
/// [addVideosRouteMarker], or with [addVideos] the app's own Add videos
/// screens; the three VN copy routes show [copySpaceRouteMarker],
/// [copyProgressRouteMarker] and [copyReadyRouteMarker], or with
/// [copyScreens] the app's own copy screens; the Plans, Terms and Privacy
/// routes show [plansRouteMarker], [termsRouteMarker] and
/// [privacyRouteMarker], or with [subscription] the app's own pages)
/// inside a `ProviderScope` with [overrides], the TakeTray
/// theme and the app's localizations, on a phone-sized view.
///
/// With [inShell], [screen] is the first tab of a `StatefulShellRoute` with
/// the app's own `AppShell` and its nav pill (D-87, D-191), as a reel's page
/// is in the app; the To tag tab (with its play and skipped routes) shows
/// [toTagRouteMarker] and the Settings tab [settingsRouteMarker].
///
/// With [location], [screen] is shown at that location instead of `/`, and
/// the app starts there: a reel's page at `Routes.reel(id)`, as in the app,
/// for code that looks at where the person is (the status questions,
/// D-213). [location] is a plain path that no other route here takes first.
///
/// [textScale] and [brightness] are applied to the whole app; [size] is the
/// logical size, at [devicePixelRatio] (1 unless a test is about pixels). The
/// phone's "remove animations" is on
/// unless [animations] is true: the record dot of the Shooting mode card and
/// the skeleton tiles loop for ever, and `pumpAndSettle` would never settle.
/// [use24Hour] is the phone's 24-hour setting. [locale] is the phone's
/// language and region (English, United States, when null).
///
/// With [coach], the app is under a `TtCoachScope` of those targets, above the
/// navigator, as the practice run puts it (D-220).
///
/// The midnight tick (`localDayProvider`) never fires, unless [localDay]
/// gives the days it emits (a test moves the day), or [midnightTick] is true.
/// Then the container is disposed as soon as the tree is taken down, so the
/// tick's timer is cancelled before the test binding looks for pending
/// timers; use it only with fake view models (a real database needs
/// `testApp`).
///
/// The entitlement is a [FixedEntitlement] (F10): [entitlement], or a day-1
/// trial, unlocked. It never asks Play, never touches a database and arms no
/// end-of-week timer, which would still be pending when the test ends. With
/// [realEntitlement] the container's own controller runs instead (the test
/// then gives it a database and a billing bridge, and disposes it in time).
Future<ProviderContainer> pumpScreen(
  WidgetTester tester,
  Widget screen, {
  List<Override> overrides = const [],
  Brightness brightness = Brightness.light,
  double textScale = 1,
  Size size = const Size(360, 800),
  double devicePixelRatio = 1,
  bool settle = true,
  bool animations = false,
  bool use24Hour = false,
  Locale? locale,
  bool midnightTick = false,
  bool addVideos = false,
  bool copyScreens = false,
  bool subscription = false,
  bool inShell = false,
  String? location,
  TtCoachTargets? coach,
  Entitlement? entitlement,
  bool realEntitlement = false,
  Stream<DateTime>? localDay,
}) async {
  tester.view.physicalSize = size * devicePixelRatio;
  tester.view.devicePixelRatio = devicePixelRatio;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      // The midnight tick owns a timer, and the test binding fails a test that
      // ends with one pending before any tear-down runs. Screens that watch it
      // get a tick that never comes, unless the test is about the tick.
      if (!midnightTick)
        localDayProvider.overrideWith(
          (ref) => localDay ?? const Stream<DateTime>.empty(),
        ),
      if (!realEntitlement)
        entitlementControllerProvider.overrideWith(
          () => FixedEntitlement(entitlement),
        ),
      // Both moments done: a screen test sees no sheet and reads no database
      // for them (F10, D-237), unless the test's own overrides (or a
      // harness's `appOverrides`) bring moments.
      if (!overrides.any((o) => o.origin == freeWeekMomentsProvider))
        freeWeekMomentsProvider.overrideWith(FixedMoments.new),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);
  final toTagRoute = GoRoute(
    path: Routes.toTag,
    builder: (context, state) => const Scaffold(body: Text(toTagRouteMarker)),
    routes: [
      GoRoute(
        path: 'play',
        builder: (context, state) => Scaffold(
          body: Text(
            tagPlayerRouteMarker(
              state.uri.queryParameters[Routes.tagFromParameter],
            ),
          ),
        ),
      ),
      GoRoute(
        path: 'skipped',
        builder: (context, state) =>
            const Scaffold(body: Text(skippedRouteMarker)),
      ),
    ],
  );
  final router = GoRouter(
    initialLocation: location ?? '/',
    // Sheets and dialogs are seen, as in the app (D-107).
    observers: [
      container.read(popupRouteTrackerProvider).observerForNavigator(),
    ],
    routes: [
      if (inShell)
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => AppShell(navigationShell: shell),
          branches: [
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: location ?? '/',
                  builder: (context, state) => screen,
                ),
              ],
            ),
            StatefulShellBranch(routes: [toTagRoute]),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: Routes.settings,
                  builder: (context, state) =>
                      const Scaffold(body: Text(settingsRouteMarker)),
                ),
              ],
            ),
          ],
        )
      else
        GoRoute(path: location ?? '/', builder: (context, state) => screen),
      GoRoute(
        path: Routes.reels,
        builder: (context, state) =>
            const Scaffold(body: Text(reelsRouteMarker)),
        routes: [
          GoRoute(
            path: ':${Routes.reelIdParameter}',
            builder: (context, state) => Scaffold(
              body: Text(
                reelRouteMarker(state.pathParameters[Routes.reelIdParameter]!),
              ),
            ),
            routes: [
              GoRoute(
                path: 'clip/:${Routes.clipIdParameter}',
                builder: (context, state) => Scaffold(
                  body: Text(
                    clipRouteMarker(
                      state.pathParameters[Routes.reelIdParameter]!,
                      state.pathParameters[Routes.clipIdParameter]!,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      if (addVideos)
        addVideosRoute()
      else
        GoRoute(
          path: Routes.addVideos,
          builder: (context, state) => Scaffold(
            body: Text(
              addVideosRouteMarker(
                state.uri.queryParameters[Routes.addVideosReelParameter],
              ),
            ),
          ),
        ),
      GoRoute(
        path: Routes.editSelect,
        builder: (context, state) {
          final query = state.uri.queryParameters;
          return Scaffold(
            body: Text(
              editSelectRouteMarker(
                query[Routes.editReelParameter],
                query[Routes.editAddParameter],
              ),
            ),
          );
        },
      ),
      if (copyScreens)
        ...copyRoutes()
      else ...[
        GoRoute(
          path: Routes.copySpace,
          builder: (context, state) {
            final query = state.uri.queryParameters;
            return Scaffold(
              body: Text(
                copySpaceRouteMarker(
                  query[Routes.editReelParameter],
                  query[Routes.copyEditorParameter],
                  query[Routes.editClipsParameter],
                ),
              ),
            );
          },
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
      if (subscription)
        ...subscriptionRoutes()
      else ...[
        GoRoute(
          path: Routes.plans,
          builder: (context, state) => Scaffold(
            body: Text(
              plansRouteMarker(
                state.uri.queryParameters[Routes.plansFromParameter],
              ),
            ),
          ),
        ),
        GoRoute(
          path: Routes.terms,
          builder: (context, state) =>
              const Scaffold(body: Text(termsRouteMarker)),
        ),
        GoRoute(
          path: Routes.privacy,
          builder: (context, state) =>
              const Scaffold(body: Text(privacyRouteMarker)),
        ),
      ],
      GoRoute(
        path: Routes.notificationsHelp,
        builder: (context, state) =>
            const Scaffold(body: Text(notificationsHelpRouteMarker)),
      ),
      GoRoute(
        path: Routes.copiesStorage,
        builder: (context, state) =>
            const Scaffold(body: Text(copiesStorageRouteMarker)),
      ),
      GoRoute(
        path: Routes.watchedFolders,
        builder: (context, state) =>
            const Scaffold(body: Text(watchedFoldersRouteMarker)),
      ),
      GoRoute(
        path: Routes.backup,
        builder: (context, state) =>
            const Scaffold(body: Text(backupRouteMarker)),
      ),
      GoRoute(
        path: Routes.subscription,
        builder: (context, state) =>
            const Scaffold(body: Text(subscriptionRouteMarker)),
      ),
      // Where Back goes from a page whose route is the first one (a
      // Settings page opened with nothing under it).
      if (!inShell)
        GoRoute(
          path: Routes.settings,
          builder: (context, state) =>
              const Scaffold(body: Text(settingsRouteMarker)),
        ),
      if (!inShell) toTagRoute,
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    _DisposeOnUnmount(
      container: midnightTick ? container : null,
      child: UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          scaffoldMessengerKey: container.read(rootMessengerKeyProvider),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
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
              alwaysUse24HourFormat: use24Hour,
            ),
            // The practice run's coach scope sits above the navigator, so a
            // sheet or dialog pushed on it registers its targets too.
            child: coach == null
                ? app!
                : TtCoachScope(targets: coach, child: app!),
          ),
        ),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
  return container;
}

/// Disposes [container], when there is one, as the tree is taken down.
///
/// The test binding fails a test that ends with a timer pending, and checks
/// right after it unmounts the tree, before any `addTearDown` runs. Riverpod
/// disposes an unused provider only later, so the midnight tick (which owns a
/// timer) would still be there. The children are unmounted first, then this.
class _DisposeOnUnmount extends StatefulWidget {
  const _DisposeOnUnmount({required this.container, required this.child});

  final ProviderContainer? container;
  final Widget child;

  @override
  State<_DisposeOnUnmount> createState() => _DisposeOnUnmountState();
}

class _DisposeOnUnmountState extends State<_DisposeOnUnmount> {
  @override
  void dispose() {
    widget.container?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// A [Text] showing [text], where the narrow no-break space that intl 0.20
/// writes before AM and PM counts as a plain space ("9:41 AM").
Finder findPlain(String text) => find.byWidgetPredicate(
  (widget) =>
      widget is Text &&
      (widget.data ?? widget.textSpan?.toPlainText() ?? '').replaceAll(
            '\u202f',
            ' ',
          ) ==
          text,
  description: 'a Text showing "$text"',
);
