import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/data/repositories/clips_repository.dart';
import 'package:taketray/data/repositories/reels_repository.dart';
import 'package:taketray/domain/models/clip.dart';
import 'package:taketray/domain/models/clip_local_time.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/domain/models/enums.dart';
import 'package:taketray/domain/models/media.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/models/reel.dart';
import 'package:taketray/domain/rules/free_week.dart';
import 'package:taketray/features/media_access/view_models/media_access_controller.dart';
import 'package:taketray/features/reels/views/reel_detail_screen.dart';
import 'package:taketray/features/reels/views/reels_screen.dart';
import 'package:taketray/features/shooting_mode/views/shooting_mode_section.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/features/subscription/views/require_plan.dart';
import 'package:taketray/features/tagging/view_models/tag_session_controller.dart';
import 'package:taketray/features/tagging/view_models/to_tag_controller.dart';
import 'package:taketray/features/tagging/view_models/to_tag_times.dart';
import 'package:taketray/features/tagging/views/tag_player_screen.dart';
import 'package:taketray/features/tagging/views/to_tag_screen.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../support/fake_hold.dart';
import '../../support/fake_video_player.dart';
import '../../support/fixed_entitlement.dart';
import '../../support/pump_screen.dart';
import '../../support/reel_videos.dart';
import '../../support/test_app.dart';
import '../../support/view_model_fakes.dart';
import '../../support/vm_harness.dart';
import '../reels/edit_session_support.dart' show openReelPage, startEditing;
import 'locked_support.dart';

/// The To tag list straight from the database, with no scan or verify.
class _DbToTag extends ToTagController {
  @override
  Stream<List<Clip>> build() =>
      ref.watch(clipsRepositoryProvider).watchInbox(InboxState.pending);
}

/// An entitlement that locks and whose state cannot be read after the gate
/// has decided (the log line of the locked sheet reads it): something throws
/// out of `requirePlan` after its own try (T10 M1).
class _StateThrows extends Entitlement {
  _StateThrows()
    : super(
        state: PlanState.ended,
        product: null,
        freeWeek: FreeWeek(DateTime.utc(2026, 10)),
        seenAt: DateTime.utc(2026, 10, 9),
        confirmed: true,
      );

  @override
  PlanState get state => throw StateError('the plan state is unreadable');

  @override
  bool get unlocks => false;
}

