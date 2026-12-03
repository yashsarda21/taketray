import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/features/subscription/views/locked_sheet.dart';
import 'package:taketray/features/tagging/view_models/pending_clips.dart';

// The context, the state and error types only (D-10).
final Logger _log = Logger('locked');

/// What a locked action is: which words the locked sheet says (hub 43, the
/// handoff's `ctx`, D-235).
enum LockContext {
  /// Start tagging, a clip into the tag player, Tag scene, choosing's Tag
  /// and Skip, Skip all, and inside the player every tag, Same and Skip.
  tag,

  /// Edit video (the reel page and the choosing dock), Add more clips and
  /// Copy to VN folder: sending clips to an editor.
  send,

  /// Add videos and Add earlier videos.
  add,

  /// A reel's Add photos: Add videos' lock, in its own words.
  addPhotos,

  /// New reel: Reels' two buttons, the tag player's, the reel picker's row.
  reel,
}

/// The locked sheet that is open, per navigator: a second locked tap while
/// it is open (or on its way) opens nothing.
final Expando<bool> _sheetOpen = Expando('the locked sheet is open');

/// The read-only gate (D-235, building D-170 decision 5): every action that
/// needs a plan calls this first and does nothing else when it answers
/// false.
///
/// True when the entitlement unlocks (`Entitlement.unlocks`, and only that:
/// a plan, or the free week still on). Otherwise it opens the locked sheet
/// once ([showLockedSheet]) and answers false when the sheet has closed; a
/// second call while the sheet is open answers false at once and opens
/// nothing. **See plans** opens Plans (from `locked`) after the sheet has
/// closed; the action itself never runs.
///
/// - **Which entitlement:** the one of the container [context] is in
///   (`ProviderScope.containerOf`), so inside a practice run it is the
///   practice's own, which always unlocks (R15-14).
/// - **A payer is never locked before Play answers (F17):** a locked
///   entitlement that Play has not confirmed this session waits for Play's
///   first answer, at most `firstCheckLimit`, and is decided again.
/// - **A broken read unlocks:** if the entitlement cannot be read (the
///   container of a context that is gone, a read that fails, or a first
///   read that has not answered within `firstCheckLimit`), the action runs
///   (logged by type). A broken read must never lock a payer.
Future<bool> requirePlan(BuildContext context, LockContext lock) async {
  final ProviderContainer container;
  Entitlement entitlement;
  try {
    container = ProviderScope.containerOf(context, listen: false);
    // Bounded like the wait for Play below: a read that hangs is a broken one.
    entitlement = await container
        .read(entitlementControllerProvider.future)
        .timeout(firstCheckLimit);
    if (!entitlement.unlocks && !entitlement.confirmed) {
      _log.info('Locked before Play answered: waiting for it (${lock.name})');
      entitlement = await container
          .read(entitlementControllerProvider.notifier)
          .afterFirstCheck();
    }
  } on Object catch (error) {
    _log.warning(
      'Reading the plan failed (${error.runtimeType}): ${lock.name} runs',
    );
    return true;
  }
  if (entitlement.unlocks) return true;
  _log.info('Locked: ${lock.name} (${entitlement.state.name})');
  if (!context.mounted) return false;
  final navigator = Navigator.of(context, rootNavigator: true);
  if (_sheetOpen[navigator] ?? false) return false;
  _sheetOpen[navigator] = true;
  try {
    final waiting =
        lock == LockContext.tag && entitlement.state != PlanState.pending
        ? await _waiting(container)
        : 0;
    if (!context.mounted) return false;
    await showLockedSheet(
      context,
      lock: lock,
      entitlement: entitlement,
      waiting: waiting,
    );
  } finally {
    _sheetOpen[navigator] = null;
  }
  return false;
}

/// How many clips wait in To tag (`pendingClipsProvider`); 0 when that
/// cannot be read (the sheet then gives the reason only).
Future<int> _waiting(ProviderContainer container) async {
  final subscription = container.listen(pendingClipsProvider.future, (_, _) {});
  try {
    return (await subscription.read()).length;
  } on Object catch (error) {
    _log.warning('Counting the waiting clips failed: ${error.runtimeType}');
    return 0;
  } finally {
    subscription.close();
  }
}
