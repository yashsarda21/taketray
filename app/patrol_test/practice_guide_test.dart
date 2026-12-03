import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:taketray/app.dart';
import 'package:taketray/data/database/app_database.dart';
import 'package:taketray/data/database/connection.dart';
import 'package:taketray/data/editors/edit_session_service.dart'
    show editorIconPx;
import 'package:taketray/data/repositories/phone_state_repository.dart';
import 'package:taketray/data/repositories/reels_repository.dart';
import 'package:taketray/data/repositories/settings_repository.dart';
import 'package:taketray/domain/models/app_settings.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/features/onboarding/view_models/onboarding_controller.dart';
import 'package:taketray/features/onboarding/views/access_step_screen.dart';
import 'package:taketray/features/onboarding/views/notifications_step_screen.dart';
import 'package:taketray/features/onboarding/views/reels_step_screen.dart';
import 'package:taketray/features/onboarding/views/welcome_screen.dart';
import 'package:taketray/features/practice_guide/practice_samples.dart'
    show practiceFolderName;
import 'package:taketray/features/practice_guide/practice_scope.dart';
import 'package:taketray/features/practice_guide/practice_seams.dart';
import 'package:taketray/features/practice_guide/view_models/practice_beats.dart';
import 'package:taketray/features/practice_guide/view_models/practice_run.dart';
import 'package:taketray/features/reels/views/reels_screen.dart';
import 'package:taketray/features/settings/views/settings_screen.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray/platform/editors_bridge.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

import 'support/editors_hooks.dart';
import 'support/lifecycle.dart';
import 'support/onboarded.dart';
import 'support/practice_finders.dart';
import 'support/reel_finders.dart' show tapWhenStill;
import 'support/system_dialogs.dart';
import 'support/test_media.dart';
import 'support/waiting.dart';

/// The first-run practice guide on the S24 (Phase 14, Task 12, D-224): from
/// the end of setup to **Finish**, a replay from Settings left with Back, and
/// every editor's hand-off. Run one file at a time, as the others.
///
/// **What it touches on the phone.** The app under test is TakeTray Dev
/// (`app.taketray.dev`), started from cleared app data. The guide makes no
/// video and no photo: its five sample clips are the app's own assets, copied
/// into the app's cache folder (`<cache>/practice/`) and deleted when the
/// guide ends. Nothing is written to Android's media library, so
/// `Movies/TakeTray Test/` and `Pictures/TakeTray Test/` stay empty: the flows
/// that run the whole guide end by asking the debug hook for TakeTray Dev's
/// own rows in those two folders (`deleteLeftovers`, which only ever lists and
/// deletes rows this app owns) and expect none. No screenshots.
///
/// - **No editor, store or share sheet ever opens.** The editors hook
///   (`app.taketray/test_editors`) records every intent instead of starting
///   it, and each flow ends by taking the record: it must be empty (a
///   practice run sends nothing, D-211). The editors' own installed answer is
///   the phone's (`clearInstalledOverride`): flow 3 reads it to know which
///   rows are enabled.
/// - **No permission is asked.** The guide never asks Android for anything;
///   flow 1 checks that no permission dialog shows after the Shooting mode
///   switch (the real one would ask for notifications). The onboarding steps
///   of flow 1 answer Android's own dialog with "Don't allow" and take
///   Manual mode, as `onboarding_test.dart` does.
/// - **The person's data is never touched.** Flow 1 reads every table of the
///   app's own database (but the settings, and the zone timeline that
///   Android's own events write) before **Start** and after **Finish**, and
///   they are equal; the settings differ by the two flags the guide marks
///   (`practiceGuideOffered` and `homeTipSeen`) and nothing else, so Shooting
///   mode is as it was. Nothing it reads is printed (D-10): only counts and
///   table names.
/// - **Taps are raw** (`tapLit`: wait for a hit, wait for the control to stop
///   moving, tap, one frame): the ring's halo never stops, so a settling tap
///   would wait its whole settle time on every beat.
/// - **Tear-down** runs also when a flow fails: a guide still on is ended
///   (Skip guide's own road), the app closed, the hooks put back, the flags
///   and the watched folders restored.
///
/// The words are the app's own (`AppLocalizations`), never typed twice.
void main() {
  _guideTest('From setup to Finish', _fromSetupToFinish, setup: true);
  _guideTest(
    'Replay from Settings, Back, Keep going, then Skip guide',
    _replayBackKeepGoingSkip,
  );
  _guideTest('Every installed editor opens its hand-off', _everyEditor);
}

