import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/features/practice_guide/views/practice_done_screen.dart';
import 'package:taketray/features/practice_guide/views/practice_handoff_screen.dart';
import 'package:taketray/router/app_router.dart';
import 'package:taketray/router/popup_route_tracker.dart';
import 'package:taketray/router/routes.dart';

final Logger _log = Logger('practiceRouter');

/// The practice run's router (D-219): the real tab shell, then the hand-off
/// page `/practice/send?editor=` and the done page `/practice/done`, both on
/// the root navigator above the shell.
///
/// It starts on Reels and has no onboarding redirect (the practice is always
/// onboarded). A location no route matches, and a hand-off page for no
/// editor of ours, go to Reels. The shell's page is wrapped in
/// `PopScope(canPop: false)`, so Android always hands Back to Flutter, even
/// on the practice Home, where nothing could pop (R14-10); the practice's
/// back button dispatcher then opens the Leave dialog.
///
/// Read through `appRouterProvider` in the practice container, which
/// disposes it with the container.
GoRouter buildPracticeRouter(Ref ref) {
  final rootNavigatorKey = GlobalKey<NavigatorState>(
    debugLabel: 'practice root navigator',
  );
  final popups = ref.read(popupRouteTrackerProvider);
  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    observers: [popups.observerForNavigator()],
    initialLocation: Routes.reels,
    // Not logged: a location can carry user data (D-10).
    onException: (context, state, router) {
      _log.warning('Unknown practice location; showing Reels');
      router.go(Routes.reels);
    },
    routes: [
      tabShellRoute(
        rootNavigatorKey: rootNavigatorKey,
        popups: popups,
        wrapShell: (shell) => PopScope(canPop: false, child: shell),
      ),
      GoRoute(
        path: Routes.practiceSend,
        redirect: (context, state) {
          if (_pickOf(state) != null) return null;
          _log.warning('Unknown practice location; showing Reels');
          return Routes.reels;
        },
        builder: (context, state) =>
            PracticeHandoffScreen(editor: _pickOf(state)!),
      ),
      GoRoute(
        path: Routes.practiceDone,
        builder: (context, state) => const PracticeDoneScreen(),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
}

/// The editor the hand-off page is for, or null when it names none of ours.
EditorPick? _pickOf(GoRouterState state) {
  final name = state.uri.queryParameters[Routes.practiceEditorParameter];
  for (final pick in EditorPick.values) {
    if (pick.name == name) return pick;
  }
  return null;
}
