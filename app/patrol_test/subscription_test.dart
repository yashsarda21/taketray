import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:taketray/app.dart';
import 'package:taketray/data/background/background_sync.dart';
import 'package:taketray/data/database/connection.dart';
import 'package:taketray/data/repositories/clips_repository.dart';
import 'package:taketray/data/repositories/phone_state_repository.dart';
import 'package:taketray/data/repositories/reels_repository.dart';
import 'package:taketray/data/repositories/settings_repository.dart';
import 'package:taketray/domain/models/enums.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/models/reel.dart';
import 'package:taketray/features/add_videos/views/add_folders_screen.dart';
import 'package:taketray/features/add_videos/views/add_grid_screen.dart';
import 'package:taketray/features/reels/views/clip_viewer_screen.dart';
import 'package:taketray/features/reels/views/reel_detail_screen.dart';
import 'package:taketray/features/reels/views/reels_screen.dart';
import 'package:taketray/features/settings/views/settings_screen.dart';
import 'package:taketray/features/shooting_mode/view_models/shooting_mode_controller.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/features/subscription/views/plans_screen.dart';
import 'package:taketray/features/subscription/views/subscription_screen.dart';
import 'package:taketray/features/tagging/view_models/tag_session_controller.dart';
import 'package:taketray/features/tagging/views/tag_player_screen.dart';
import 'package:taketray/features/tagging/views/to_tag_screen.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray_ui/taketray_ui.dart';

import 'support/lifecycle.dart';
import 'support/onboarded.dart';
import 'support/own_texts.dart';
import 'support/player_finders.dart' show dockChip;
import 'support/reel_finders.dart'
    show newReelButton, reelCardOf, tapClipTile, tapWhenStill;
import 'support/shade.dart';
import 'support/system_dialogs.dart';
import 'support/test_background.dart';
import 'support/test_billing.dart';
import 'support/test_media.dart';
import 'support/waiting.dart';

/// The free week, read-only and buying, on the S24 against TakeTray Dev's fake
/// Google Play (Phase 15, Task 15, D-240; the flows D-224 listed, amended).
/// Run one file at a time, as the others.
///
/// **Why the fake.** TakeTray Dev (`app.taketray.dev`) is no Play listing, so
/// it cannot buy anything. Its Google Play is `FakeGooglePlay`, a debug-only
/// stand-in the app talks to exactly as it talks to the real Play (the same
/// bridge, the same entitlement). The flows set what it holds through the
/// debug channel `app.taketray/test_billing` (`support/test_billing.dart`),
/// and move the free week's start through the app's own container, so nothing
/// waits for a real week. The real Play, with a real purchase, is Task 18's
/// hand check on the release build, never this file.
///
/// **What it touches on the phone.** TakeTray Dev only, started from cleared
/// app data. The test clips are the fixture, put into `Movies/TakeTray Test/`
/// through the debug channel (D-77) and deleted again at the end of the body
/// and by the tear-down `TestMedia.start` registers. The test reel is made
/// and deleted through the reels repository. Nothing else on the phone is
/// read, written or deleted, no screenshot is taken, and no name or path is
/// printed:
///
/// - **The watched folder** is the test folder before the media permission is
///   asked for, and is put back at the end of the body.
/// - **The fake** is put back to its defaults before every flow, at its end
///   and, if a flow fails, by a tear-down; the week is put back to day 1 and
///   the two once-only moments to "not shown", so TakeTray Dev is not left
///   read-only.
/// - **The shade** (flow 7): only TakeTray's own notification, found by its
///   exact title (`OwnText.freeWeek`) and tapped by it. It is closed with Home
///   (never Back: with the shade closed, Back finishes the app).
/// - **No real purchase, no Play account, no payment** is ever involved.
///
/// **Every flow starts from a known plan**: day 1 of a fresh free week, the
/// free-week sheet and Plans-once not shown, the fake as a cleared app has it
/// (Google Play reachable, nothing owned, the launch offer on). The other
/// Patrol files meet no moment (`onboardedOverrides` fixes both as shown);
/// this one keeps the real ones, because they are what it is about.
///
/// The words are the app's own (`AppLocalizations`), never typed twice.
void main() {
  patrolTest(
    'The first tagging session brings the free-week sheet once',
    config: _liveConfig,
    ($) async {
      await _scenario($, clips: 3, body: _firstSession);
    },
  );

  patrolTest('The week ends: Plans once, then the gates', config: _liveConfig, (
    $,
  ) async {
    await _scenario($, clips: 3, body: _weekEndsThenGates);
  });

  patrolTest(
    "Subscribe on the fake: You're subscribed, then unlocked",
    config: _liveConfig,
    ($) async {
      await _scenario($, clips: 2, body: _subscribe);
    },
  );

  patrolTest('A pending payment, then completed', config: _liveConfig, (
    $,
  ) async {
    await _scenario($, clips: 0, body: _pendingThenCompleted);
  });

  patrolTest('Restore with and without a plan', config: _liveConfig, ($) async {
    await _scenario($, clips: 0, body: _restore);
  });

  patrolTest('Google Play unreachable', config: _liveConfig, ($) async {
    await _scenario($, clips: 0, body: _unreachable);
  });

  patrolTest('The day-before reminder opens Plans', config: _liveConfig, (
    $,
  ) async {
    await _scenario($, clips: 0, body: _dayBeforeReminder);
  });
}