// =============================================================== the flows

/// Flow 1: the first launch in Manual mode, the start card, **Start**, every
/// beat by its lit control to **Finish**, then the real Home as it was.
Future<void> _fromSetupToFinish(_Env env) async {
  final $ = env.$;

  // 1. The setup's steps (Manual mode), then the start card.
  await _setUpInManualMode($);
  final card = $(TtSheet);
  await waitFor(
    $,
    () => card.$(_l10n.guideStartTitle).exists,
    what: 'the practice start card after setup ends',
  );
  expect(card.$(_l10n.guideStart).exists, isTrue, reason: 'Start is offered');
  expect(card.$(_l10n.guideSkip).exists, isTrue, reason: 'Skip is offered');
  expect(
    await realContainerOf($).read(phoneStateRepositoryProvider).homeTipSeen(),
    isFalse,
    reason: "Home's tip is not seen yet",
  );
  final before = await _snapshot(env);
  debugPrint('before Start: ${before.summary}');
  final folder = await _practiceFolder($);
  expect(folder.existsSync(), isFalse, reason: 'no sample copies before Start');

  // 2. Start: the guide is on, on step 1.
  await card.$(_l10n.guideStart).tap();
  await waitFor(
    $,
    () => practiceRunOf($) != null,
    what: 'the practice run to start',
  );
  await waitForBeat($, PracticeBeat.on);
  expect(folder.existsSync(), isTrue, reason: 'the guide copied its samples');

  // 3. Every beat by its lit control.
  final installed = await _installedEditors($);
  final pick = _firstInstalled(installed);
  await _toEditorSheet($, noPermissionDialog: true);
  await _waitForRowsToShow($, installed);
  await tapLit($, editorRowOf(pick));
  await _expectHandoff($, pick);
  await tapLit($, find.widgetWithText(TtButton, _l10n.guideNext));
  await waitForBeat($, PracticeBeat.done);
  await tapLit($, find.widgetWithText(TtButton, _l10n.guideFinish));

  // 4. The real Home, with no tip and no snack, and the person's data as it
  // was.
  await waitFor(
    $,
    () => practiceRunOf($) == null && $(ReelsScreen).exists,
    what: 'the real Home after Finish',
  );
  // Finish marks the tip seen in the app's own flags, which were not set
  // before it (a wait on something not true already).
  await waitFor(
    $,
    () =>
        realContainerOf($)
                .read(onboardingControllerProvider)
                .value
                ?.homeTipSeen ==
            true &&
        !folder.existsSync(),
    what: 'Finish to mark the tip seen and the sample copies to be deleted',
  );
  await pumpFor($, const Duration(seconds: 2));
  expect(
    $(ReelsScreen).$(_l10n.shootingTipTitle).exists,
    isFalse,
    reason: 'Finish marks the tip seen: they have just learned it',
  );
  expect(
    find.byType(TtSnack).evaluate().length,
    0,
    reason: 'Finish shows no snack',
  );
  expect(
    $(WelcomeScreen).exists || $(SettingsScreen).exists,
    isFalse,
    reason: 'the person is on Home, not on another screen',
  );
  final phone = realContainerOf($).read(phoneStateRepositoryProvider);
  expect(await phone.homeTipSeen(), isTrue, reason: 'Finish marked the tip');
  expect(
    await phone.practiceGuideOffered(),
    isTrue,
    reason: 'Start marked the guide offered',
  );
  final after = await _snapshot(env);
  debugPrint('after Finish: ${after.summary}');
  expect(after.reels, before.reels, reason: 'the reels are as they were');
  expect(after.tables.keys, before.tables.keys);
  for (final table in before.tables.keys) {
    expect(
      after.tables[table] == before.tables[table],
      isTrue,
      reason: 'the rows of the "$table" table are as they were',
    );
  }
  expect(after.settings.keys.toSet().difference(before.settings.keys.toSet()), {
    PhoneStateRepository.practiceGuideOfferedKey,
    PhoneStateRepository.homeTipSeenKey,
  }, reason: 'the guide stored its two flags and nothing else');
  for (final key in before.settings.keys) {
    expect(
      after.settings[key] == before.settings[key],
      isTrue,
      reason: 'the "$key" setting is as it was',
    );
  }

  // 5. Nothing left the app.
  expect(
    await env.editors.takeRecordedIntents(),
    isEmpty,
    reason: 'a practice run starts no intent',
  );
  await _expectNoFilesAdded();
}

