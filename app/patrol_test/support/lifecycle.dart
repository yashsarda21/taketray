import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:patrol/patrol.dart';

import 'waiting.dart';

/// Gives the binding back the lifecycle state the app really is in (resumed)
/// when Patrol's test frame has wiped it, before a test pumps an app that
/// relies on Android's Back.
///
/// Why: each Patrol test process first runs Patrol's own test-explorer test
/// (and the file's other tests, skipped), and every test's end resets the
/// binding (`ServicesBinding.resetInternalState`), which sets
/// `lifecycleState` to null. The activity stays in front, so Android sends no
/// new lifecycle message, and it stays null. `WidgetsApp` then never tells the
/// engine that the app handles Back (`SystemNavigator.setFrameworkHandlesBack`
/// is skipped while the state is null), so on Android 16 and later (predictive
/// Back, target SDK 36) the system handles Back itself and finishes the
/// activity, even on a pushed screen; the test run ends with an EOFException.
/// A real launch always has the state (the engine reports it on resume). Seen
/// on the S24 in Phase 10A (D-143).
///
/// It delivers the engine's own lifecycle message ("resumed"), as Android does
/// when the activity comes to the front, so the state goes through the
/// binding's usual path. It does nothing when the state is already known.
Future<void> restoreResumedLifecycle(PatrolIntegrationTester $) async {
  if (WidgetsBinding.instance.lifecycleState != null) return;
  await $.tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.lifecycle.name,
    SystemChannels.lifecycle.codec.encodeMessage(
      AppLifecycleState.resumed.toString(),
    ),
    (_) {},
  );
}

/// Sends what Android sends when an editor takes the front and the person
/// comes back (D-212, D-224): inactive, hidden and paused, [after] the call
/// (inside the 2 s the app waits for the editor to take the front), then,
/// [away] later, hidden, inactive and resumed, each through the engine's own
/// lifecycle channel as [restoreResumedLifecycle] does.
///
/// **Why it is simulated.** The Patrol flows record the editor's intent
/// instead of starting it (`EditorsHooks.recordIntents`, so no editor, store
/// or share sheet ever opens), which means the editor never comes to the
/// front and TakeTray never leaves it: no lifecycle message is ever sent by
/// Android. The question that waits for the person's return ("Mark as Ready
/// to edit?") is therefore asked only after this. Patrol cannot press Home
/// and reopen the app in its place: `pressHome` and `openApp` are real
/// round trips through the launcher, which are slower than the 2 s window
/// and would put another app in front on the phone.
///
/// The first part pumps frames (the app is still in front, so its sheet
/// closes and its snack shows, as it would); the time away does not (an
/// editor is in front, and a paused app draws nothing). Afterwards one frame
/// is pumped, and the caller waits for what it expects its own way.
///
/// [after] must be under the 2 s window (`editorFrontWindow`), or the
/// question is dropped as "the editor never came to the front".
Future<void> simulateEditorRoundTrip(
  PatrolIntegrationTester $, {
  Duration after = const Duration(milliseconds: 300),
  Duration away = const Duration(seconds: 2),
}) async {
  assert(
    after < const Duration(seconds: 2),
    'the editor must take the front inside the 2 s window',
  );
  await restoreResumedLifecycle($);
  Future<void> send(AppLifecycleState state) =>
      $.tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        SystemChannels.lifecycle.name,
        SystemChannels.lifecycle.codec.encodeMessage(state.toString()),
        (_) {},
      );

  await pumpFor($, after);
  for (final state in const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    await send(state);
  }
  await Future<void>.delayed(away);
  for (final state in const [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    await send(state);
  }
  await $.tester.pump();
}

/// Sends what Android sends when the person leaves TakeTray and comes back
/// (Phase 15, D-240): inactive, hidden, paused, then hidden, inactive and
/// resumed, each through the engine's own lifecycle channel as
/// [restoreResumedLifecycle] does. It is what makes the app ask Google Play
/// again and look for Plans at the end of the free week, which only a resume
/// does. Patrol cannot press Home and reopen the app in its place: that is a
/// real round trip through the launcher, which would put another app in
/// front on the phone.
///
/// No frame is pumped while the state is paused, as in
/// [simulateEditorRoundTrip] (a paused app draws nothing, and a live-binding
/// `pump` with frames off can wait for one): the time away is a plain delay.
/// One frame is pumped after the last message, so what the resume started is
/// drawn; the caller waits for what it expects its own way.
Future<void> simulateResume(PatrolIntegrationTester $) async {
  await restoreResumedLifecycle($);
  Future<void> send(AppLifecycleState state) =>
      $.tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        SystemChannels.lifecycle.name,
        SystemChannels.lifecycle.codec.encodeMessage(state.toString()),
        (_) {},
      );

  for (final state in const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    await send(state);
  }
  await Future<void>.delayed(const Duration(milliseconds: 200));
  for (final state in const [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    await send(state);
  }
  await $.tester.pump();
}