// =============================================================== the flows

/// The test reel's name.
const String _reelName = 'Patrol Plan';

/// Flow 1: a tagging session that tagged brings the free-week sheet, once:
/// it comes after the player has closed and is marked shown only when it
/// closes; **Got it** closes it and a second session that tags brings
/// nothing.
Future<void> _firstSession(_Env env) async {
  final $ = env.$;
  expect(
    await env.phone.freeWeekSheetShown(),
    isFalse,
    reason: 'the scenario starts with no moment shown',
  );
  expect($(_l10n.freeWeekSheetTitle).exists, isFalse);

  // 1. The first session: one clip tagged, then Close.
  await $(_l10n.toTagStartTagging).tap();
  await _tagOneAndClose(env, pendingBefore: 3);

  // 2. The sheet: after the player has closed, on To tag, with both buttons
  // and the reminder line. It is marked shown only when it closes.
  await waitFor(
    $,
    () => $(_l10n.freeWeekSheetTitle).exists,
    what: 'the free-week sheet after the first session that tagged',
  );
  final sheet = $(TtSheet);
  expect(sheet.$(_l10n.freeWeekGotIt).exists, isTrue, reason: 'Got it');
  expect(sheet.$(_l10n.freeWeekSeePlans).exists, isTrue, reason: 'See plans');
  expect(sheet.$(_l10n.freeWeekRemind).exists, isTrue);
  expect(sheet.$(_l10n.freeWeekNoCard).exists, isTrue);
  expect(
    await env.phone.freeWeekSheetShown(),
    isFalse,
    reason: 'it is marked when it closes, not when it opens',
  );

  // 3. Got it: the sheet closes, it is marked shown, and nothing else opens.
  await sheet.$(_l10n.freeWeekGotIt).tap();
  await waitFor(
    $,
    () async => !$(TtSheet).exists && await env.phone.freeWeekSheetShown(),
    what: 'the sheet to close and be marked shown',
  );
  await pumpFor($, const Duration(seconds: 1));
  expect($(PlansScreen).exists, isFalse, reason: 'Got it opens no Plans');
  expect($(ToTagScreen).exists, isTrue, reason: 'still on To tag');

  // 4. A second session that tags: no sheet. The positive wait is the player
  // closing with a clip tagged and To tag in front; then a pause longer than
  // the host needs to show a sheet (it waits one frame).
  await $(_l10n.toTagStartTagging).tap();
  await _tagOneAndClose(env, pendingBefore: 2);
  await waitFor(
    $,
    () async =>
        $(ToTagScreen).exists &&
        !$(TagPlayerScreen).exists &&
        (await env.pending()).length == 1,
    what: 'To tag in front after the second session, with one clip left',
  );
  await pumpFor($, const Duration(seconds: 4));
  expect(
    $(_l10n.freeWeekSheetTitle).exists,
    isFalse,
    reason: 'the sheet comes once',
  );
  expect($(TtSheet).exists, isFalse, reason: 'no sheet of any kind');
  expect($(PlansScreen).exists, isFalse);
}