/// Flow 2: Replay the guide from Settings; Back opens Leave on the same beat;
/// Keep going keeps it; a second Back opens it again and a third closes it;
/// **Skip guide** ends the run and Settings says it was closed.
Future<void> _replayBackKeepGoingSkip(_Env env) async {
  final $ = env.$;
  await _replayFromSettings($);
  final reelId = factsNow($)!.reelId;
  final run = practiceRunOf($)!;

  // Back opens the Leave dialog, and the run stays on its beat under it.
  await $.platform.android.pressBack();
  await _waitForLeaveDialog($);
  expect(practiceRunOf($), same(run), reason: 'Back leaves nothing yet');
  expect(beatNow($), PracticeBeat.on);
  expect(
    _leaveAction(_l10n.guideLeave).evaluate().length,
    1,
    reason: 'Leave is offered',
  );

  // Keep going: the dialog closes, the same run, the same beat, lit again.
  await tapWhenStill($, _leaveAction(_l10n.guideKeepGoing));
  await waitFor(
    $,
    () => _leaveDialog.evaluate().isEmpty,
    what: 'the Leave dialog to close on Keep going',
  );
  expect(practiceRunOf($), same(run), reason: 'Keep going keeps the run');
  expect(factsNow($)!.reelId, reelId, reason: 'the same practice reel');
  await waitForBeat($, PracticeBeat.on);

  // Back again opens it, and Back with it open closes it (R14-10).
  await $.platform.android.pressBack();
  await _waitForLeaveDialog($);
  await $.platform.android.pressBack();
  await waitFor(
    $,
    () => _leaveDialog.evaluate().isEmpty,
    what: 'the Leave dialog to close on Back',
  );
  expect(practiceRunOf($), same(run), reason: 'Back on the dialog keeps it');
  await waitForBeat($, PracticeBeat.on);

  // Skip guide: Settings again, with the snack.
  await tapLit($, find.text(_l10n.guideSkipGuide));
  await _expectBackOnSettingsAfterSkip($);
  expect(
    await env.editors.takeRecordedIntents(),
    isEmpty,
    reason: 'a practice run starts no intent',
  );
  await _expectNoFilesAdded();
}