/// Every entry point R15-13 names asks `requirePlan` first, and with the
/// free week over does nothing else: the locked sheet of its context, and no
/// route pushed, no database change, no bridge call (D-235).
void main() {
  late VmHarness h;
  late ReelsRepository reels;
  late ClipsRepository clips;

  setUp(() {
    h = reelHarness();
    reels = h.container.read(reelsRepositoryProvider);
    clips = h.container.read(clipsRepositoryProvider);
  });

  Future<void> settleApp(WidgetTester tester) async {
    await tester.runAsync(settle);
    await tester.pump();
    await tester.pumpAndSettle();
  }

  Future<T> real<T>(WidgetTester tester, Future<T> Function() job) async =>
      (await tester.runAsync(job)) as T;

  Future<Reel> newReel(WidgetTester tester, String name) =>
      real(tester, () => reels.create(name));

  Future<List<int>> pendingIds(WidgetTester tester) async => [
    for (final c in await real(tester, h.media.toTag)) c.id,
  ];

  Future<List<int>> skippedIds(WidgetTester tester) async => [
    for (final c in await real(tester, h.media.skipped)) c.id,
  ];

  Future<Set<int>> clipIdsOf(WidgetTester tester, int reelId) =>
      real(tester, () => clips.clipIdsOfReel(reelId));

  Finder iconButton(String label) => find.byWidgetPredicate(
    (w) => w is TtIconButton && w.semanticLabel == label,
    description: 'the "$label" button',
  );

  Finder dockAction(String label) => find.descendant(
    of: find.byType(TtSelectionDock),
    matching: find.text(label),
  );

  /// The sheets open besides the locked one.
  Finder otherSheets() => find.byWidgetPredicate(
    (w) =>
        w is TtSheet &&
        find
            .ancestor(of: find.byWidget(w), matching: lockedSheet)
            .evaluate()
            .isEmpty,
  );

  // ---------------------------------------------------------------- To tag

  group('To tag', () {
    late List<int> ids;

    /// Clips 1 to 3 (one scene) and 4 and 5 (another) waiting.
    Future<void> waiting(WidgetTester tester) async {
      ids = await real(
        tester,
        () => h.media.store([
          reelVideo(1),
          reelVideo(2),
          reelVideo(3),
          reelVideo(4, shot: DateTime.utc(2026, 10, 28, 15)),
          reelVideo(5, shot: DateTime.utc(2026, 10, 28, 15, 3)),
        ]),
      );
    }

    Future<void> openToTag(WidgetTester tester) async {
      await pumpScreen(
        tester,
        const ToTagScreen(),
        overrides: [
          ...h.appOverrides,
          toTagControllerProvider.overrideWith(_DbToTag.new),
          toTagTimesProvider.overrideWith(
            (ref) async => const <int, ClipLocalTime>{},
          ),
          mediaAccessControllerProvider.overrideWith(
            () => FakeAccess(MediaAccessLevel.full),
          ),
        ],
        entitlement: weekEnded,
        settle: false,
      );
      await settleApp(tester);
    }

    /// The tag player inside the free week, over the waiting clips; its
    /// entitlement, built, for the test to end the week.
    Future<FixedEntitlement> openPlayer(
      WidgetTester tester,
      FakeHolds holds,
    ) async {
      final container = await pumpScreen(
        tester,
        const TagPlayerScreen(),
        overrides: [
          ...h.appOverrides,
          holdTimerProvider.overrideWithValue(holds.call),
        ],
        entitlement: fixedEntitlement(PlanState.trial),
        brightness: Brightness.dark,
        settle: false,
      );
      await settleApp(tester);
      await container.read(entitlementControllerProvider.future);
      return container.read(entitlementControllerProvider.notifier)
          as FixedEntitlement;
    }

    Future<void> expectNothingMoved(WidgetTester tester) async {
      expect(await pendingIds(tester), ids);
      expect(await skippedIds(tester), isEmpty);
    }

    testApp(
      'a throw out of the gate frees To tag: the next Tag scene tap opens '
      'the locked sheet (T10 M1)',
      (tester) async {
        await waiting(tester);
        await newReel(tester, 'London Food');
        final container = await pumpScreen(
          tester,
          const ToTagScreen(),
          overrides: [
            ...h.appOverrides,
            toTagControllerProvider.overrideWith(_DbToTag.new),
            toTagTimesProvider.overrideWith(
              (ref) async => const <int, ClipLocalTime>{},
            ),
            mediaAccessControllerProvider.overrideWith(
              () => FakeAccess(MediaAccessLevel.full),
            ),
          ],
          entitlement: _StateThrows(),
          settle: false,
        );
        await settleApp(tester);

        // The throw ends the tap's own future: it is caught here, as the
        // zone's uncaught error would be.
        final thrown = <Object>[];
        await runZonedGuarded(() async {
          await tester.tap(find.widgetWithText(TtButton, 'Tag scene').first);
          await settleApp(tester);
        }, (error, _) => thrown.add(error));

        // The throw reached the tap (and nothing else happened).
        expect(thrown, [isA<StateError>()]);
        expectNoLock();
        await expectNothingMoved(tester);

        // The state reads again: the person taps again, and the screen is not
        // stuck busy.
        (container.read(
          entitlementControllerProvider.notifier,
        ) as FixedEntitlement).become(weekEnded);
        await tester.pump();
        await tester.tap(find.widgetWithText(TtButton, 'Tag scene').first);
        await settleApp(tester);

        expectLocked(LockContext.tag);
        await notNow(tester);
        await expectNothingMoved(tester);
      },
    );

    testApp('Start tagging: tag sheet, no player', (tester) async {
      await waiting(tester);
      await openToTag(tester);

      await tester.tap(find.text('Start tagging'));
      await settleApp(tester);

      expectLocked(LockContext.tag);
      expect(find.textContaining('the tag player'), findsNothing);
      await notNow(tester);
      expect(find.textContaining('the tag player'), findsNothing);
      // Closed, Start tagging answers again (no open-once window is stuck).
      await tester.tap(find.text('Start tagging'));
      await settleApp(tester);
      expectLocked(LockContext.tag);
      await notNow(tester);
      await expectNothingMoved(tester);
    });

    testApp('a tile tap: tag sheet, no player', (tester) async {
      await waiting(tester);
      await openToTag(tester);

      await tester.tap(find.byType(TtClipTile).at(1));
      await settleApp(tester);

      expectLocked(LockContext.tag);
      // The waiting count leads the sheet's text.
      expect(
        find.textContaining('5 clips are waiting in To tag.'),
        findsOneWidget,
      );
      await notNow(tester);
      expect(find.textContaining('the tag player'), findsNothing);
      await expectNothingMoved(tester);
    });

    testApp('Tag scene: tag sheet, no picker', (tester) async {
      await waiting(tester);
      await newReel(tester, 'London Food');
      await openToTag(tester);

      await tester.tap(find.widgetWithText(TtButton, 'Tag scene').first);
      await settleApp(tester);

      expectLocked(LockContext.tag);
      expect(otherSheets(), findsNothing);
      expect(find.text('Tag 3 clips'), findsNothing);
      await notNow(tester);
      expect(find.byType(TtSheet), findsNothing);
      // The list is whole again (nothing held for a leave).
      expect(find.byType(TtClipTile), findsNWidgets(5));
      await expectNothingMoved(tester);
    });

    testApp('choosing › Tag and Skip: tag sheet, nothing skipped', (
      tester,
    ) async {
      await waiting(tester);
      await newReel(tester, 'London Food');
      await openToTag(tester);
      await tester.longPress(find.byType(TtClipTile).at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TtClipTile).at(4));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(TtButton, 'Tag'));
      await settleApp(tester);
      expectLocked(LockContext.tag);
      expect(otherSheets(), findsNothing);
      await notNow(tester);

      await tester.tap(find.widgetWithText(TtButton, 'Skip'));
      await settleApp(tester);
      expectLocked(LockContext.tag);
      await notNow(tester);

      await expectNothingMoved(tester);
      expect(find.text('2 clips skipped'), findsNothing);
      // The choice is kept.
      expect(find.text('2 selected'), findsOneWidget);
    });

    testApp('Skip all: tag sheet, no dialog', (tester) async {
      await waiting(tester);
      await openToTag(tester);

      await tester.tap(iconButton('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skip all'));
      await settleApp(tester);

      expectLocked(LockContext.tag);
      expect(find.text('Skip all 5 clips?'), findsNothing);
      await notNow(tester);
      expect(find.byType(TtDialog<bool>), findsNothing);
      await expectNothingMoved(tester);
    });

    testApp('Add videos from To tag: add sheet, no route', (tester) async {
      await waiting(tester);
      await openToTag(tester);

      await tester.tap(iconButton('Add videos'));
      await settleApp(tester);

      expectLocked(LockContext.add);
      await notNow(tester);
      expect(find.textContaining('the Add videos route'), findsNothing);
      expect(h.bridge.count('accessReport'), 0);

      // Closed, it answers again: the open-once window is not stuck.
      await tester.tap(iconButton('Add videos'));
      await settleApp(tester);
      expectLocked(LockContext.add);
      await notNow(tester);
      await expectNothingMoved(tester);
    });

    testApp('Add earlier videos from the menu: add sheet', (tester) async {
      await waiting(tester);
      await openToTag(tester);

      await tester.tap(iconButton('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add earlier videos'));
      await settleApp(tester);

      expectLocked(LockContext.add);
      expect(otherSheets(), findsNothing);
      await notNow(tester);
      expect(find.byType(TtSheet), findsNothing);
    });

    testApp('the week ends inside the tag player: the next chip tap opens the '
        'locked sheet and tags nothing', (tester) async {
      FakeVideoPlayerPlatform.install();
      final holds = FakeHolds();
      final goa = await newReel(tester, 'Goa');
      await waiting(tester);
      final entitlement = await openPlayer(tester, holds);
      Finder chip(String name) =>
          find.byWidgetPredicate((w) => w is TtReelChip && w.name == name);
      Finder rail(String label) =>
          find.byWidgetPredicate((w) => w is TtRailButton && w.label == label);

      // Inside the week: a tag lands.
      await tester.tap(chip('Goa'));
      await tester.pump();
      holds.fireAll();
      await settleApp(tester);
      expect(await clipIdsOf(tester, goa.id), {ids[0]});
      expectNoLock();

      // The week ends while the player is open.
      entitlement.become(weekEnded);
      await tester.pump();

      await tester.tap(chip('Goa'));
      await tester.pump();
      holds.fireAll();
      await settleApp(tester);
      expectLocked(LockContext.tag);
      await notNow(tester);

      await tester.tap(rail('Same'));
      await settleApp(tester);
      expectLocked(LockContext.tag);
      await notNow(tester);

      await tester.tap(rail('Skip'));
      await settleApp(tester);
      expectLocked(LockContext.tag);
      await notNow(tester);

      expect(await clipIdsOf(tester, goa.id), {ids[0]});
      expect(await pendingIds(tester), ids.sublist(1));
      expect(await skippedIds(tester), isEmpty);
    });

    testApp('New reel in the tag player after the end: reel sheet', (
      tester,
    ) async {
      FakeVideoPlayerPlatform.install();
      final holds = FakeHolds();
      await newReel(tester, 'Goa');
      // A reel that is not Collecting: the dock then offers All reels.
      final old = await newReel(tester, 'Old shoot');
      await real(tester, () => reels.setStatus(old.id, ReelStatus.ready));
      await waiting(tester);
      final entitlement = await openPlayer(tester, holds);
      entitlement.become(weekEnded);
      await tester.pump();
      final before = await real(tester, () => reels.watchAll().first);

      // The dock's New reel.
      await tester.tap(find.byType(TtNewReelChip));
      await settleApp(tester);
      expectLocked(LockContext.reel);
      expect(find.text('This clip will be added to it.'), findsNothing);
      await notNow(tester);

      // Closed, it answers again (no open-once window is stuck).
      await tester.tap(find.byType(TtNewReelChip));
      await settleApp(tester);
      expectLocked(LockContext.reel);
      await notNow(tester);

      // All reels' New reel.
      await tester.tap(
        find.byWidgetPredicate((w) => w is TtButton && w.label == 'All reels'),
      );
      await settleApp(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(TtSheet),
          matching: find.byType(TtNewReelChip),
        ),
      );
      await settleApp(tester);
      expectLocked(LockContext.reel);
      expect(find.text('This clip will be added to it.'), findsNothing);
      await notNow(tester);

      expect(await real(tester, () => reels.watchAll().first), before);
      expect(await pendingIds(tester), ids);
    });
  });

  // ---------------------------------------------------- the Shooting card

  testApp('Add earlier videos from the Shooting card: add sheet', (
    tester,
  ) async {
    await real(tester, h.media.turnOnNow);
    await pumpScreen(
      tester,
      const Scaffold(body: SingleChildScrollView(child: ShootingModeSection())),
      overrides: [
        ...h.appOverrides,
        mediaAccessControllerProvider.overrideWith(
          () => FakeAccess(MediaAccessLevel.full),
        ),
      ],
      entitlement: weekEnded,
      settle: false,
    );
    await settleApp(tester);

    await tester.tap(find.text('Earlier videos'));
    await settleApp(tester);

    expectLocked(LockContext.add);
    expect(otherSheets(), findsNothing);
    await notNow(tester);
    expect(find.byType(TtSheet), findsNothing);
  });

  // ------------------------------------------------------- the reel page

  group('the reel page', () {
    Future<(Reel, List<int>)> goaReel(WidgetTester tester) async {
      final goa = await newReel(tester, 'Goa');
      final ids = await real(
        tester,
        () => putInReel(h, goa.id, [for (var i = 1; i <= 4; i++) reelVideo(i)]),
      );
      return (goa, ids);
    }

    testApp('Add videos from a reel: add sheet, no route', (tester) async {
      final (goa, ids) = await goaReel(tester);
      await openReelPage(tester, h, goa.id, entitlement: weekEnded);
      final calls = h.bridge.calls.length;

      await tester.tap(iconButton('Add videos'));
      await settleApp(tester);

      expectLocked(LockContext.add);
      await notNow(tester);
      expect(find.textContaining('the Add videos route'), findsNothing);
      expect(h.bridge.calls.sublist(calls), isNot(contains('accessReport')));
      expect(await clipIdsOf(tester, goa.id), ids.toSet());
    });

    testApp('Add photos: addPhotos sheet, no picker call', (tester) async {
      final (goa, ids) = await goaReel(tester);
      await openReelPage(tester, h, goa.id, entitlement: weekEnded);

      await tester.tap(iconButton('Add photos'));
      await settleApp(tester);

      expectLocked(LockContext.addPhotos);
      await notNow(tester);
      expect(h.bridge.pickPhotosCalls, 0);
      // Closed, it answers again: the open-once window is not stuck.
      await tester.tap(iconButton('Add photos'));
      await settleApp(tester);
      expectLocked(LockContext.addPhotos);
      await notNow(tester);
      expect(h.bridge.pickPhotosCalls, 0);
      expect(await clipIdsOf(tester, goa.id), ids.toSet());
    });

    testApp('Edit video on the reel page and the choosing dock: send sheet, '
        'no editor sheet', (tester) async {
      final (goa, _) = await goaReel(tester);
      // The editors bridge allows nothing: the editor sheet would ask it
      // which editors are installed, and the test would fail at its end.
      await pumpScreen(
        tester,
        ReelDetailScreen(reelId: goa.id),
        overrides: h.appOverrides,
        entitlement: weekEnded,
        settle: false,
        inShell: true,
        location: Routes.reel(goa.id),
      );
      await settleApp(tester);

      await tester.tap(find.byType(TtFab));
      await settleApp(tester);
      expectLocked(LockContext.send);
      expect(otherSheets(), findsNothing);
      await notNow(tester);

      // The choosing dock's Edit.
      await tester.longPress(find.byType(TtClipTile).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit 1 clip'));
      await settleApp(tester);
      expectLocked(LockContext.send);
      expect(otherSheets(), findsNothing);
      await notNow(tester);
      // The choice is kept.
      expect(find.text('1 selected'), findsOneWidget);
      expect(h.editors.calls, isEmpty);
    });

    testApp('Add more clips and Copy to VN folder: send sheet', (tester) async {
      final (goa, ids) = await goaReel(tester);
      await real(
        tester,
        () => startEditing(h, goa.id, EditorApp.vn, copied: [ids[0]]),
      );
      await openReelPage(
        tester,
        h,
        goa.id,
        entitlement: weekEnded,
        size: const Size(360, 1600),
      );

      await tester.tap(find.widgetWithText(TtButton, 'Add more clips'));
      await settleApp(tester);
      expectLocked(LockContext.send);
      await notNow(tester);
      expect(find.textContaining('the picking screen'), findsNothing);

      await tester.tap(find.widgetWithText(TtButton, 'Copy to VN folder'));
      await settleApp(tester);
      expectLocked(LockContext.send);
      await notNow(tester);
      expect(find.textContaining('the picking screen'), findsNothing);

      // Closed, Add more answers again (no open-once window is stuck).
      await tester.tap(find.widgetWithText(TtButton, 'Add more clips'));
      await settleApp(tester);
      expectLocked(LockContext.send);
      await notNow(tester);
    });

    testApp("the picker's New reel row: reel sheet, the picker stays", (
      tester,
    ) async {
      final (goa, _) = await goaReel(tester);
      await newReel(tester, 'London');
      await pumpScreen(
        tester,
        ReelDetailScreen(reelId: goa.id),
        overrides: h.appOverrides,
        entitlement: weekEnded,
        settle: false,
        inShell: true,
        location: Routes.reel(goa.id),
      );
      await settleApp(tester);
      final before = await real(tester, () => reels.watchAll().first);
      await tester.longPress(find.byType(TtClipTile).first);
      await tester.pumpAndSettle();

      for (final action in ['Add to', 'Move']) {
        await tester.tap(dockAction(action));
        await settleApp(tester);
        expect(find.byType(TtReelPickRow), findsOneWidget);

        await tester.tap(find.text('New reel'));
        await settleApp(tester);

        expectLocked(LockContext.reel);
        await notNow(tester);
        // The picker stays, its row not turned into a name field.
        expect(find.byType(TtReelPickRow), findsOneWidget);
        expect(find.text('New reel name'), findsNothing);
        expect(
          find.descendant(
            of: find.byType(TtSheet),
            matching: find.byType(EditableText),
          ),
          findsNothing,
        );
        await tester.tap(find.widgetWithText(TtButton, 'Cancel'));
        await settleApp(tester);
      }
      expect(await real(tester, () => reels.watchAll().first), before);
    });
  });

  // ------------------------------------------------------------- Reels

  testApp('New reel on Reels (empty and with reels): reel sheet, no form', (
    tester,
  ) async {
    Future<void> openReels() async {
      await pumpScreen(
        tester,
        const ReelsScreen(),
        overrides: h.appOverrides,
        entitlement: weekEnded,
        settle: false,
      );
      await settleApp(tester);
    }

    Future<void> expectLockedNoForm() async {
      await settleApp(tester);
      expectLocked(LockContext.reel);
      expect(find.text('Create reel'), findsNothing);
      expect(find.text('Reel name'), findsNothing);
      await notNow(tester);
      expect(find.byType(TtSheet), findsNothing);
    }

    // No reels: the empty state's New reel and the header's + New.
    await openReels();
    await tester.tap(find.widgetWithText(TtButton, 'New reel'));
    await expectLockedNoForm();
    await tester.tap(find.byType(TtHeaderPill));
    await expectLockedNoForm();
    expect(await real(tester, () => reels.watchAll().first), isEmpty);

    // With reels: the header's + New.
    await newReel(tester, 'Goa');
    await openReels();
    await tester.tap(find.byType(TtHeaderPill));
    await expectLockedNoForm();
    expect(await real(tester, () => reels.watchAll().first), hasLength(1));
  });
}