/// Flow 2: the week ends. Plans opens once by itself on a resume, **Continue
/// read-only** closes it, every gated action shows its locked sheet and does
/// nothing, what read-only keeps still works, and a second resume does not
/// open Plans again.
Future<void> _weekEndsThenGates(_Env env) async {
  final $ = env.$;
  // A reel with one clip in it, for the reel page and the viewer below; two
  // clips are left in To tag.
  final first = (await env.pending()).first;
  await env.container.read(clipsRepositoryProvider).tagClip(first, {
    env.reel.id,
  });
  await _waitForPending(env, 2);

  // 1. The week ends: Plans from ended, once.
  await _endTheWeek(env);
  expect(
    await env.phone.plansAtEndShown(),
    isTrue,
    reason: 'Plans once is marked when it opens',
  );
  await tapWhenStill($, _button(_l10n.plansContinueReadOnly));
  await waitFor(
    $,
    () => !$(PlansScreen).exists,
    what: 'Plans to close on Continue read-only',
  );

  // 2. To tag: Start tagging, a tile and Add videos each show their locked
  // sheet, and nothing opens.
  await $(_l10n.toTagStartTagging).tap();
  await _expectLocked(
    env,
    title: _l10n.lockedTitleTag,
    why: _l10n.lockedWhyTag('ended'),
    waiting: 2,
  );
  await _dismissLocked(env);

  await tapWhenStill($, find.byType(TtClipTile).hitTestable());
  await _expectLocked(
    env,
    title: _l10n.lockedTitleTag,
    why: _l10n.lockedWhyTag('ended'),
    waiting: 2,
  );
  await _dismissLocked(env);

  await tapWhenStill($, _iconButton(_l10n.addVideosTitle).hitTestable());
  await _expectLocked(
    env,
    title: _l10n.lockedTitleAdd,
    why: _l10n.lockedWhyAdd('ended'),
  );
  await _dismissLocked(env);

  // 3. Reels: the Read-only banner, and New reel shows its locked sheet.
  await $(TtNavPill).$(_l10n.navReels).tap();
  await waitFor(
    $,
    () =>
        $(ReelsScreen).exists &&
        $(ReelsScreen).$(_l10n.readOnlyEndedBody).exists,
    what: 'Reels with the Read-only banner',
  );
  await tapWhenStill($, newReelButton());
  await _expectLocked(
    env,
    title: _l10n.lockedTitleReel,
    why: _l10n.lockedWhyReel('ended'),
  );
  await _dismissLocked(env);

  // 4. Shooting mode still turns off and on (it keeps collecting).
  await _setShootingMode(env, on: false);
  await _setShootingMode(env, on: true);

  // 5. A reel's page and a clip still open.
  await tapWhenStill($, reelCardOf(env.reel.name).hitTestable());
  await waitFor(
    $,
    () => $(ReelDetailScreen).exists,
    what: 'the reel page, open in read-only',
  );
  await tapClipTile($, find.byType(TtClipTile));
  await waitFor(
    $,
    () => $(ClipViewerScreen).exists,
    what: 'the clip viewer, open in read-only',
  );
  await waitFor(
    $,
    () => $(_l10n.viewerTitle(1, 1, env.reel.name)).exists,
    what: '"1 of 1" in the viewer header',
  );
  await _back(env);
  await waitFor(
    $,
    () => !$(ClipViewerScreen).exists && $(ReelDetailScreen).exists,
    what: 'the reel page again',
  );
  await _back(env);
  await waitFor(
    $,
    () => !$(ReelDetailScreen).exists && $(ReelsScreen).exists,
    what: 'Reels again',
  );

  // 6. The second resume: no Plans (it came once). The flag was already set
  // by the first resume, so the wait below only shows the state before the
  // absence (Plans marked shown, Reels in front); what shows the second resume
  // was processed is that this same `simulateResume` made Plans open in
  // `_endTheWeek`. Then a pause longer than the 3 s the host waits for Google
  // Play.
  await simulateResume($);
  await waitFor(
    $,
    () async => await env.phone.plansAtEndShown() && $(ReelsScreen).exists,
    what: 'Plans once to be marked shown, on Reels, after the second resume',
  );
  await pumpFor($, const Duration(seconds: 5));
  expect(
    $(PlansScreen).exists,
    isFalse,
    reason: 'Plans comes once, not at every resume',
  );
  expect($(_l10n.plansTitleEnded).exists, isFalse);
  expect($(ReelsScreen).exists, isTrue, reason: 'still on Reels');
}

/// Flow 3: from the read-only state, **See plans** on the locked sheet opens
/// Plans, **Subscribe** (Opening Google Play… seen) ends in "You're
/// subscribed", **Done** closes it, and Start tagging then opens the player.
Future<void> _subscribe(_Env env) async {
  final $ = env.$;
  await _endTheWeek(env);
  await tapWhenStill($, _button(_l10n.plansContinueReadOnly));
  await waitFor(
    $,
    () => !$(PlansScreen).exists,
    what: 'Plans to close on Continue read-only',
  );

  // See plans, on the locked sheet that Start tagging shows.
  await $(_l10n.toTagStartTagging).tap();
  await _expectLocked(
    env,
    title: _l10n.lockedTitleTag,
    why: _l10n.lockedWhyTag('ended'),
    waiting: 2,
  );
  await $(TtSheet).$(_l10n.lockedSeePlans).tap();
  await waitFor(
    $,
    () => $(PlansScreen).exists && $(_l10n.plansTitleEnded).exists,
    what: 'Plans (your free week has ended) from See plans',
  );

  // Subscribe: the button says what it buys; the sheet of the fake takes a
  // moment (400 ms), in which "Opening Google Play…" shows.
  await tapWhenStill($, _subscribeButton());
  await waitFor(
    $,
    () => $(_l10n.plansOpeningPlay).exists,
    what: 'Opening Google Play… while the fake Google Play is open',
    timeout: const Duration(seconds: 10),
  );
  await waitFor(
    $,
    () => $(_l10n.subscribedTitle).exists,
    what: "the You're subscribed dialog",
    timeout: const Duration(seconds: 30),
  );
  expect($(_l10n.subscribedThanks).exists, isTrue);
  await $(_l10n.subscribedDone).tap();
  await waitFor(
    $,
    () => !$(_l10n.subscribedTitle).exists && !$(PlansScreen).exists,
    what: 'the dialog and Plans to close on Done',
  );

  // The plan is the app's, and the fake has the purchase acknowledged.
  await waitFor(
    $,
    () => _entitlement(env)?.state == PlanState.active,
    what: 'the entitlement to be active',
  );
  await waitFor($, () async {
    final state = await TestBilling().state();
    final acknowledged = state['acknowledged'];
    return acknowledged is List && acknowledged.contains('taketray_yearly');
  }, what: 'the yearly purchase to be acknowledged in the fake');

  // Unlocked: Start tagging opens the player.
  await $(_l10n.toTagStartTagging).tap();
  await waitFor(
    $,
    () => $(TagPlayerScreen).exists,
    what: 'the tag player, which a plan unlocks',
  );
  expect(
    find.text(_l10n.lockedTitleTag).evaluate(),
    isEmpty,
    reason: 'no locked sheet for a payer',
  );
  await _closeTagPlayer(env);
}