/// Flow 3: the phone's own answer to "which editors are installed" decides
/// which rows are enabled. A row that is greyed out does nothing when tapped
/// (R14-17: Patrol cannot uninstall an editor, so it is checked when the
/// phone has one missing; the widget test with the editors fake holds the
/// rest). Each enabled row is checked in a replay of its own: it opens the
/// hand-off of that editor and nothing is sent.
Future<void> _everyEditor(_Env env) async {
  final $ = env.$;
  final installed = await _installedEditors($);
  debugPrint(
    'installed editors: '
    '${[for (final e in installed.entries) '${e.key.name}=${e.value}']}',
  );
  var checked = 0;
  for (final pick in EditorPick.values) {
    if (!installed[pick]!) continue;
    await _replayFromSettings($);
    await _toEditorSheet($);
    await _waitForRowsToShow($, installed);

    // A greyed-out row does nothing: nothing opens, the sheet and the beat
    // stay (a positive wait came first: the rows show the phone's answer).
    final route = practiceRunOf($)!.router.state.uri.toString();
    for (final other in EditorPick.values) {
      if (installed[other]!) continue;
      await $.tester.tap(editorRowOf(other), warnIfMissed: false);
      await pumpFor($, const Duration(seconds: 1));
      expect(beatNow($), PracticeBeat.editor, reason: 'a greyed row is off');
      expect(
        practiceRunOf($)!.router.state.uri.toString(),
        route,
        reason: 'a greyed row opens no hand-off',
      );
      expect(editorListTarget().evaluate().length, 1, reason: 'sheet stays');
    }

    // The enabled row: its own hand-off.
    await tapLit($, editorRowOf(pick));
    await _expectHandoff($, pick);

    // Leave the replay by its own Skip guide, back on Settings.
    await tapLit($, find.text(_l10n.guideSkipGuide));
    await _expectBackOnSettingsAfterSkip($);
    checked++;
  }
  expect(
    checked,
    greaterThan(0),
    reason: 'Other app… is always enabled, so at least one row was checked',
  );
  expect(
    await env.editors.takeRecordedIntents(),
    isEmpty,
    reason: 'no hand-off sent anything',
  );
  await _expectNoFilesAdded();
}

// ================================================================== steps

/// Beats 1 to 6, up to the editor sheet open on the practice reel's page: the
/// switch on, **Add 5 sample clips**, the switch off, the To tag tab,
/// **Start tagging**, the reel chip twice, **Skip** on the bad take, the reel
/// chip twice, **See your reels**, the reel card and **Edit video**. Each beat
/// is waited for (its note and lit control up) before its tap.
///
/// With [noPermissionDialog], a check that the switch asked Android for
/// nothing.
Future<void> _toEditorSheet(
  PatrolIntegrationTester $, {
  bool noPermissionDialog = false,
}) async {
  final reelId = factsNow($)!.reelId;

  // Step 1: Shooting mode on. The real switch would ask for notifications.
  await waitForBeat($, PracticeBeat.on);
  await tapLit($, shootingSwitchTarget());
  await waitForBeat($, PracticeBeat.film);
  if (noPermissionDialog) {
    expect(
      await $.platform.mobile.isPermissionDialogVisible(
        timeout: const Duration(seconds: 2),
      ),
      isFalse,
      reason: 'the practice switch asks Android for nothing',
    );
  }

  // Step 2: the five sample clips land one by one.
  await tapLit($, addSamplesButton());
  await waitForBeat($, PracticeBeat.off);
  expect(factsNow($)!.recorded, practiceSampleCount);
  await waitFor(
    $,
    () => factsNow($)!.pending == practiceSampleCount,
    what:
        'all $practiceSampleCount sample clips to wait in the practice To tag',
  );

  // Step 3: Shooting mode off.
  await tapLit($, shootingSwitchTarget());
  await waitForBeat($, PracticeBeat.tab);

  // Step 4: To tag, Start tagging.
  await tapLit($, toTagTabTarget());
  await waitForBeat($, PracticeBeat.startTagging);
  await tapLit($, startTaggingTarget());

  // Step 5: the reel chip twice, Skip on the bad take, the chip twice. After
  // each tap the clip is stored and the player moves on before the next.
  Future<void> tag(
    Finder target, {
    required int kept,
    required int skipped,
  }) async {
    final shown = tagClipNow($);
    expect(shown, isNotNull, reason: 'the player shows a clip to tag');
    await tapLit($, target);
    await waitForTagged($, kept: kept, skipped: skipped);
    await waitForNextClip($, shown);
  }

  await waitForBeat($, PracticeBeat.tag);
  await tag(reelChipTarget(reelId), kept: 1, skipped: 0);
  await waitForBeat($, PracticeBeat.tag);
  await tag(reelChipTarget(reelId), kept: 2, skipped: 0);
  await waitForBeat($, PracticeBeat.skip);
  await tag(skipTarget(), kept: 2, skipped: 1);
  await waitForBeat($, PracticeBeat.tag);
  await tag(reelChipTarget(reelId), kept: 3, skipped: 1);
  await waitForBeat($, PracticeBeat.tag);
  await tag(reelChipTarget(reelId), kept: 4, skipped: 1);
  await waitForBeat($, PracticeBeat.sorted);
  expect(
    find.text(_l10n.guideSortedBody(4, 1)).evaluate(),
    isNotEmpty,
    reason: 'the note says 4 in the practice reel and 1 skipped',
  );
  await tapLit($, seeReelsTarget());

  // Step 6: the reel, Edit video, the editor sheet.
  await waitForBeat($, PracticeBeat.reel);
  await tapLit($, reelCardTarget(reelId));
  await waitForBeat($, PracticeBeat.edit);
  await tapLit($, editVideoTarget());
  await waitForBeat($, PracticeBeat.editor);
}

