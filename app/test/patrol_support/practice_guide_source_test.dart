import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The practice guide's Patrol flows (Phase 14, Task 12, D-224) cannot run
/// here (no device: they run on the S24 in Task 14), so what keeps them safe
/// and what they promise is guarded in the source: the three flows and their
/// names, the tear-down on failure, nothing sent and nothing written to the
/// phone's media, raw taps while the halo runs, a positive wait before every
/// absence, the editor's simulated return, and the flows that meet the start
/// card.
void main() {
  final guide = File('patrol_test/practice_guide_test.dart').readAsStringSync();
  final finders = File('patrol_test/support/practice_finders.dart')
      .readAsStringSync();
  final lifecycle = File('patrol_test/support/lifecycle.dart')
      .readAsStringSync();
  final ready = File('patrol_test/support/ready_question.dart')
      .readAsStringSync();
  final onboarding = File('patrol_test/onboarding_test.dart')
      .readAsStringSync();
  final share = File('patrol_test/share_test.dart').readAsStringSync();
  final editors = File('patrol_test/editors_test.dart').readAsStringSync();
  final photos = File('patrol_test/photos_test.dart').readAsStringSync();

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

  group('practice_guide_test.dart', () {
    test('has the three flows, named with no "/" (it breaks the Patrol '
        'runner)', () {
      final calls = RegExp(r"_guideTest\(\s*((?:'[^']*'\s*)+),")
          .allMatches(guide)
          .toList();
      // The helper's own definition is `void _guideTest(` with a String.
      final titles = [
        for (final m in calls)
          RegExp("'([^']*)'")
              .allMatches(m.group(1)!)
              .map((t) => t.group(1))
              .join(),
      ];
      expect(titles, [
        'From setup to Finish',
        'Replay from Settings, Back, Keep going, then Skip guide',
        'Every installed editor opens its hand-off',
      ]);
      for (final title in titles) {
        expect(title, isNot(has('/')), reason: title);
      }
      expect(
        RegExp(r'patrolTest\(').allMatches(guide),
        hasLength(1),
        reason: 'one wrapper makes every test',
      );
    });

    test('every flow runs in the shell: the data prepared, the tear-down run '
        'also on failure, the first error thrown last', () {
      final shell = bodyOf(guide, 'void _guideTest(');
      expect(shell, has('failure = (error, stack)'));
      expect(shell, has('env.tearDown(failure: failure)'));
      expect(
        at(shell, 'env.prepare('),
        lessThan(at(shell, 'await body(env)')),
        reason: 'inside the same try as the body',
      );
      final tearDown = bodyOf(guide, 'Future<void> tearDown(');
      expect(tearDown, has('first ??= (error, stack)'));
      expect(tearDown, has('Error.throwWithStackTrace(error, stack)'));
      final order = [
        'practiceRunnerProvider.notifier',
        'SizedBox.shrink()',
        'recordIntents(false)',
        '_resetFlags(',
        '.save(before)',
      ].map((text) => at(tearDown, text)).toList();
      expect(order, orderedEquals([...order]..sort()));
      expect(tearDown, has('end(PracticeEnd.skip)'));
    });

    test('nothing is ever sent: the recorder is on before the app starts, '
        'and each flow takes an empty record at its end', () {
      final prepare = bodyOf(guide, 'Future<void> prepare(');
      expect(
        at(prepare, 'recordIntents(true)'),
        lessThan(at(prepare, 'pumpWidget(')),
      );
      expect(
        at(prepare, 'clearInstalledOverride()'),
        lessThan(at(prepare, 'pumpWidget(')),
        reason: 'the phone answers for the editors, not a leftover override',
      );
      for (final flow in [
        'Future<void> _fromSetupToFinish(',
        'Future<void> _replayBackKeepGoingSkip(',
        'Future<void> _everyEditor(',
      ]) {
        final body = bodyOf(guide, flow);
        expect(body, has('takeRecordedIntents()'), reason: flow);
        expect(body, has('isEmpty'), reason: flow);
        expect(body, has('_expectNoFilesAdded()'), reason: flow);
      }
    });

    test('only the app and the two test folders: no file written, nothing '
        'outside them listed, no screenshot, no adb', () {
      final code = codeOf(guide);
      for (final banned in [
        'screenshot',
        'adb',
        'insertVideo',
        'insertPhoto',
        'File(',
        'writeAsBytes',
        "'Movies",
        "'Pictures",
      ]) {
        expect(code, isNot(has(banned)), reason: banned);
      }
      final noFiles = bodyOf(guide, 'Future<void> _expectNoFilesAdded(');
      expect(noFiles, has("'deleteLeftovers'"));
      expect(noFiles, has("left?['deleted'], 0"));
      expect(noFiles, has("left?['refused'], 0"));
      expect(guide, has('await TestMedia.start()'));
      // The only folder the flows name is the app's own sample folder.
      expect(guide, has('Directory('));
      expect(guide, has(r"'${cache.path}/$practiceFolderName'"));
    });

    test('every beat is waited for, then tapped raw: no settling tap, no '
        'sleep, no fixed pump on the lit controls', () {
      final code = codeOf(guide);
      expect(code, isNot(has('pumpAndSettle')));
      expect(code, isNot(has('Future.delayed')));
      expect(code, isNot(has('sleep(')));
      final steps = bodyOf(guide, 'Future<void> _toEditorSheet(');
      expect(steps, isNot(has('.tap()')));
      expect(RegExp(r'tapLit\(').allMatches(steps).length, 9);
      // The beats in order, each waited for before its control is tapped.
      final beats = [
        'PracticeBeat.on',
        'PracticeBeat.film',
        'PracticeBeat.off',
        'PracticeBeat.tab',
        'PracticeBeat.startTagging',
        'PracticeBeat.tag',
        'PracticeBeat.skip',
        'PracticeBeat.sorted',
        'PracticeBeat.reel',
        'PracticeBeat.edit',
        'PracticeBeat.editor',
      ].map((beat) => at(steps, 'waitForBeat(\$, $beat)')).toList();
      expect(beats, orderedEquals([...beats]..sort()));
      for (final target in [
        'shootingSwitchTarget()',
        'addSamplesButton()',
        'toTagTabTarget()',
        'startTaggingTarget()',
        'reelChipTarget(reelId)',
        'skipTarget()',
        'seeReelsTarget()',
        'reelCardTarget(reelId)',
        'editVideoTarget()',
      ]) {
        expect(steps, has(target), reason: target);
      }
      // Two chips, Skip, two chips: each one stored before the next beat.
      expect(steps, has('kept: 1, skipped: 0'));
      expect(steps, has('kept: 2, skipped: 0'));
      expect(steps, has('kept: 2, skipped: 1'));
      expect(steps, has('kept: 3, skipped: 1'));
      expect(steps, has('kept: 4, skipped: 1'));
    });

    test('flow 1: the real Home after Finish has no tip and no snack, the '
        'real database is as it was, and the guide asked Android for '
        'nothing', () {
      final flow = bodyOf(guide, 'Future<void> _fromSetupToFinish(');
      // Setup in Manual mode, then the card, then Start.
      expect(
        at(flow, '_setUpInManualMode('),
        lessThan(at(flow, 'guideStartTitle')),
      );
      expect(
        at(flow, 'guideStartTitle'),
        lessThan(at(flow, 'await _snapshot(env)')),
      );
      expect(
        at(flow, 'await _snapshot(env)'),
        lessThan(at(flow, r'card.$(_l10n.guideStart).tap()')),
        reason: 'the database is read before Start',
      );
      expect(flow, has(r'_toEditorSheet($, noPermissionDialog: true)'));
      expect(flow, has('_firstInstalled(installed)'));
      expect(flow, has('guideNext'));
      expect(flow, has('guideFinish'));
      // A positive wait (the real Home, the tip marked seen in the app's own
      // flags, which were not set before Finish, the samples gone) before
      // each absence.
      final home = at(flow, 'the real Home after Finish');
      final loaded = at(flow, 'Finish to mark the tip seen');
      expect(flow, has('.value?.homeTipSeen=='));
      // Each tag waits for the player to move on, not for a guessed pause.
      expect(guide, has(r'waitForNextClip($, shown)'));
      expect(guide, isNot(has('Duration(milliseconds: 600)')));
      final noTip = at(flow, 'shootingTipTitle');
      final noSnack = at(flow, 'find.byType(TtSnack)');
      final after = squash(flow).lastIndexOf(squash('await _snapshot(env)'));
      expect(home, lessThan(loaded));
      expect(loaded, lessThan(noTip));
      expect(noTip, lessThan(noSnack));
      expect(noSnack, lessThan(after), reason: 'read after every absence');
      expect(after, greaterThan(at(flow, 'guideFinish')));
      // Every table equal, the settings differ by the two flags only.
      expect(flow, has('after.tables[table] == before.tables[table]'));
      expect(flow, has('practiceGuideOfferedKey'));
      expect(flow, has('homeTipSeenKey'));
      expect(flow, has('after.reels, before.reels'));
      final snapshot = bodyOf(guide, 'Future<_Snapshot> _snapshot(');
      expect(snapshot, has('db.allTables'));
      expect(snapshot, has('watchAll().first'));
      // The tables are compared and never printed (D-10).
      expect(guide, has('String get summary'));
      expect(
        RegExp(r'debugPrint\(').allMatches(guide).length,
        3,
        reason: 'two summaries and the installed answer: counts and names',
      );
    });

    test('flow 2: Back, Keep going, Back twice, then Skip guide and the '
        'snack on Settings', () {
      final flow = bodyOf(guide, 'Future<void> _replayBackKeepGoingSkip(');
      expect(RegExp(r'pressBack\(').allMatches(flow), hasLength(3));
      expect(
        at(flow, 'guideKeepGoing'),
        lessThan(at(flow, 'guideSkipGuide')),
        reason: 'Keep going before Skip guide',
      );
      expect(flow, has('same(run)'));
      expect(flow, has('PracticeBeat.on'));
      expect(flow, has('_expectBackOnSettingsAfterSkip('));
      final back = bodyOf(
        guide,
        'Future<void> _expectBackOnSettingsAfterSkip(',
      );
      expect(back, has(r'practiceRunOf($) == null'));
      expect(back, has(r'$(SettingsScreen).exists'));
      expect(back, has('guideClosed'));
      expect(back, has('folder.existsSync()'));
    });

    test('flow 3: the phone answers which rows are on; a greyed row is '
        'tapped through the tester and does nothing; each enabled row has '
        'a replay of its own', () {
      final flow = bodyOf(guide, 'Future<void> _everyEditor(');
      expect(flow, has('_installedEditors('));
      expect(flow, isNot(has('setInstalled(')));
      expect(flow, isNot(has('allInstalled(')));
      expect(flow, has('if (!installed[pick]!) continue;'));
      expect(
        at(flow, '_replayFromSettings('),
        lessThan(at(flow, '_waitForRowsToShow(')),
        reason: 'the rows show the phone answer before anything is tapped',
      );
      expect(
        at(flow, '_waitForRowsToShow('),
        lessThan(at(flow, 'warnIfMissed: false')),
      );
      expect(flow, has('PracticeBeat.editor'));
      expect(flow, has('_expectHandoff('));
      expect(flow, has('guideSkipGuide'));
      expect(flow, has('checked'));
      final handoff = bodyOf(guide, 'Future<void> _expectHandoff(');
      expect(handoff, has('Routes.practiceSendOf(pick)'));
      for (final title in [
        'guideSendTitleVn',
        'guideSendTitleShare',
        'guideSendTitle(_l10n.editorNameCapcut)',
        'guideSendTitle(_l10n.editorNameEdits)',
      ]) {
        expect(handoff, has(title), reason: title);
      }
      final installed = bodyOf(guide, 'Future<Map<EditorPick, bool>> _install');
      expect(installed, has('pick.app == null ||'));
    });

    test('flow 3 and 2 start onboarded (no start card in the way), flow 1 '
        'with the real flags reset', () {
      final prepare = bodyOf(guide, 'Future<void> prepare(');
      expect(prepare, has('setup ? const [] : onboardedOverrides'));
      expect(prepare, has('_resetFlags(db)'));
      expect(prepare, has('watchedFolders: [testFolder]'));
      expect(
        at(prepare, 'restoreResumedLifecycle('),
        lessThan(at(prepare, 'pumpWidget(')),
      );
      expect(
        guide,
        has(
          "_guideTest('From setup to Finish', _fromSetupToFinish, setup: true)",
        ),
      );
      expect(guide, has('PhoneStateRepository.practiceGuideOfferedKey,'));
    });
  });

  group('the lit-control finders', () {
    test('waitForBeat is a positive wait on the beat, its control and its '
        'note', () {
      final wait = finders.substring(
        finders.indexOf('Future<void> waitForBeat('),
        finders.indexOf('Future<void> tapLit('),
      );
      expect(wait, has(r'beatNow($) != beat'));
      expect(wait, has('litTargetOf(beat'));
      expect(wait, has('guideStep(stepOf(beat))'));
      expect(wait, has('find.text(note.title)'));
      expect(wait, has('timeout'));
    });

    test('every lit control is found by its PracticeTargets id, and the '
        'tap waits for a hit and a still target without settling', () {
      for (final id in [
        'shootingSwitch',
        'shootingCard',
        'addSamples',
        'toTagTab',
        'startTagging',
        'reelChip(reelId)',
        'skip',
        'seeReels',
        'reelCard(reelId)',
        'editVideo',
        'editorList',
      ]) {
        expect(finders, has('PracticeTargets.$id'), reason: id);
      }
      expect(finders, has(r'tapWhenStill($, target)'));
      expect(finders, isNot(has('pumpAndSettle')));
      expect(finders, has(r"'editor-row-${pick.name}'"));
    });
  });

  group('simulateEditorRoundTrip', () {
    test('sends the editor taking the front and the person coming back, in '
        "Android's order, with the front inside the 2 s window", () {
      final trip = bodyOf(lifecycle, 'Future<void> simulateEditorRoundTrip(');
      expect(trip, has('Duration after = const Duration(milliseconds: 300)'));
      expect(trip, has('Duration away = const Duration(seconds: 2)'));
      expect(trip, has('after < const Duration(seconds: 2)'));
      const front =
          'AppLifecycleState.inactive, AppLifecycleState.hidden, '
          'AppLifecycleState.paused,';
      const back =
          'AppLifecycleState.hidden, AppLifecycleState.inactive, '
          'AppLifecycleState.resumed,';
      final order = [
        front,
        'Future<void>.delayed(away)',
        back,
      ].map((text) => at(trip, text)).toList();
      expect(order, orderedEquals([...order]..sort()));
      expect(trip, has('SystemChannels.lifecycle.name'));
      expect(
        at(trip, 'restoreResumedLifecycle('),
        lessThan(at(trip, 'pumpFor(')),
      );
    });
  });

  group('the Ready question flows (D-212)', () {
    test('the absence check lasts 3 s, every frame, and follows a positive '
        'sign', () {
      final check = bodyOf(ready, 'Future<void> expectNoReadyQuestion(');
      expect(check, has('Duration within = const Duration(seconds: 3)'));
      expect(check, has('question.evaluate().length'));
      expect(check, has(r'await $.tester.pump('));
    });

    test('editors_test.dart: both CapCut sends assert no question, the '
        'first flow then sends again with the simulated return', () {
      for (final flow in [
        'Future<void> _capcutSend(',
        'Future<void> _chooseClips(',
      ]) {
        final body = bodyOf(editors, flow);
        final banner = at(body, 'reelEditingIn(_l10n.editorNameCapcut)');
        expect(
          at(body, r'expectNoReadyQuestion($, reel.name)'),
          greaterThan(banner),
          reason: '$flow: a positive sign first',
        );
      }
      final choose = bodyOf(editors, 'Future<void> _chooseClips(');
      expect(choose, isNot(has('statusReady')));
      final send = bodyOf(editors, 'Future<void> _capcutSend(');
      final absent = at(send, 'expectNoReadyQuestion(');
      final done = at(send, '_doneEditing(');
      final second = at(send, '_simulateReturnFromEditor(');
      final answer = at(send, 'statusReady');
      expect(done, greaterThan(absent));
      expect(second, greaterThan(done));
      expect(answer, greaterThan(second));
      final returned = bodyOf(
        editors,
        'Future<void> _simulateReturnFromEditor(',
      );
      expect(
        at(returned, 'find.text(snack)'),
        lessThan(at(returned, 'simulateEditorRoundTrip(')),
        reason: 'the question is armed before the editor takes the front',
      );
      // The Published question keeps its flow, answered after Done editing.
      expect(
        bodyOf(editors, 'Future<void> _doneEditing('),
        has('statusPublished'),
      );
    });

    test('photos_test.dart: the split send holds the copy back and the '
        'question waits under the copy screens', () {
      expect(photos, has('const int _slowCopyMs = 8000;'));
      expect(photos, has('Future<void> _expectCopyScreensHoldTheQuestion('));
      expect(photos, isNot(has('_settleAfterCapcut')));
    });
  });

  group('the flows that meet the start card (F13, D-222)', () {
    test('onboarding_test.dart: flows 1 and 2 answer it with Skip, then see '
        'the tip; flow 4 starts with it answered', () {
      final skip = bodyOf(onboarding, 'Future<void> _skipStartCard(');
      expect(skip, has('guideStartTitle'));
      expect(skip, has('guideStart).exists'));
      expect(skip, has('guideSkip).exists'));
      expect(skip, has('guideSkip).tap()'));
      expect(skip, has('practiceGuideOffered()'));
      expect(
        at(skip, 'isFalse'),
        lessThan(at(skip, 'guideSkip).tap()')),
        reason: 'nothing is stored while the card shows',
      );
      for (final flow in [
        'Future<void> _freshFullAccess(',
        'Future<void> _manualMode(',
      ]) {
        final body = bodyOf(onboarding, flow);
        expect(
          at(body, '_skipStartCard('),
          lessThan(
            at(body, "shootingTipTitle).exists,\n    what: 'the one-time tip"),
          ),
          reason: '$flow: the tip waits for the card',
        );
      }
      final prepare = bodyOf(onboarding, 'Future<void> _prepare(');
      expect(prepare, has('markPracticeGuideOffered()'));
      // The first-launch keys are reset with the offer flag.
      expect(onboarding, has('PhoneStateRepository.practiceGuideOfferedKey,'));
    });

    test('share_test.dart flow 4 marks the guide offered when onboarding '
        'is not done, so the card does not open over the held reel page', () {
      final prepare = squash(bodyOf(share, 'Future<void> _prepare('));
      final split = at(prepare, '}else{');
      expect(prepare.substring(split), has('phone.markPracticeGuideOffered()'));
      expect(
        prepare.substring(0, split),
        isNot(has('markPracticeGuideOffered')),
      );
    });
  });
}