/// Flow 4: a payment Google Play is still confirming shows the callout and
/// keeps Subscribe off; when it completes, "Your subscription is active" and
/// Plans closes.
Future<void> _pendingThenCompleted(_Env env) async {
  final $ = env.$;
  await _endTheWeek(env);
  await setFakePlay($, nextBuy: 'pending');

  await tapWhenStill($, _subscribeButton());
  await waitFor(
    $,
    () => $(_l10n.plansPendingTitle).exists,
    what: 'the Payment pending callout on Plans',
    timeout: const Duration(seconds: 30),
  );
  expect($(_l10n.plansPendingBody).exists, isTrue);
  expect(
    _entitlement(env)?.state,
    PlanState.pending,
    reason: 'the app knows the payment is waiting',
  );
  expect(
    _button(_l10n.plansSubscribe).evaluate().length,
    1,
    reason: 'Subscribe is off while it is pending',
  );
  expect(
    $.tester.widget<TtButton>(_button(_l10n.plansSubscribe)).onPressed,
    isNull,
    reason: 'a payment that is pending is not bought twice',
  );
  expect($(_l10n.subscribedTitle).exists, isFalse, reason: 'not subscribed');

  // It completes: the snack, Plans closes, the plan is active.
  await completePendingPayment($);
  await waitFor(
    $,
    () => find.text(_l10n.restoreActive).evaluate().isNotEmpty,
    what: 'the "Your subscription is active" snack',
    timeout: const Duration(seconds: 30),
  );
  await waitFor(
    $,
    () => !$(PlansScreen).exists,
    what: 'Plans to close when the payment completes',
  );
  await waitFor(
    $,
    () => _entitlement(env)?.state == PlanState.active,
    what: 'the entitlement to be active',
  );
  final state = await TestBilling().state();
  expect(state['pending'], isFalse, reason: 'the fake says it is paid');
  expect($(_l10n.subscribedTitle).exists, isFalse, reason: 'no success dialog');
}

/// Flow 5: Restore purchase with no plan on the account says "No subscription
/// found"; with a plan the app has not been told about, "Your subscription is
/// active".
Future<void> _restore(_Env env) async {
  final $ = env.$;
  await _endTheWeek(env);

  // 1. None: the dialog, OK, and the week is still over.
  await _tapPlansLink(env, _l10n.plansRestore);
  await waitFor(
    $,
    () => $(_l10n.restoreNoneTitle).exists,
    what: 'the No subscription found dialog',
  );
  expect($(_l10n.restoreNoneBody).exists, isTrue);
  await $(_l10n.restoreOk).tap();
  await waitFor(
    $,
    () => !$(_l10n.restoreNoneTitle).exists,
    what: 'the dialog to close on OK',
  );
  expect(
    _entitlement(env)?.state,
    PlanState.ended,
    reason: 'a restore that finds nothing changes nothing',
  );
  expect($(PlansScreen).exists, isTrue, reason: 'Plans stays open');

  // 2. A plan the app has not been told about: the fake holds it, the app
  // does not ask until Restore does.
  await setFakePlay($, owned: 'yearly', askPlay: false);
  expect(
    _entitlement(env)?.state,
    PlanState.ended,
    reason: 'the app has not asked yet',
  );
  await _tapPlansLink(env, _l10n.plansRestore);
  await waitFor(
    $,
    () => find.text(_l10n.restoreActive).evaluate().isNotEmpty,
    what: 'the "Your subscription is active" snack',
    timeout: const Duration(seconds: 30),
  );
  await waitFor(
    $,
    () => _entitlement(env)?.state == PlanState.active,
    what: 'the entitlement to be active after Restore',
  );
  expect($(_l10n.restoreNoneTitle).exists, isFalse, reason: 'no empty dialog');
  await tapWhenStill($, _iconButton(_l10n.plansClose).hitTestable());
  await waitFor($, () => !$(PlansScreen).exists, what: 'Plans to close');
}