/// The hand-off page of [pick]: the guide's own page (the beat `send`, the
/// practice router at the hand-off's address) with the words for that editor.
Future<void> _expectHandoff(PatrolIntegrationTester $, EditorPick pick) async {
  await waitForBeat($, PracticeBeat.send);
  expect(
    practiceRunOf($)!.router.state.uri.toString(),
    Routes.practiceSendOf(pick),
    reason: 'the row opened its own hand-off',
  );
  final title = switch (pick) {
    EditorPick.vn => _l10n.guideSendTitleVn,
    EditorPick.other => _l10n.guideSendTitleShare,
    EditorPick.capcut => _l10n.guideSendTitle(_l10n.editorNameCapcut),
    EditorPick.edits => _l10n.guideSendTitle(_l10n.editorNameEdits),
  };
  await waitFor(
    $,
    () => find.text(title).evaluate().isNotEmpty,
    what: 'the hand-off page to say what happens next with this editor',
  );
}

/// Which editors the phone has installed, from the app's own bridge (the same
/// question the editor sheet asks). Other app… is always there (R14-14).
Future<Map<EditorPick, bool>> _installedEditors(
  PatrolIntegrationTester $,
) async {
  final apps = await realContainerOf($).read(editorsBridgeProvider).apps([
    for (final e in EditorApp.values) e.packageName,
  ], iconPx: editorIconPx);
  final byPackage = {for (final a in apps) a.packageName: a.installed};
  return {
    for (final pick in EditorPick.values)
      pick: pick.app == null || (byPackage[pick.app!.packageName] ?? false),
  };
}

/// The first editor of the sheet's order that is installed, or Other app….
EditorPick _firstInstalled(Map<EditorPick, bool> installed) => EditorPick.values
    .firstWhere((pick) => installed[pick]!, orElse: () => EditorPick.other);

/// The sheet draws every row as installed until the phone has answered:
/// waits until each row is as [installed] says (greyed out or not).
Future<void> _waitForRowsToShow(
  PatrolIntegrationTester $,
  Map<EditorPick, bool> installed,
) => waitFor(
  $,
  () => [
    for (final pick in EditorPick.values)
      editorRowOf(pick).evaluate().isNotEmpty &&
          $.tester.widget<TtListRow>(editorRowOf(pick)).off ==
              !installed[pick]!,
  ].every((ok) => ok),
  what: "the editor sheet's rows to show the phone's own answer",
);

