import 'package:riverpod_annotation/riverpod_annotation.dart' show AsyncData;
import 'package:taketray/features/subscription/view_models/free_week_moments.dart';

/// The free-week moments of a test that does not run the real ones (F10): the
/// given flags, nothing read from or written to a database. By default both
/// moments count as done, so a screen test and an app test see no sheet and
/// no Plans. `markSheetShown` and `markPlansAtEndShown` only move the flags
/// in memory; `sessionEnded` counts as the real one does.
class FixedMoments extends FreeWeekMoments {
  FixedMoments({
    this.sheetShown = true,
    this.plansAtEndShown = true,
    this.taggedSessionEnded = false,
  });

  final bool sheetShown;
  final bool plansAtEndShown;
  final bool taggedSessionEnded;

  @override
  Future<MomentFlags> build() async => MomentFlags(
    sheetShown: sheetShown,
    plansAtEndShown: plansAtEndShown,
    taggedSessionEnded: taggedSessionEnded,
  );

  @override
  Future<void> markSheetShown() async {
    final flags = await future;
    state = AsyncData(
      MomentFlags(
        sheetShown: true,
        plansAtEndShown: flags.plansAtEndShown,
        taggedSessionEnded: flags.taggedSessionEnded,
      ),
    );
  }

  @override
  Future<void> markPlansAtEndShown() async {
    final flags = await future;
    state = AsyncData(
      MomentFlags(
        sheetShown: flags.sheetShown,
        plansAtEndShown: true,
        taggedSessionEnded: flags.taggedSessionEnded,
      ),
    );
  }
}