/// Flow 6: with Google Play out of reach, Plans says "Couldn't reach Google
/// Play" and shows no plans; Try again, once it can be reached, shows them.
Future<void> _unreachable(_Env env) async {
  final $ = env.$;
  await setFakePlay($, reachable: false);

  // Plans from Settings > Subscription (the week is on, so nothing opens it
  // by itself).
  await $(TtNavPill).$(_l10n.navSettings).tap();
  await waitFor($, () => $(SettingsScreen).exists, what: 'Settings');
  await tapWhenStill(
    $,
    find
        .descendant(
          of: find.byType(SettingsScreen),
          matching: find.text(_l10n.subscriptionRowFree),
        )
        .hitTestable(),
  );
  await waitFor(
    $,
    () => $(SubscriptionScreen).exists,
    what: 'the Subscription page',
  );
  await tapWhenStill($, _button(_l10n.subscriptionSeePlans));
  await waitFor($, () => $(PlansScreen).exists, what: 'Plans from Settings');

  await waitFor(
    $,
    () => $(_l10n.plansErrorTitle).exists,
    what: "the Couldn't reach Google Play banner",
    timeout: const Duration(seconds: 30),
  );
  expect($(_l10n.plansTryAgain).exists, isTrue);
  expect(
    find.byType(TtPlanCard).evaluate(),
    isEmpty,
    reason: 'no plans without Google Play',
  );

  // Reachable again: Try again shows both plans, the banner goes.
  await setFakePlay($, reachable: true);
  await tapWhenStill($, _button(_l10n.plansTryAgain));
  await waitFor(
    $,
    () => find.byType(TtPlanCard).evaluate().length == 2,
    what: 'both plan cards after Try again',
    timeout: const Duration(seconds: 30),
  );
  expect($(_l10n.plansErrorTitle).exists, isFalse, reason: 'the banner went');
  expect($(_l10n.plansLaunchOffer).exists, isTrue, reason: 'the launch offer');
  await tapWhenStill($, _iconButton(_l10n.plansClose).hitTestable());
  await waitFor($, () => !$(PlansScreen).exists, what: 'Plans to close');
}

/// Flow 7: on the day before the week ends the reminder is posted, and its
/// tap opens Plans (from the reminder; the week is still on).
Future<void> _dayBeforeReminder(_Env env) async {
  final $ = env.$;
  await moveFreeWeek($, ago: freeWeekEndsTomorrow);
  await waitFor(
    $,
    () => $(ReelsScreen).$(_l10n.freeWeekBannerTitle('tomorrow')).exists,
    what: 'the Reels banner "Your free week ends tomorrow"',
  );

  // The mirror names the week's end a moment after the app writes it: ask the
  // receiver (through the debug hook) until it knows.
  await env.container.read(backgroundSyncProvider).flush();
  await _fireFreeWeek(env);
  await waitFor(
    $,
    () async => (await env.bg.activeNotifications()).contains(
      TestBackground.freeWeekId,
    ),
    what: 'the free-week reminder to be posted',
  );

  // The shade shows TakeTray's own title; its tap opens Plans.
  env.shadeUsed = true;
  await openShade($);
  await waitForShade(
    $,
    OwnText.freeWeek(),
    since: Stopwatch()..start(),
    timeout: const Duration(seconds: 30),
  );
  await tapNotification($, OwnText.freeWeek());
  await waitFor(
    $,
    () => $(PlansScreen).exists,
    what: 'Plans from the reminder',
  );
  await waitFor(
    $,
    () => $(_l10n.plansTitleTrial).exists,
    what: 'Plans with the free week still on',
  );
  expect(
    $(_l10n.plansContinueReadOnly).exists,
    isFalse,
    reason: 'no Continue read-only before the week is over',
  );
  // Opening Plans removes the reminder.
  await waitFor(
    $,
    () async => !(await env.bg.activeNotifications()).contains(
      TestBackground.freeWeekId,
    ),
    what: 'the reminder to leave the shade once Plans is open',
  );
  await tapWhenStill($, _iconButton(_l10n.plansClose).hitTestable());
  await waitFor(
    $,
    () => !$(PlansScreen).exists && $(ReelsScreen).exists,
    what: 'Plans to close on Reels',
  );
}

// ================================================================== steps

/// Fires the receiver of the day-before reminder, retrying while the mirror
/// names no week yet (`no-free-week`, up to 20 s).
Future<void> _fireFreeWeek(_Env env) async {
  final deadline = DateTime.now().add(const Duration(seconds: 20));
  while (true) {
    try {
      await env.bg.fireFreeWeek();
      return;
    } on PlatformException catch (error) {
      if (error.code != 'no-free-week' || DateTime.now().isAfter(deadline)) {
        rethrow;
      }
    }
    await env.$.tester.pump(const Duration(milliseconds: 500));
  }
}