/// Settings, then **Replay the guide**: the practice run starts on step 1.
Future<void> _replayFromSettings(PatrolIntegrationTester $) async {
  await $(TtNavPill).$(_l10n.navSettings).tap();
  await waitFor($, () => $(SettingsScreen).exists, what: 'Settings');
  final row = $(SettingsScreen)
      .$(TtListRow)
      .containing(_l10n.settingsReplayGuide);
  await row.scrollTo(
    view: find
        .descendant(
          of: find.byType(SettingsScreen),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await row.tap();
  await waitFor(
    $,
    () => practiceRunOf($) != null,
    what: 'the practice run to start from Settings',
  );
  await waitForBeat($, PracticeBeat.on);
}

/// After Skip guide (or Leave): the run is gone, the samples are deleted, and
/// the person is where the replay started: Settings, with the guide's snack.
Future<void> _expectBackOnSettingsAfterSkip(PatrolIntegrationTester $) async {
  final folder = await _practiceFolder($);
  await waitFor(
    $,
    () =>
        practiceRunOf($) == null &&
        $(SettingsScreen).exists &&
        find.text(_l10n.guideClosed).evaluate().isNotEmpty,
    what: 'Settings with "${_l10n.guideClosed}"',
  );
  await waitFor(
    $,
    () => !folder.existsSync(),
    what: 'the sample copies to be deleted',
  );
}

/// The Leave dialog (a `TtDialog` on the practice navigator).
final Finder _leaveDialog = find.byWidgetPredicate(
  (w) => w is TtDialog,
  description: 'TtDialog',
);

/// The dialog's action with [label].
Finder _leaveAction(String label) =>
    find.descendant(of: _leaveDialog, matching: find.text(label));

Future<void> _waitForLeaveDialog(PatrolIntegrationTester $) => waitFor(
  $,
  () => _leaveAction(_l10n.guideLeaveTitle).evaluate().isNotEmpty,
  what: 'the "${_l10n.guideLeaveTitle}" dialog',
);

/// Nothing was added to the two test folders: the debug hook lists and
/// deletes only the rows TakeTray Dev owns there, and finds none. No other
/// app's rows are listed or touched.
Future<void> _expectNoFilesAdded() async {
  final left = await const MethodChannel(TestMedia.channelName)
      .invokeMapMethod<String, int>('deleteLeftovers');
  expect(left?['deleted'], 0, reason: 'the guide added no file');
  expect(left?['refused'], 0, reason: 'no row of another package either');
}

/// `<cache>/practice/`: the app's own folder of the guide's sample copies.
Future<Directory> _practiceFolder(PatrolIntegrationTester $) async {
  final cache = await realContainerOf($).read(practiceCacheDirProvider.future);
  return Directory('${cache.path}/$practiceFolderName');
}

/// What the person's own database holds: the rows of every table but the
/// settings and the zone timeline (which Android's own events write), as text
/// to compare and never to print; the settings by key; and the reel count by
/// the repository.
class _Snapshot {
  _Snapshot(this.tables, this.settings, this.reels);

  final Map<String, String> tables;
  final Map<String, String> settings;
  final int reels;

  /// Counts only (D-10).
  String get summary =>
      '${tables.length} tables, ${settings.length} settings, $reels reels';
}

Future<_Snapshot> _snapshot(_Env env) async {
  final db = env.database;
  final tables = <String, String>{};
  final settings = <String, String>{};
  for (final table in db.allTables) {
    final name = table.actualTableName;
    final rows = await db
        .customSelect('SELECT * FROM "$name" ORDER BY rowid')
        .get();
    if (name == db.settings.actualTableName) {
      for (final row in rows) {
        settings['${row.data['key']}'] = '${row.data['value']}';
      }
    } else if (name != db.zoneTimeline.actualTableName) {
      tables[name] = [for (final row in rows) '${row.data}'].join('\n');
    }
  }
  final reels = await realContainerOf(env.$)
      .read(reelsRepositoryProvider)
      .watchAll()
      .first;
  return _Snapshot(tables, settings, reels.length);
}

/// The setup's steps with every ask answered "no" (the 10A Manual mode road,
/// as `onboarding_test.dart` does): the welcome, **Get started**, **Allow
/// access**, "Don't allow", **Continue in Manual mode**, **Not now**,
/// **Skip for now**; Reels follows, with the start card on it.
Future<void> _setUpInManualMode(PatrolIntegrationTester $) async {
  final welcome = $(WelcomeScreen);
  await waitFor($, () => welcome.exists, what: 'the welcome');
  await welcome.$(_l10n.welcomeGetStarted).tap();
  final access = $(AccessStepScreen);
  await waitFor(
    $,
    () => access.$(_l10n.accessBeforeTitle).exists,
    what: 'the video access step, before access is asked',
  );
  await access.$(_l10n.accessAllow).tap();
  await tapNativeView($, denyButton);
  await waitFor(
    $,
    () => access.$(_l10n.accessDeniedTitle).exists,
    what: "the denied look after Don't allow",
  );
  await access.$(_l10n.accessContinueManual).tap();
  await waitFor(
    $,
    () => $(NotificationsStepScreen).$(_l10n.notificationsStepNotNow).exists,
    what: 'the notifications step',
  );
  await $(NotificationsStepScreen).$(_l10n.notificationsStepNotNow).tap();
  final reelsStep = $(ReelsStepScreen);
  await waitFor($, () => reelsStep.exists, what: 'the reels step');
  await reelsStep.$(_l10n.reelsStepSkip).tap();
  await waitFor($, () => $(ReelsScreen).exists, what: 'Reels after Skip');
}

// ============================================================ the test frame

/// A test of this file: the data prepared, the app pumped (with the real
/// first-launch flags when [setup], else onboarded), [body] run, and the
/// tear-down always run, also when [body] fails.
void _guideTest(
  String description,
  Future<void> Function(_Env env) body, {
  bool setup = false,
}) {
  patrolTest(description, config: _liveConfig, timeout: _testTimeout, (
    $,
  ) async {
    final env = _Env($);
    (Object, StackTrace)? failure;
    try {
      // Inside the try: a throw while preparing still reaches the
      // tear-down, which puts everything back.
      await env.prepare(setup: setup);
      await body(env);
    } on Object catch (error, stack) {
      failure = (error, stack);
    }
    await env.tearDown(failure: failure);
  });
}

/// What a flow gets, and what its tear-down puts back.
class _Env {
  _Env(this.$);

  final PatrolIntegrationTester $;
  final EditorsHooks editors = EditorsHooks();
  AppSettings? _settingsBefore;

  /// The app's own database through the running app's container.
  AppDatabase get database => realContainerOf($).read(appDatabaseProvider);

  Future<void> prepare({required bool setup}) async {
    // Rows a crashed run left in the test folders go, and the hook's own
    // tear-down runs at the end of the test.
    await TestMedia.start();
    await _withDatabase((c) async {
      final db = c.read(appDatabaseProvider);
      final settings = c.read(settingsRepositoryProvider);
      _settingsBefore = await settings.load();
      await _resetFlags(db);
      await settings.save(const AppSettings(watchedFolders: [testFolder]));
    });
    await editors.clearInstalledOverride();
    await editors.recordIntents(true);
    await restoreResumedLifecycle($);
    await $.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: setup ? const [] : onboardedOverrides,
        child: const TakeTrayApp(),
      ),
    );
    if (!setup) {
      await waitFor(
        $,
        () => $(ReelsScreen).exists,
        what: 'Reels (the app starts onboarded)',
      );
    }
  }

  /// Each step runs even when one before it threw; then the first error is
  /// thrown: the flow's own [failure] when there is one.
  Future<void> tearDown({(Object, StackTrace)? failure}) async {
    var first = failure;
    Future<void> step(Future<void> Function() run) async {
      try {
        await run();
      } on Object catch (error, stack) {
        first ??= (error, stack);
      }
    }

    // A guide a failed flow left on is ended by the road Skip guide takes.
    await step(() async {
      if (find.byType(TakeTrayApp).evaluate().isEmpty) return;
      final container = realContainerOf($);
      if (container.read(practiceRunnerProvider) == null) return;
      await container
          .read(practiceRunnerProvider.notifier)
          .end(PracticeEnd.skip)
          .timeout(const Duration(seconds: 15));
    });
    await step(() async {
      await $.tester.pumpWidget(const SizedBox.shrink());
      await $.tester.pump(const Duration(milliseconds: 500));
    });
    await step(() async {
      await editors.recordIntents(false);
      await editors.clearInstalledOverride();
    });
    await step(
      () => _withDatabase((c) async {
        await _resetFlags(c.read(appDatabaseProvider));
        final before = _settingsBefore;
        if (before != null) {
          await c.read(settingsRepositoryProvider).save(before);
        }
      }),
    );
    if (first case (final error, final stack)) {
      Error.throwWithStackTrace(error, stack);
    }
  }
}

