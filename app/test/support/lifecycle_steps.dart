import 'dart:ui' show AppLifecycleState;

import 'package:flutter_test/flutter_test.dart';

/// TakeTray hands the clips to an editor and comes back (D-212, D-213): after
/// [leaveAfter] the editor takes the front (inactive, hidden, paused), the
/// clock moves on by [away] while it is in front, and TakeTray returns
/// (hidden, inactive, resumed), as Android reports it.
///
/// Nothing settles afterwards: the caller lets the database and the frames
/// catch up its own way.
Future<void> roundTripToEditor(
  WidgetTester tester, {
  Duration leaveAfter = Duration.zero,
  Duration away = const Duration(seconds: 5),
}) async {
  final binding = tester.binding;
  if (leaveAfter > Duration.zero) await tester.pump(leaveAfter);
  [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ].forEach(binding.handleAppLifecycleStateChanged);
  await tester.pump(away);
  [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ].forEach(binding.handleAppLifecycleStateChanged);
}