/// The week ends in the running app, and the resume that follows makes Plans
/// open by itself (Plans once): Plans is up with "Your free week has ended"
/// and **Continue read-only**.
Future<void> _endTheWeek(_Env env) async {
  final $ = env.$;
  await moveFreeWeek($, ago: freeWeekOver);
  await simulateResume($);
  await waitFor(
    $,
    () => $(PlansScreen).exists,
    what: 'Plans, opened by itself when the free week ended (Plans once)',
    timeout: const Duration(seconds: 30),
  );
  await waitFor(
    $,
    () => $(_l10n.plansTitleEnded).exists,
    what: 'Plans saying "Your free week has ended"',
  );
  expect(
    $(_l10n.plansContinueReadOnly).exists,
    isTrue,
    reason: 'Continue read-only is there once the week is over',
  );
}

/// The Start tagging that was tapped opens the player: tags the clip on
/// screen into the test reel, waits until the database says so, and closes
/// the player, back on To tag.
Future<void> _tagOneAndClose(_Env env, {required int pendingBefore}) async {
  final $ = env.$;
  await waitFor($, () => $(TagPlayerScreen).exists, what: 'the tag player');
  final start = $.tester
      .widget<TagPlayerScreen>(find.byType(TagPlayerScreen))
      .startClipId;
  await waitFor(
    $,
    () =>
        start != null &&
        env.container.read(tagSessionControllerProvider(start)).value != null,
    what: 'the tag session to load',
  );
  await tapWhenStill($, dockChip(env.reel.name).hitTestable());
  await waitFor(
    $,
    () async => (await env.pending()).length == pendingBefore - 1,
    what: 'the clip to be tagged (one fewer waiting in To tag)',
  );
  await _closeTagPlayer(env);
}

/// Closes the tag player with its Close button and waits for To tag.
Future<void> _closeTagPlayer(_Env env) async {
  final $ = env.$;
  await tapWhenStill($, _iconButton(_l10n.tagPlayerClose).hitTestable());
  await waitFor(
    $,
    () => !$(TagPlayerScreen).exists && $(ToTagScreen).exists,
    what: 'the tag player to close, back on To tag',
  );
}

/// The locked sheet [title] is up with its reason [why] (and, for tagging,
/// how many clips wait), **See plans** and **Not now**; and then, with the
/// sheet seen (the positive wait), what the action would have opened has not
/// opened: no tag player, no Add videos, no reel form.
Future<void> _expectLocked(
  _Env env, {
  required String title,
  required String why,
  int? waiting,
}) async {
  final $ = env.$;
  await waitFor(
    $,
    () => $(TtSheet).$(title).exists,
    what: 'the locked sheet "$title"',
  );
  final sheet = find.byType(TtSheet);
  Finder inSheet(String text) =>
      find.descendant(of: sheet, matching: find.textContaining(text));
  expect(inSheet(why).evaluate(), isNotEmpty, reason: 'the reason: $why');
  if (waiting != null) {
    expect(
      inSheet(_l10n.lockedWaiting(waiting)).evaluate(),
      isNotEmpty,
      reason: 'it says how many clips are waiting',
    );
  }
  expect($(sheet).$(_l10n.lockedSeePlans).exists, isTrue, reason: 'See plans');
  expect($(sheet).$(_l10n.lockedNotNow).exists, isTrue, reason: 'Not now');
  expect(inSheet(_l10n.lockedSafe).evaluate(), isNotEmpty, reason: 'safe note');
  // The action did nothing behind the sheet.
  await pumpFor($, const Duration(seconds: 1));
  expect(find.byType(TagPlayerScreen).evaluate(), isEmpty, reason: 'no player');
  expect(find.byType(AddFoldersScreen).evaluate(), isEmpty);
  expect(find.byType(AddGridScreen).evaluate(), isEmpty);
  expect(find.text(_l10n.reelCreateButton).evaluate(), isEmpty);
  expect($(PlansScreen).exists, isFalse, reason: 'Not yet: only if asked');
}

/// **Not now** on the locked sheet, and waits for it to close.
Future<void> _dismissLocked(_Env env) async {
  final $ = env.$;
  await $(TtSheet).$(_l10n.lockedNotNow).tap();
  await waitFor(
    $,
    () => !$(TtSheet).exists,
    what: 'the locked sheet to close on Not now',
  );
}

/// The Shooting mode switch on Reels: taps it when it is not [on] already and
/// waits for the stored state. No dialog is expected (the notification
/// permission was answered in the set-up).
Future<void> _setShootingMode(_Env env, {required bool on}) async {
  final $ = env.$;
  bool? stored() =>
      env.container.read(shootingModeControllerProvider).value?.on;
  await waitFor(
    $,
    () => stored() != null,
    what: 'the stored Shooting mode to be read',
  );
  if (stored() != on) await $(ReelsScreen).$(TtSwitch).tap();
  await waitFor(
    $,
    () => stored() == on,
    what: 'Shooting mode to be stored as ${on ? 'on' : 'off'}',
  );
}

/// The Back button of a pushed screen.
Future<void> _back(_Env env) =>
    tapWhenStill(env.$, _iconButton(_l10n.navBack).hitTestable());

