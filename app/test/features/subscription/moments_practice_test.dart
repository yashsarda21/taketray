import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/data/repositories/phone_state_repository.dart';
import 'package:taketray/features/practice_guide/practice_seams.dart';
import 'package:taketray/features/subscription/view_models/free_week_moments.dart';
import 'package:taketray/features/subscription/views/free_week_sheet.dart';
import 'package:taketray/features/subscription/views/plans_screen.dart';
import 'package:taketray/router/app_router.dart';

import '../../support/test_app.dart';
import '../practice_guide/practice_support.dart';

/// A practice run never shows the free-week moments (R15-14, R14-15, D-237):
/// its sessions never count, and what is owed to the person's own app waits
/// for the run to end.
void main() {
  Finder sheet() => find.byType(FreeWeekSheet);
  Finder plans() => find.byType(PlansScreen);

  String realPath(PracticeHarness p) =>
      p.real.read(appRouterProvider).state.uri.path;

  testApp("a practice run's own moments count no session, and the person's "
      'stay as they were', (tester) async {
    final p = await PracticeHarness.pump(tester);
    expect(await p.start(tester), isTrue);

    // The run's own moments count nothing.
    final inRun = p.run!.container.read(freeWeekMomentsProvider.notifier);
    expect(inRun, isA<PracticeMoments>());
    inRun.sessionEnded(3);
    await tester.pump();
    expect(inRun.sheetDue, isFalse);
    expect(
      p.real.read(freeWeekMomentsProvider).requireValue.taggedSessionEnded,
      isFalse,
      reason: 'the person has not had a session',
    );

    await p.end(tester, PracticeEnd.finish);
    await p.settle(tester);

    expect(sheet(), findsNothing);
    final phone = p.real.read(phoneStateRepositoryProvider);
    expect(await tester.runAsync(phone.freeWeekSheetShown), isFalse);
  });

  testApp('the sheet waits for a practice run to end, then shows', (
    tester,
  ) async {
    final p = await PracticeHarness.pump(tester);
    expect(await p.start(tester), isTrue);

    // A session of the person's own app ended before the run (the sheet was
    // due, but something was in front of it).
    p.real.read(freeWeekMomentsProvider.notifier).sessionEnded(2);
    await p.settle(tester);
    expect(sheet(), findsNothing, reason: 'a practice run is on');

    await p.end(tester, PracticeEnd.finish);
    await p.settle(tester);

    expect(sheet(), findsOneWidget);
  });

  testApp('during a practice run Plans-once waits for the run to end', (
    tester,
  ) async {
    final p = await PracticeHarness.pump(tester);
    expect(await p.start(tester), isTrue);
    expect(plans(), findsNothing);

    // The free week ends while the run is on, and the app comes to the
    // front.
    p.h.media.clock.advance(const Duration(days: 8));
    await tester.pump(const Duration(days: 8));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await p.settle(tester);
    expect(plans(), findsNothing);
    expect(realPath(p), isNot('/plans'), reason: 'nothing under the run');
    final phone = p.real.read(phoneStateRepositoryProvider);
    expect(await tester.runAsync(phone.plansAtEndShown), isFalse);

    await p.end(tester, PracticeEnd.finish);
    await p.settle(tester);

    expect(plans(), findsOneWidget);
    expect(await tester.runAsync(phone.plansAtEndShown), isTrue);
  });
}
