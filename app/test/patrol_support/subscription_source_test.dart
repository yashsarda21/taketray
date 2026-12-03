import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The subscription's Patrol flows (Phase 15, Task 15, D-240) cannot run here
/// (no device: they run on the S24 in Task 18), so what keeps them safe and
/// what they promise is guarded in the source: the seven flows and their
/// names, the tear-down that runs also when a flow fails and puts the fake
/// Google Play back, nothing written outside the app's own test folders, a
/// positive wait before every absence, the week moved before the resume that
/// reads it, and the other flows' starting state (no moment, six plan keys,
/// Settings rows revealed before they are tapped).
void main() {
  final flows = File('patrol_test/subscription_test.dart').readAsStringSync();
  final billing = File('patrol_test/support/test_billing.dart')
      .readAsStringSync();
  final onboarded = File('patrol_test/support/onboarded.dart')
      .readAsStringSync();
  final background = File('patrol_test/support/test_background.dart')
      .readAsStringSync();
  final ownTexts = File('patrol_test/support/own_texts.dart')
      .readAsStringSync();
  final lifecycle = File('patrol_test/support/lifecycle.dart')
      .readAsStringSync();
  final settings = File('patrol_test/settings_test.dart').readAsStringSync();
  final onboarding = File('patrol_test/onboarding_test.dart')
      .readAsStringSync();
  final practice = File('patrol_test/practice_guide_test.dart')
      .readAsStringSync();
  final kotlinHooks = File(
    'android/app/src/debug/kotlin/app/taketray/DebugBackgroundHooks.kt',
  ).readAsStringSync();

  /// The text of the function of [source] that starts with [signature], to
  /// its end.
  String bodyOf(String source, String signature) {
    final start = source.indexOf(signature);
    expect(start, greaterThanOrEqualTo(0), reason: '$signature exists');
    return source.substring(start, source.indexOf('\n}\n', start));
  }

  /// [source] without its comment lines, to read what the code does.
  String codeOf(String source) => [
    for (final line in source.split('\n'))
      if (!line.trimLeft().startsWith('//')) line,
  ].join('\n');

  /// [text] without its white space: the formatter decides where a line
  /// breaks, and a rule here is about the code.
  String squash(String text) => text.replaceAll(RegExp(r'\s+'), '');

  /// The position of [needle] in [text] (both without white space), which
  /// must be there.
  int at(String text, String needle) {
    final index = squash(text).indexOf(squash(needle));
    expect(index, greaterThanOrEqualTo(0), reason: '"$needle" is there');
    return index;
  }

  /// [text] is in the code, whatever the formatter did with the spaces and
  /// the line breaks.
  Matcher has(String text) => predicate<String>(
    (source) => squash(source).contains(squash(text)),
    'has the code $text',
  );

  /// The flow functions' bodies: every `Future<void> _name(_Env env)`.
  // Read on first use, inside a test (`bodyOf` expects).
  late final flowBodies = <String, String>{
    for (final m in RegExp(
      r'Future<void> (_\w+)\(_Env env\) async \{',
    ).allMatches(flows))
      m.group(1)!: bodyOf(flows, 'Future<void> ${m.group(1)}(_Env env)'),
  };

  group('subscription_test.dart', () {
    test('has the seven flows, named with no "/" (it breaks the Patrol '
        'runner)', () {
      // Titles are in single quotes, or double when they hold an apostrophe.
      final titles = [
        for (final m in RegExp(
          r'''patrolTest\(\s*(?:'([^']*)'|"([^"]*)")''',
        ).allMatches(flows))
          m.group(1) ?? m.group(2)!,
      ];
      expect(titles, [
        'The first tagging session brings the free-week sheet once',
        'The week ends: Plans once, then the gates',
        "Subscribe on the fake: You're subscribed, then unlocked",
        'A pending payment, then completed',
        'Restore with and without a plan',
        'Google Play unreachable',
        'The day-before reminder opens Plans',
      ]);
      for (final title in titles) {
        expect(title, isNot(contains('/')), reason: title);
      }
    });

    test('every flow runs through the one scenario', () {
      final calls = RegExp(r'patrolTest\(').allMatches(flows).length;
      final scenarios = RegExp(r'await _scenario\(')
          .allMatches(codeOf(flows))
          .length;
      expect(calls, 7);
      expect(scenarios, calls, reason: 'one scenario call per flow');
      expect(
        [
          for (final name in flowBodies.keys)
            if (flows.contains('body: $name')) name,
        ],
        hasLength(7),
        reason: 'every flow function is the body of one scenario',
      );
    });

    test('the clean-up runs after a failure and puts the fake back', () {
      final scenario = bodyOf(flows, 'Future<void> _scenario(');
      // The test's own failure is kept, the clean-up runs, then it is thrown.
      expect(scenario, has('} on Object catch (error, stack) {'));
      expect(scenario, has('failure = (error, stack);'));
      expect(
        at(scenario, 'failure = (error, stack);'),
        lessThan(at(scenario, 'await _cleanUp(')),
        reason: 'the clean-up comes after the body, however it ended',
      );
      // A tear-down too, for a failure before the body's own try.
      expect(scenario, has('addTearDown('));
      expect(scenario, has('TestBilling().reset()'));

      final cleanUp = bodyOf(flows, 'Future<void> _cleanUp(');
      expect(cleanUp, has('resetFakePlay('), reason: 'every flow resets');
      expect(
        cleanUp,
        has(r'clearKnownPlan($)'),
        reason: 'and forgets its plan',
      );
      expect(cleanUp, has('await step(env.media.cleanUp);'));
      expect(cleanUp, has('await step(restoreFolders);'));
      expect(cleanUp, has('Error.throwWithStackTrace(error, stack);'));
      // The folders are put back even when the fake or the week could not
      // be: every step is its own try.
      expect(cleanUp, has('Future<void> step('));
      expect(cleanUp, has('first ??= (error, stack);'));
    });

    test('every flow starts from a known plan: day 1, no moment shown, '
        'the fake as a cleared app has it', () {
      final scenario = bodyOf(flows, 'Future<void> _scenario(');
      expect(scenario, has('resetFakePlay('));
      expect(scenario, has('clearFreeWeekMoments('));
      // The last known plan and "a purchase was seen" too (T15 M2): a flow
      // that left either behind must not turn a later "ended" into "lapsed".
      expect(scenario, has(r'clearKnownPlan($)'));
      expect(
        at(scenario, r'clearKnownPlan($)'),
        lessThan(at(scenario, r'moveFreeWeek($, ago: Duration.zero)')),
        reason: 'the week is worked out from the cleared plan',
      );
      expect(scenario, has(r'moveFreeWeek($, ago: Duration.zero)'));
      expect(
        at(scenario, r'moveFreeWeek($, ago: Duration.zero)'),
        lessThan(at(scenario, 'await body(env);')),
        reason: 'the week is set before the flow starts',
      );
      // The real moments are what flows 1 and 2 are about: the shared
      // `onboardedOverrides` would fix them as shown.
      expect(flows, has('onboardedWithRealMoments'));
      expect(codeOf(flows), isNot(contains('onboardedOverrides')));
    });

    test('nothing is written outside the test folders, no screenshot, no '
        'Back in the shade', () {
      final code = codeOf(flows);
      for (final word in [
        'File(',
        'Directory(',
        'deleteSync',
        'writeAsString',
        'writeAsBytes',
        'takeScreenshot',
        'screenshot',
        'pressBack',
        'closeNotifications',
        'tapAt(',
        'uninstall',
        'pm clear',
      ]) {
        expect(code, isNot(contains(word)), reason: word);
      }
      // The only way media is made or removed is the debug hook of
      // `TestMedia`, which only ever touches the two test folders.
      expect(code, has('TestMedia.start()'));
      expect(code, has('media.cleanUp'));
    });

    test("the shade is closed with Home, and only TakeTray's own text is "
        'tapped in it', () {
      final reminder = flowBodies['_dayBeforeReminder']!;
      expect(reminder, has(r'openShade($)'));
      expect(reminder, has('OwnText.freeWeek()'));
      expect(reminder, has('tapNotification('));
      expect(codeOf(flows), isNot(contains('OwnText._(')));
      final cleanUp = bodyOf(flows, 'Future<void> _cleanUp(');
      expect(cleanUp, has(r'closeShade($)'));
    });

    test('the week is moved before the resume that reads it', () {
      final end = bodyOf(flows, 'Future<void> _endTheWeek(');
      expect(end, has(r'moveFreeWeek($, ago: freeWeekOver)'));
      expect(
        at(end, r'moveFreeWeek($, ago: freeWeekOver)'),
        lessThan(at(end, r'simulateResume($)')),
        reason: 'Plans once looks at the entitlement the resume asks for',
      );
      // And the reminder flow moves it to the day before, then fires.
      final reminder = flowBodies['_dayBeforeReminder']!;
      expect(
        at(reminder, r'moveFreeWeek($, ago: freeWeekEndsTomorrow)'),
        lessThan(at(reminder, 'fireFreeWeek')),
      );
    });

    test('the second resume waits for a positive sign before it says "no '
        'Plans"', () {
      final gates = flowBodies['_weekEndsThenGates']!;
      final second = at(gates, 'second resume');
      final absence = at(gates, r'expect($(PlansScreen).exists, isFalse');
      expect(second, lessThan(absence));
      final between = squash(gates).substring(second, absence);
      expect(between, contains(squash(r'simulateResume($)')));
      expect(
        between,
        contains(squash('plansAtEndShown()')),
        reason: 'it shows the flag that makes the absence mean something',
      );
      expect(between, contains(squash('pumpFor(')));
    });

    test('a locked action is checked after the sheet is seen: a positive wait '
        'before "nothing opened"', () {
      final helper = bodyOf(flows, 'Future<void> _expectLocked(');
      expect(
        at(helper, 'waitFor('),
        lessThan(at(helper, 'isFalse')),
        reason: 'the sheet is waited for before the screen is said absent',
      );
      expect(helper, has('find.byType(TagPlayerScreen)'));
      expect(helper, has('find.byType(AddFoldersScreen)'));
    });

    test('Subscribe shows Opening Google Play… before the dialog, and the '
        'plan unlocks Start tagging', () {
      final subscribe = flowBodies['_subscribe']!;
      expect(subscribe, has('_l10n.plansOpeningPlay'));
      expect(
        at(subscribe, '_l10n.plansOpeningPlay'),
        lessThan(at(subscribe, '_l10n.subscribedTitle')),
      );
      expect(subscribe, has('_l10n.subscribedDone'));
      expect(subscribe, has('TagPlayerScreen'));
    });

    test('the pending flow tells the fake, completes the payment and sees '
        'the snack', () {
      final pending = flowBodies['_pendingThenCompleted']!;
      expect(pending, has("nextBuy: 'pending'"));
      expect(pending, has(r'completePendingPayment($)'));
      expect(pending, has('_l10n.restoreActive'));
      expect(
        at(pending, r'completePendingPayment($)'),
        greaterThan(at(pending, '_l10n.plansPendingTitle')),
        reason: 'the callout is seen before the payment completes',
      );
    });

    test('Restore without a plan, then with one the app has not been told '
        'about', () {
      final restore = flowBodies['_restore']!;
      expect(restore, has('_l10n.restoreNoneTitle'));
      expect(restore, has("owned: 'yearly'"));
      expect(restore, has('askPlay: false'));
      expect(
        at(restore, '_l10n.restoreNoneTitle'),
        lessThan(at(restore, "owned: 'yearly'")),
      );
    });

    test('Google Play unreachable, then Try again after it is reachable', () {
      final down = flowBodies['_unreachable']!;
      expect(down, has('reachable: false'));
      expect(down, has('_l10n.plansErrorTitle'));
      expect(down, has('reachable: true'));
      expect(
        at(down, 'reachable: true'),
        lessThan(at(down, r'tapWhenStill($, _button(_l10n.plansTryAgain))')),
        reason: 'Try again is pressed once Play can be reached',
      );
    });

    test('the reminder flow waits for the notification before tapping it '
        'and asks for the Plans screen of the day before', () {
      final reminder = flowBodies['_dayBeforeReminder']!;
      expect(
        at(reminder, 'waitForShade('),
        lessThan(at(reminder, 'tapNotification(')),
      );
      expect(reminder, has('_l10n.plansTitleTrial'));
    });
  });

  group('the support the flows use', () {
    test('test_billing.dart has the four helpers of the brief', () {
      expect(billing, has('Future<void> setFakePlay('));
      expect(billing, has('Future<void> completePendingPayment('));
      expect(billing, has('Future<void> resetFakePlay('));
      expect(billing, has('Future<void> moveFreeWeek('));
      expect(billing, has("'app.taketray/test_billing'"));
    });

    test("moveFreeWeek goes through the app's own container and asks Play "
        'again (F20)', () {
      final move = bodyOf(billing, 'Future<void> moveFreeWeek(');
      expect(move, has('debugSetFreeWeek('));
      expect(move, has('.check()'));
      expect(move, has('now.subtract(ago)'));
    });

    test("clearKnownPlan clears the stored plan through the app's own "
        'container and makes the controller read it again (T15 M2)', () {
      final clear = bodyOf(billing, 'Future<void> clearKnownPlan(');
      expect(clear, has('debugClearPlan()'));
      expect(clear, has('invalidate(entitlementControllerProvider)'));
      expect(
        at(clear, 'debugClearPlan()'),
        lessThan(at(clear, 'invalidate(entitlementControllerProvider)')),
        reason: 'the rows go first, then the controller reads them again',
      );
      expect(clear, has('entitlementControllerProvider.future'));
    });

    test('setFakePlay asks Play again unless told not to', () {
      final set = bodyOf(billing, 'Future<void> setFakePlay(');
      expect(set, has('bool askPlay = true'));
      expect(set, has('if (askPlay)'));
    });

    test('test_background.dart has fireFreeWeek, and Kotlin answers to it', () {
      expect(background, has("invokeMethod<void>('fireFreeWeek')"));
      expect(kotlinHooks, contains('"fireFreeWeek"'));
      expect(background, has('static const int freeWeekId = 4;'));
    });

    test("OwnText has the free-week notification's title", () {
      expect(ownTexts, has('factory OwnText.freeWeek()'));
      expect(ownTexts, has("'Your free week ends tomorrow'"));
    });

    test('simulateResume pumps no frame while the state is paused, as the '
        'editor round trip does (T15 M1)', () {
      final resume = bodyOf(lifecycle, 'Future<void> simulateResume(');
      final paused = at(resume, 'AppLifecycleState.paused');
      final resumed = at(resume, 'AppLifecycleState.resumed');
      final between = resume.substring(
        resume.indexOf('AppLifecycleState.paused'),
        resume.lastIndexOf('AppLifecycleState.hidden'),
      );
      expect(paused, lessThan(resumed));
      expect(
        between,
        isNot(contains('pump(')),
        reason: 'a paused app draws nothing',
      );
      expect(between, has('Future<void>.delayed('));
    });

    test('lifecycle.dart has simulateResume, which ends on resumed', () {
      final resume = bodyOf(lifecycle, 'Future<void> simulateResume(');
      expect(resume, has('AppLifecycleState.paused'));
      expect(
        at(resume, 'AppLifecycleState.paused'),
        lessThan(at(resume, 'AppLifecycleState.resumed')),
      );
    });
  });

  group('the other flows start with no moment and a fresh week', () {
    test(
      'onboardedOverrides fixes both moments as shown, in a Patrol copy',
      () {
        expect(onboarded, has('class FixedMoments extends FreeWeekMoments'));
        expect(onboarded, has('freeWeekMomentsProvider.overrideWith('));
        expect(
          onboarded,
          has('() => FixedMoments(sheetShown: true, plansAtEndShown: true)'),
        );
        expect(
          onboarded,
          has('final List<Override> onboardedWithRealMoments'),
          reason: 'the subscription flows keep the real moments',
        );
        // The Patrol and unit trees import nothing from each other.
        expect(codeOf(onboarded), isNot(contains("import '../../test/")));
        expect(
          codeOf(onboarded),
          isNot(contains('support/fixed_moments.dart')),
        );
      },
    );

    for (final entry in {
      'onboarding_test.dart': onboarding,
      'practice_guide_test.dart': practice,
    }.entries) {
      test('${entry.key}: _firstLaunchKeys holds the six plan keys', () {
        final list = bodyOf(entry.value, 'const List<String> _firstLaunchKeys');
        for (final key in [
          'freeWeekStartedAtKey',
          'latestSeenAtKey',
          'lastKnownPlanKey',
          'purchaseEverSeenKey',
          'freeWeekSheetShownKey',
          'plansAtEndShownKey',
        ]) {
          expect(list, contains('PhoneStateRepository.$key'), reason: key);
        }
      });
    }

    test('settings_test.dart reveals a row before it taps it (the Subscription '
        'group is above them)', () {
      // Outside the two helpers, which are where the tap is made.
      final code = codeOf(settings)
          .replaceAll(bodyOf(settings, 'Future<void> _tapSwitch('), '')
          .replaceAll(bodyOf(settings, 'Future<void> _tapRow('), '');
      expect(code, isNot(contains(r'_switchOf($, still).tap()')));
      expect(
        RegExp(r'_switchOf\([^)]*\)\.tap\(\)').hasMatch(code),
        isFalse,
        reason: 'no switch is tapped where it stands',
      );
      expect(
        RegExp(r'_row\([^)]*\)\.tap\(\)').hasMatch(code),
        isFalse,
        reason: 'no row is tapped where it stands',
      );
      final reveal = bodyOf(settings, 'Future<void> _reveal(');
      expect(reveal, has('Scrollable.ensureVisible('));
      expect(reveal, has('hitTestable()'));
    });
  });
}