/// A link of Plans' list ("Restore purchase"), scrolled into the middle of
/// the page first (the list is above the bottom bar and may be below the
/// fold), then tapped.
Future<void> _tapPlansLink(_Env env, String label) async {
  final $ = env.$;
  final link = find.descendant(
    of: find.byType(PlansScreen),
    matching: find.text(label),
  );
  await waitFor($, () => link.evaluate().isNotEmpty, what: 'the "$label" link');
  await Scrollable.ensureVisible($.tester.element(link.first), alignment: 0.5);
  await $.tester.pump();
  await tapWhenStill($, link.hitTestable());
}

/// What the app thinks the person has, now.
Entitlement? _entitlement(_Env env) =>
    env.container.read(entitlementControllerProvider).value;

/// Waits until exactly [count] clips are waiting in the database.
Future<void> _waitForPending(_Env env, int count) => waitFor(
  env.$,
  () async => (await env.pending()).length == count,
  what: '$count clips waiting in To tag',
  timeout: const Duration(seconds: 120),
);

// ============================================================ the scaffold

final Finder _app = find.byType(TakeTrayApp);

/// The app's own words, in English (the tests are run with the phone in
/// English, as the other Patrol tests are).
final AppLocalizations _l10n = lookupAppLocalizations(const Locale('en'));

// The player plays a video and the Shooting mode strip pulses: never wait for
// the screen to settle, only for the thing the test is about.
const PatrolTesterConfig _liveConfig = PatrolTesterConfig(
  settleTimeout: Duration(seconds: 2),
  existsTimeout: Duration(seconds: 30),
  visibleTimeout: Duration(seconds: 30),
  printLogs: true,
);

/// A [TtButton] by its label, anywhere.
Finder _button(String label) => find.byWidgetPredicate(
  (w) => w is TtButton && w.label == label,
  description: 'TtButton "$label"',
);

/// Plans' **Subscribe** button once it says what it buys ("Subscribe for …")
/// and is on (the prices have come).
Finder _subscribeButton() {
  final prefix = _l10n.plansSubscribeFor('').trim();
  return find.byWidgetPredicate(
    (w) => w is TtButton && w.label.startsWith(prefix) && w.onPressed != null,
    description: 'TtButton "$prefix …", on',
  );
}

/// A [TtIconButton] by the label a screen reader gives it.
Finder _iconButton(String label) => find.byWidgetPredicate(
  (w) => w is TtIconButton && w.semanticLabel == label,
  description: 'TtIconButton labelled "$label"',
);

/// What a flow needs: the app, its repositories, the test reel and the
/// debug channel of the background.
class _Env {
  _Env({
    required this.$,
    required this.media,
    required this.container,
    required this.bg,
  });

  final PatrolIntegrationTester $;
  final TestMedia media;
  final ProviderContainer container;
  final TestBackground bg;

  /// The test reel, made after full access is given.
  late Reel reel;

  /// The flow opened the notification shade (it is closed in the clean-up).
  bool shadeUsed = false;

  PhoneStateRepository get phone =>
      container.read(phoneStateRepositoryProvider);

  /// The ids of the clips waiting in To tag now (a one-off read).
  Future<List<int>> pending() async => [
    for (final clip
        in await container
            .read(clipsRepositoryProvider)
            .watchInbox(InboxState.pending)
            .first)
      clip.id,
  ];
}

/// Puts the fake Google Play back to its defaults, whatever state the app is
/// in: the channel only, no app needed. A failure is printed by type.
Future<void> _resetFakeQuietly() async {
  try {
    await TestBilling().reset();
  } on Object catch (error) {
    debugPrint('Resetting the fake Google Play failed: ${error.runtimeType}');
  }
}