/// The rows of the `settings` table that say what the app remembers about the
/// first launch (the onboarding flags and the practice guide offer), about
/// asking, about the media it has seen, and about the free week and the plan
/// (Phase 15, F25): all put back to "never" so a flow starts as a fresh
/// install would, as `onboarding_test.dart` does.
const List<String> _firstLaunchKeys = [
  PhoneStateRepository.onboardingDoneKey,
  PhoneStateRepository.introPlayedKey,
  PhoneStateRepository.homeTipSeenKey,
  PhoneStateRepository.practiceGuideOfferedKey,
  PhoneStateRepository.notificationsAskedKey,
  PhoneStateRepository.mediaAccessWasFullKey,
  PhoneStateRepository.folderTipSeenKey,
  PhoneStateRepository.shootingModeKey,
  PhoneStateRepository.volumeVersionsKey,
  PhoneStateRepository.rematchWindowsKey,
  PhoneStateRepository.copyJobPlanKey,
  // The free week and the plan (Phase 15): a flow starts on day 1 of a fresh
  // week, with no moment shown and no plan remembered.
  PhoneStateRepository.freeWeekStartedAtKey,
  PhoneStateRepository.latestSeenAtKey,
  PhoneStateRepository.lastKnownPlanKey,
  PhoneStateRepository.purchaseEverSeenKey,
  PhoneStateRepository.freeWeekSheetShownKey,
  PhoneStateRepository.plansAtEndShownKey,
];

