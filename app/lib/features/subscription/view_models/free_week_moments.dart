import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:taketray/core/guarded.dart';
import 'package:taketray/data/repositories/phone_state_repository.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';

part 'free_week_moments.g.dart';

// Which moment and what happened to it, error types only (D-10).
final Logger _log = Logger('freeWeekMoments');

/// What is known about the two once-only moments (R15-1, D-228) and the one
/// session fact the sheet waits for.
@immutable
class MomentFlags {
  const MomentFlags({
    required this.sheetShown,
    required this.plansAtEndShown,
    this.taggedSessionEnded = false,
  });

  /// The free-week sheet was shown and closed, on this phone, for good.
  final bool sheetShown;

  /// Plans was opened by itself when the free week ended, for good.
  final bool plansAtEndShown;

  /// A tagging session that tagged at least one clip has ended since the app
  /// started. Memory only, so a kill while the sheet is open shows it again
  /// after the next session that tags (D-237).
  final bool taggedSessionEnded;

  MomentFlags _with({
    bool? sheetShown,
    bool? plansAtEndShown,
    bool? taggedSessionEnded,
  }) => MomentFlags(
    sheetShown: sheetShown ?? this.sheetShown,
    plansAtEndShown: plansAtEndShown ?? this.plansAtEndShown,
    taggedSessionEnded: taggedSessionEnded ?? this.taggedSessionEnded,
  );

  @override
  bool operator ==(Object other) =>
      other is MomentFlags &&
      other.sheetShown == sheetShown &&
      other.plansAtEndShown == plansAtEndShown &&
      other.taggedSessionEnded == taggedSessionEnded;

  @override
  int get hashCode =>
      Object.hash(sheetShown, plansAtEndShown, taggedSessionEnded);

  @override
  String toString() =>
      'MomentFlags(sheet: $sheetShown, plans: $plansAtEndShown, '
      'tagged: $taggedSessionEnded)';
}

/// The free-week moments' memory (D-237, hub 42): which of the two once-only
/// moments were shown, and whether a session that tagged has ended.
///
/// - **The sheet** is due after a tagging session that tagged at least one
///   clip, once, while the person is in the free week ([sheetDue]). The flag
///   is marked when the sheet **closes** ([markSheetShown], by any way): a
///   kill while it is open shows it again after the next session that tags.
/// - **Plans once** is marked when the route is pushed
///   ([markPlansAtEndShown]).
/// - **Nothing in practice:** the practice container has a stand-in that
///   never counts a session.
///
/// Kept alive: the flags are read once. The debug row "Show the free-week
/// sheet and Plans-once again" clears the stored flags and invalidates this
/// provider (F20).
@Riverpod(keepAlive: true, retry: noRetry)
class FreeWeekMoments extends _$FreeWeekMoments {
  /// A session that tagged has ended (see [MomentFlags.taggedSessionEnded]);
  /// kept here so a rebuild of the flags keeps it.
  bool _taggedEnded = false;

  @override
  Future<MomentFlags> build() async {
    final phone = ref.read(phoneStateRepositoryProvider);
    var sheet = false;
    var plans = false;
    await guarded(_log, 'Reading the moments', () async {
      sheet = await phone.freeWeekSheetShown();
      plans = await phone.plansAtEndShown();
    });
    return MomentFlags(
      sheetShown: sheet,
      plansAtEndShown: plans,
      taggedSessionEnded: _taggedEnded,
    );
  }

  /// The tag player closed after [tagged] clips were tagged in its session
  /// (Close, Back, See your reels or the done screen). A session that tagged
  /// nothing (only skips, or tags taken back) counts for nothing.
  ///
  /// It is called from the player's `dispose`, in the middle of the frame
  /// that takes the player down, so the new state is published after it.
  void sessionEnded(int tagged) {
    if (tagged <= 0) {
      _log.info('A session ended with nothing tagged: no sheet');
      return;
    }
    if (_taggedEnded) return;
    _taggedEnded = true;
    _log.info('A session that tagged ended');
    scheduleMicrotask(() {
      if (!ref.mounted) return;
      final flags = state.value;
      if (flags == null) return;
      state = AsyncData(flags._with(taggedSessionEnded: true));
    });
  }

  /// Whether the sheet is due now: a session that tagged ended, the sheet was
  /// never shown, and the person is in the free week (`trial`). Whether the
  /// screen in front lets it show is the host's question.
  bool get sheetDue {
    final flags = state.value;
    if (flags == null || flags.sheetShown || !flags.taggedSessionEnded) {
      return false;
    }
    return ref.read(entitlementControllerProvider).value?.state ==
        PlanState.trial;
  }

  /// Plans-once is still to come: it was never opened by itself.
  bool get plansAtEndDue => state.value?.plansAtEndShown == false;

  /// The sheet was shown and closed: for good, on this phone. A write that
  /// fails is logged, and the sheet still does not come back in this session.
  Future<void> markSheetShown() async {
    final flags = await future;
    state = AsyncData(flags._with(sheetShown: true));
    await guarded(
      _log,
      'Marking the free-week sheet shown',
      ref.read(phoneStateRepositoryProvider).markFreeWeekSheetShown,
    );
  }

  /// Plans was opened at the end of the free week: for good, on this phone.
  Future<void> markPlansAtEndShown() async {
    final flags = await future;
    state = AsyncData(flags._with(plansAtEndShown: true));
    await guarded(
      _log,
      'Marking Plans shown at the end',
      ref.read(phoneStateRepositoryProvider).markPlansAtEndShown,
    );
  }
}

/// The practice's moments (R15-14, R14-15): both are done and nothing a
/// practice session does counts, so no sheet and no Plans ever come from a
/// run. It writes nothing.
class PracticeMoments extends FreeWeekMoments {
  @override
  Future<MomentFlags> build() async =>
      const MomentFlags(sheetShown: true, plansAtEndShown: true);

  @override
  void sessionEnded(int tagged) {}

  @override
  bool get sheetDue => false;

  @override
  Future<void> markSheetShown() async {}

  @override
  Future<void> markPlansAtEndShown() async {}
}
