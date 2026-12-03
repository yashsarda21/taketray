import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:taketray/core/clock.dart';
import 'package:taketray/core/guarded.dart';
import 'package:taketray/core/locale.dart';
import 'package:taketray/data/database/app_database.dart';
import 'package:taketray/data/media/thumbnail_cache.dart';
import 'package:taketray/data/repositories/reels_repository.dart';
import 'package:taketray/features/onboarding/view_models/onboarding_controller.dart';
import 'package:taketray/features/practice_guide/practice_samples.dart';
import 'package:taketray/features/practice_guide/practice_scope.dart';
import 'package:taketray/features/practice_guide/practice_seams.dart';
import 'package:taketray/features/practice_guide/practice_stand_ins.dart';
import 'package:taketray/features/practice_guide/views/leave_practice_dialog.dart';
import 'package:taketray/features/shell/views/root_messenger.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray/router/app_router.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

part 'practice_run.g.dart';

// Where a run came from, how it ended and error types only: never a reel
// name (not even the practice's), a path or an address (D-10).
final Logger _log = Logger('practiceRun');

/// Where a practice run was started: the end of setup (the start card,
/// D-222) or Settings' Replay the guide.
enum PracticeFrom { setup, settings }

/// A practice run while it lasts (Phase 14, D-219).
///
/// - [container] is the run's own, **parentless** container
///   (`practiceOverrides`, R14-1): its memory database holds "My first reel"
///   and nothing else.
/// - [router] is that container's router (`appRouterProvider` there,
///   `buildPracticeRouter`). While the run lasts the app gives it to
///   `MaterialApp.router`; the real router stays alive underneath (R14-2).
/// - [back] is the router's back button dispatcher: every Back opens the
///   Leave dialog, or closes it when it is open (R14-10).
/// - [targets] are the lit-able controls the coach overlay reads (Task 9).
/// - [messengerKey] is the key of the run's silent messenger.
@immutable
class PracticeRun {
  const PracticeRun({
    required this.from,
    required this.container,
    required this.router,
    required this.back,
    required this.targets,
    required this.messengerKey,
  });

  final PracticeFrom from;
  final ProviderContainer container;
  final GoRouter router;
  final PracticeBackButtonDispatcher back;
  final TtCoachTargets targets;
  final GlobalKey<ScaffoldMessengerState> messengerKey;
}

/// What a run holds besides what the app is given: its database and its
/// sample copies, closed and deleted when it ends, and where the real router
/// was when the run started (what a Finish compares it with).
typedef _Held = ({
  PracticeRun run,
  AppDatabase db,
  PracticeSampleFiles files,
  ThumbnailCache thumbnails,
  String realAt,
});

/// Starts and ends the practice run, in the real container (D-219). Its state
/// is the run, or null when none is on.
///
/// **Start** copies the five samples to `<cache>/practice/`, opens a memory
/// database with "My first reel" (Collecting) and nothing else, builds the
/// run's container and router and marks the guide offered, from either origin
/// (D-222), so the start card never shows later. It answers false, leaving
/// nothing behind (no folder, no container, no state, no mark) and logging
/// the error's type, when it cannot; and false when a run is on or starting.
///
/// **End** runs once, however many callers ask:
/// - finish: Home's tip is marked seen and the real router goes to Reels,
///   both before the swap, so the real Home shows at once, with no tip and
///   no snack; but when something moved the real router during the guide (a
///   finished copy's result screen, a notification tap), that screen is left
///   where it is and shows instead, as after Skip (R14-2); a failure of
///   either step is logged by type and the swap happens all the same, so the
///   person is never kept in the guide;
/// - then the state is null, so the app shows the real router in the next
///   frame;
/// - after that frame, when no practice widget is mounted any more: skip
///   shows "Guide closed. Replay it any time from Settings." on the real
///   root messenger (where the person was: Home from setup, Settings from
///   Settings), and the container (its router with it), the coach targets
///   and the memory database are disposed and the sample folder deleted.
///
/// Disposing before that frame would leave the practice widgets, which are
/// still mounted until it is drawn, on a dead container.
@Riverpod(keepAlive: true)
class PracticeRunner extends _$PracticeRunner {
  bool _starting = false;
  _Held? _held;
  bool _ending = false;

  @override
  PracticeRun? build() => null;

  Future<bool> start(PracticeFrom from) async {
    if (_starting || _held != null) return false;
    _starting = true;
    PracticeSampleFiles? files;
    AppDatabase? db;
    ProviderContainer? container;
    TtCoachTargets? targets;
    try {
      final cache = await ref.read(practiceCacheDirProvider.future);
      files = await PracticeSampleFiles.copy(
        cacheDir: cache,
        bundle: ref.read(practiceAssetBundleProvider),
      );
      db = AppDatabase(NativeDatabase.memory());
      final reel = await ReelsRepository(
        db,
        ref.read(clockProvider),
      ).create(_l10n().guideReelName);
      final messengerKey = GlobalKey<ScaffoldMessengerState>(
        debugLabel: 'practice messenger',
      );
      final made = practiceOverrides(
        real: ref.container,
        db: db,
        reelId: reel.id,
        files: files,
        thumbnailDir: Directory('${files.folder.path}/thumbs'),
        messengerKey: messengerKey,
        exit: end,
      );
      final practice = container = ProviderContainer(overrides: made.overrides);
      final router = practice.read(appRouterProvider);
      targets = TtCoachTargets();
      final run = PracticeRun(
        from: from,
        container: practice,
        router: router,
        back: PracticeBackButtonDispatcher(() => _back(practice, router)),
        targets: targets,
        messengerKey: messengerKey,
      );
      _held = (
        run: run,
        db: db,
        files: files,
        thumbnails: made.thumbnails,
        realAt: _realLocation(),
      );
      state = run;
      _log.info('A practice run started from ${from.name}');
      // However the run was asked for (the start card or Settings), the guide
      // has been offered: the card never shows later, and Home's tip comes
      // after a Skip (R14-3, F21). A run that cannot start marks nothing, so
      // the card asks again at the next Home. Not awaited: the run never
      // waits for a write, and a failed one is logged by type.
      unawaited(
        guarded(
          _log,
          'Marking the practice guide offered',
          () => ref
              .read(onboardingControllerProvider.notifier)
              .markPracticeGuideOffered(),
        ),
      );
      return true;
    } on Object catch (error) {
      final cause = error is PracticeSamplesUnavailable
          ? ' (${error.cause.runtimeType})'
          : '';
      _log.warning(
        'The practice run could not start: ${error.runtimeType}$cause',
      );
      // A failed read of the cache folder is not kept: the next start reads
      // it again (the provider does not retry by itself).
      ref.invalidate(practiceCacheDirProvider);
      container?.dispose();
      targets?.dispose();
      await db?.close();
      await files?.delete();
      return false;
    } finally {
      _starting = false;
    }
  }