Future<void> _resetFlags(AppDatabase db) =>
    (db.delete(db.settings)..where((s) => s.key.isIn(_firstLaunchKeys))).go();

/// Runs [run] with a container of its own that is closed afterwards (the
/// database is closed first, then the container disposed), so the app opens
/// the database fresh.
Future<T> _withDatabase<T>(Future<T> Function(ProviderContainer c) run) async {
  final container = ProviderContainer();
  try {
    return await run(container).timeout(const Duration(seconds: 30));
  } finally {
    await container.read(appDatabaseProvider).close();
    container.dispose();
  }
}

/// The app's own words, in English (the tests are run with the phone in
/// English, as the other Patrol tests are).
final AppLocalizations _l10n = lookupAppLocalizations(const Locale('en'));

// The halo and a snack count down: never wait for the screen to settle, only
// for the thing the test is about.
const PatrolTesterConfig _liveConfig = PatrolTesterConfig(
  settleTimeout: Duration(seconds: 2),
  existsTimeout: Duration(seconds: 30),
  visibleTimeout: Duration(seconds: 30),
  printLogs: true,
);

/// Set above the longest a flow can take with every wait running to its own
/// bound (flow 3 replays the whole guide once per enabled editor, about a
/// minute each), so it cannot fire before they do.
const Timeout _testTimeout = Timeout(Duration(minutes: 15));