/// Sets the app up, runs [body], and always cleans up at the end of the test
/// body (the reel, the fake, the week, Shooting mode, the videos, the watched
/// folders; the order is the one the other Patrol tests use). Everything after
/// the watched folders were changed is inside the `try`, so a failure while
/// giving access, turning Shooting mode on or making the reel still cleans up.
///
/// Set-up, as a user would: only the test folder watched, full access from
/// To tag's own button, Shooting mode on (which asks for the notification
/// permission once), one reel, [clips] test videos (inserted after Shooting
/// mode is on, so the scan finds them), and To tag open with exactly [clips]
/// clips waiting (with none, the app stays on Reels). The plan is known: day
/// 1 of a fresh week, no moment shown, no stored plan (the last known plan and
/// "a purchase was seen" are cleared, so a flow's own purchase cannot turn a
/// later "ended" into "lapsed"), the fake as a cleared app has it.
Future<void> _scenario(
  PatrolIntegrationTester $, {
  required int clips,
  required Future<void> Function(_Env env) body,
}) async {
  final media = await TestMedia.start();
  // A failure before the body's own clean-up still puts the fake back.
  addTearDown(() async {
    try {
      await TestBilling().reset();
    } on Object {
      // The engine may be gone with the test: nothing more to do.
    }
  });
  await _resetFakeQuietly();
  await $.pumpWidget(
    ProviderScope(
      overrides: onboardedWithRealMoments,
      child: const TakeTrayApp(),
    ),
  );
  final container = ProviderScope.containerOf($.tester.element(_app));
  final restoreFolders = await watchOnlyTestFolder(
    container.read(settingsRepositoryProvider),
  );
  final env = _Env(
    $: $,
    media: media,
    container: container,
    bg: TestBackground(),
  );
  final toTag = $(ToTagScreen);

  // The test's own failure: reported after the clean-up, which runs anyway.
  (Object, StackTrace)? failure;
  try {
    // The plan every flow starts from.
    await resetFakePlay($);
    await clearKnownPlan($);
    await clearFreeWeekMoments($);
    await moveFreeWeek($, ago: Duration.zero);

    // Full access, the way a user gives it.
    await $(TtNavPill).$(_l10n.navToTag).tap();
    await waitFor(
      $,
      () => toTag.$('Manual mode').exists,
      what: 'the Manual mode banner on To tag',
    );
    await toTag.$('Allow full access').tap();
    await allowAllInDialog($);
    await waitFor(
      $,
      () => !toTag.$('Manual mode').exists,
      what: 'the Manual mode banner to go after Allow all',
    );

    // Shooting mode on (its first question is the notification permission),
    // the reel, the videos.
    await $(TtNavPill).$(_l10n.navReels).tap();
    await _turnShootingOn(env);
    env.reel = await container.read(reelsRepositoryProvider).create(_reelName);
    if (clips > 0) {
      await media.insertMany(clips);
      await $(TtNavPill).$(_l10n.navToTag).tap();
      await _waitForPending(env, clips);
      await waitFor(
        $,
        () => find.byType(TtClipTile).evaluate().isNotEmpty,
        what: 'the first tiles on To tag',
      );
    }

    await body(env);
  } on Object catch (error, stack) {
    failure = (error, stack);
  }
  await _cleanUp(env, restoreFolders, failure: failure);
}

/// Turns Shooting mode on from the Reels switch and answers the notification
/// permission dialog that follows (asked once, the first time).
Future<void> _turnShootingOn(_Env env) async {
  final $ = env.$;
  bool? stored() =>
      env.container.read(shootingModeControllerProvider).value?.on;
  await waitFor(
    $,
    () => stored() != null,
    what: 'the stored Shooting mode to be read',
  );
  if (stored() != true) {
    await $(ReelsScreen).$(TtSwitch).tap();
    await allowNotificationsInDialog($);
  }
  await waitFor(
    $,
    () => stored() ?? false,
    what: 'Shooting mode to be stored as on',
  );
}

/// The end of the test body. Each step runs even when one before it threw
/// (the folders above all), and then the first error is thrown: the test's
/// own [failure] when there is one, so a clean-up error never hides it.
Future<void> _cleanUp(
  _Env env,
  Future<void> Function() restoreFolders, {
  (Object, StackTrace)? failure,
}) async {
  final $ = env.$;
  var first = failure;
  Future<void> step(Future<void> Function() run) async {
    try {
      await run();
    } on Object catch (error, stack) {
      first ??= (error, stack);
    }
  }

  if (env.shadeUsed) await step(() => closeShade($));
  // The fake, the week and the moments are put back, so TakeTray Dev is not
  // left read-only (its data survives the reinstall of the debug build).
  await step(() => resetFakePlay($));
  await step(() => clearKnownPlan($));
  await step(() => moveFreeWeek($, ago: Duration.zero));
  await step(() => clearFreeWeekMoments($));
  // Shooting mode off cancels the job and its notifications.
  await step(() async {
    await env.container
        .read(shootingModeControllerProvider.notifier)
        .setOn(false)
        .timeout(const Duration(seconds: 15));
    await env.container
        .read(backgroundSyncProvider)
        .flush()
        .timeout(const Duration(seconds: 15));
  });
  await step(() => _deleteTestReel(env));
  await step(env.media.cleanUp);
  await step(restoreFolders);
  if (first case (final error, final stack)) {
    Error.throwWithStackTrace(error, stack);
  }
}

/// Deletes the test reel, with a one-off select (a stream opened here would
/// fail with a `ConcurrentModificationError` when the app closes its
/// database). A failure is printed by type and the clean-up goes on.
Future<void> _deleteTestReel(_Env env) async {
  try {
    final db = env.container.read(appDatabaseProvider);
    final all = await db
        .select(db.reels)
        .get()
        .timeout(const Duration(seconds: 10));
    final reels = env.container.read(reelsRepositoryProvider);
    for (final reel in all) {
      if (reel.name == _reelName) await reels.delete(reel.id);
    }
  } on Object catch (error) {
    debugPrint('Cleaning up the reel failed: ${error.runtimeType}');
  }
}