  Future<void> end(PracticeEnd how) async {
    final held = _held;
    if (held == null || _ending) return;
    _ending = true;
    _log.info('The practice run ended: ${how.name}');
    try {
      if (how == PracticeEnd.finish) {
        // Neither step may keep the person in the guide: a failure is
        // logged and the swap back happens all the same.
        await guarded(
          _log,
          'Marking the Home tip seen',
          () =>
              ref.read(onboardingControllerProvider.notifier).markHomeTipSeen(),
        );
        // Only when nothing arrived on the real router meanwhile: a copy
        // result or a notification tap that did stays and shows.
        await guarded(_log, 'Going to the real Home', () async {
          if (_realLocation() == held.realAt) {
            ref.read(appRouterProvider).go(Routes.reels);
          }
        });
      }
      state = null;
      await _swapFrame();
      if (how == PracticeEnd.skip) _showClosed();
      // The run's thumbnail loads write into `<cache>/practice/thumbs`: end
      // them (a bounded wait) before the folder is deleted, or a late write
      // would make the folder again after it.
      await guarded(
        _log,
        'Closing the practice thumbnails',
        held.thumbnails.close,
      );
      held.run.container.dispose();
      held.run.targets.dispose();
      await held.db.close();
      await held.files.delete();
    } finally {
      _held = null;
      _ending = false;
    }
  }

  /// Where the real router is now. Its own information provider, because its
  /// `Router` is not mounted while the practice router is shown.
  String _realLocation() =>
      ref.read(appRouterProvider).routeInformationProvider.value.uri.toString();

  /// The frame in which the app shows the real router again: done when its
  /// post-frame callbacks run, so every practice widget is unmounted.
  Future<void> _swapFrame() {
    final drawn = Completer<void>();
    SchedulerBinding.instance
      ..addPostFrameCallback(
        (_) => drawn.complete(),
        debugLabel: 'practice swap',
      )
      ..ensureVisualUpdate();
    return drawn.future;
  }

  void _showClosed() {
    final messenger = ref.read(rootMessengerKeyProvider).currentState;
    if (messenger == null || !messenger.mounted) return;
    showTtSnackOn(
      messenger,
      message: AppLocalizations.of(messenger.context).guideClosed,
    );
  }

  /// The app's words: from the app's own context when it is up, so the
  /// practice reel is named in the app's language.
  AppLocalizations _l10n() {
    final context = ref.read(rootMessengerKeyProvider).currentContext;
    if (context != null) return AppLocalizations.of(context);
    return lookupAppLocalizations(
      resolvePhoneLocale(
        WidgetsBinding.instance.platformDispatcher.locales,
        AppLocalizations.supportedLocales,
      ),
    );
  }

  /// A Back in the run of [practice] (R14-10): closes the Leave dialog when
  /// it is open; otherwise opens it on the practice root navigator. Leave
  /// ends the run as Skip guide does (through the container's
  /// `practiceEnderProvider`, so it runs once with every other way out);
  /// Keep going, a tap outside or Back again keeps the run where it was.
  Future<void> _back(ProviderContainer practice, GoRouter router) async {
    if (state?.container != practice) return;
    // An exit is running (a Finish waiting for its writes, a Skip): the swap
    // takes the navigator away, and a dialog opened now would never answer.
    if (practice.read(practiceEnderProvider).ending) return;
    final navigator = router.routerDelegate.navigatorKey.currentState;
    if (navigator == null || !navigator.mounted) return;
    final leaving = practice.read(practiceLeavingProvider.notifier);
    if (practice.read(practiceLeavingProvider)) {
      // The dialog's own await below marks it closed.
      navigator.pop();
      return;
    }
    leaving.opened();
    final leave = await showLeavePracticeDialog(navigator.context);
    if (state?.container != practice) return;
    if (!leave) {
      leaving.closed();
      return;
    }
    await practice.read(practiceEnderProvider).end(PracticeEnd.skip);
  }
}

/// Whether the Leave dialog is open, in the practice container (R14-10).
/// Back reads it to close the dialog instead of opening a second one.
@Riverpod(keepAlive: true)
class PracticeLeaving extends _$PracticeLeaving {
  @override
  bool build() => false;

  /// The dialog opened.
  void opened() => state = true;

  /// The dialog closed, and the run goes on.
  void closed() => state = false;
}
