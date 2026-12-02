import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/core/clock.dart';
import 'package:taketray/data/backup/backup_actions.dart';
import 'package:taketray/data/repositories/clips_repository.dart';
import 'package:taketray/data/repositories/edit_sessions_repository.dart';
import 'package:taketray/data/repositories/reels_repository.dart';
import 'package:taketray/data/repositories/references_repository.dart';
import 'package:taketray/domain/models/clip_local_time.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/domain/models/enums.dart';
import 'package:taketray/domain/models/media.dart';
import 'package:taketray/domain/models/reel.dart';
import 'package:taketray/features/media_access/view_models/media_access_controller.dart';
import 'package:taketray/features/reels/views/clip_viewer_screen.dart';
import 'package:taketray/features/reels/views/reel_detail_screen.dart';
import 'package:taketray/features/settings/view_models/settings_controller.dart';
import 'package:taketray/features/settings/views/backup_screen.dart';
import 'package:taketray/features/settings/views/settings_screen.dart';
import 'package:taketray/features/shooting_mode/views/shooting_mode_section.dart';
import 'package:taketray/features/subscription/views/require_plan.dart';
import 'package:taketray/features/tagging/view_models/skipped_controller.dart';
import 'package:taketray/features/tagging/view_models/to_tag_controller.dart';
import 'package:taketray/features/tagging/view_models/to_tag_times.dart';
import 'package:taketray/features/tagging/views/skipped_screen.dart';
import 'package:taketray/features/tagging/views/to_tag_screen.dart';
import 'package:taketray/platform/files_bridge.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../support/fake_backup_actions.dart';
import '../../support/fake_files_bridge.dart';
import '../../support/fake_media_bridge.dart' show fakeVideo;
import '../../support/fake_video_player.dart';
import '../../support/pump_screen.dart';
import '../../support/reel_videos.dart';
import '../../support/test_app.dart';
import '../../support/view_model_fakes.dart';
import '../../support/vm_harness.dart';
import '../reels/edit_session_support.dart' show openReelPage, startEditing;
import '../tagging/views/skipped_screen_test.dart' show DbSkipped;
import '../tagging/views/to_tag_actions_test.dart' show DbToTag;
import 'locked_support.dart';

/// With the free week over, everything the handoff's "Still works" list
/// names works, and no locked sheet ever opens (D-235, D-170 decision 5).
/// Nothing is hidden and nothing is deleted by the lock.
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

  Future<List<int>> pendingIds(WidgetTester tester) async => [
    for (final c in await real(tester, h.media.toTag)) c.id,
  ];

  Future<Set<int>> clipIdsOf(WidgetTester tester, int reelId) =>
      real(tester, () => clips.clipIdsOfReel(reelId));

  /// "Goa" with four clips on the phone; the reel and the clip ids.
  Future<(Reel, List<int>)> goaReel(WidgetTester tester) async {
    final goa = await real(tester, () => reels.create('Goa'));
    final ids = await real(
      tester,
      () => putInReel(h, goa.id, [for (var i = 1; i <= 4; i++) reelVideo(i)]),
    );
    return (goa, ids);
  }

  Finder iconButton(String label) => find.byWidgetPredicate(
    (w) => w is TtIconButton && w.semanticLabel == label,
    description: 'the "$label" button',
  );

  Finder dockAction(String label) => find.descendant(
    of: find.byType(TtSelectionDock),
    matching: find.text(label),
  );

  /// Reel [id]'s page in the app's shell, at its own location (the dock
  /// takes the nav pill's place while choosing).
  Future<void> openInShell(WidgetTester tester, int id) async {
    await pumpScreen(
      tester,
      ReelDetailScreen(reelId: id),
      overrides: h.appOverrides,
      entitlement: weekEnded,
      settle: false,
      inShell: true,
      location: Routes.reel(id),
    );
    await settleApp(tester);
  }

  Widget shootingCard() =>
      const Scaffold(body: SingleChildScrollView(child: ShootingModeSection()));

  testApp('Shooting mode on and off', (tester) async {
    await pumpScreen(
      tester,
      shootingCard(),
      overrides: h.appOverrides,
      entitlement: weekEnded,
      settle: false,
    );
    await settleApp(tester);

    await tester.tap(find.byType(TtSwitch));
    await settleApp(tester);
    expectNoLock();
    expect(find.text('Shooting'), findsOneWidget);
    expect((await real(tester, h.media.phoneState.loadShooting)).on, isTrue);

    await tester.tap(find.byType(TtSwitch));
    await settleApp(tester);
    expectNoLock();
    expect(find.text('Shooting mode'), findsOneWidget);
    expect((await real(tester, h.media.phoneState.loadShooting)).on, isFalse);
  });

  testApp('Shooting mode keeps collecting: a scan adds the new clip to To '
      'tag', (tester) async {
    // A video from before Shooting mode went on, which it does not take.
    h.bridge.put([fakeVideo(id: 1, generation: 5)]);
    await real(tester, h.media.turnOnNow);
    // Filmed after Shooting mode went on.
    h.bridge.put([fakeVideo(id: 6, generation: 6)]);

    // Opening To tag scans, with the real controller.
    await pumpScreen(
      tester,
      const ToTagScreen(),
      overrides: [
        ...h.appOverrides,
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
    await settleApp(tester);

    expectNoLock();
    final waiting = await real(tester, h.media.toTag);
    expect([for (final c in waiting) c.mediaStoreId], [6]);
    expect(find.byType(TtClipTile), findsOneWidget);
  });

  testApp('To tag as a list', (tester) async {
    final ids = await real(
      tester,
      () => h.media.store([reelVideo(1), reelVideo(2), reelVideo(3)]),
    );
    await pumpScreen(
      tester,
      const ToTagScreen(),
      overrides: [
        ...h.appOverrides,
        toTagControllerProvider.overrideWith(DbToTag.new),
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

    expectNoLock();
    expect(find.byType(TtClipTile), findsNWidgets(3));
    expect(find.text('Start tagging'), findsOneWidget);
    expect(await pendingIds(tester), ids);
  });

  testApp('watching a clip', (tester) async {
    final (goa, ids) = await goaReel(tester);
    await openReelPage(tester, h, goa.id, entitlement: weekEnded);

    await tester.tap(find.byType(TtClipTile).first);
    await settleApp(tester);

    expectNoLock();
    expect(find.text(clipRouteMarker(goa.id, ids[0])), findsOneWidget);
  });

  testApp('references', (tester) async {
    // The reel page asks which editors are installed once it has a reference.
    h.editors.allowOnly({'apps'});
    final (goa, _) = await goaReel(tester);
    final refs = h.container.read(referencesRepositoryProvider);
    await real(
      tester,
      () => refs.add(goa.id, 'https://www.instagram.com/reel/A1/'),
    );
    await openReelPage(tester, h, goa.id, entitlement: weekEnded);

    await tester.tap(find.byWidgetPredicate((w) => w is TtReferenceCard));
    await tester.pump();
    await settleApp(tester);

    expectNoLock();
    // The stored (tidied) link is opened.
    expect(h.links.opened, hasLength(1));
    expect(h.links.opened.single, contains('instagram.com'));
  });

  testApp('a status change', (tester) async {
    final (goa, _) = await goaReel(tester);
    await openReelPage(tester, h, goa.id, entitlement: weekEnded);

    await tester.tap(find.byType(TtStatusPill));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ready to edit'));
    await settleApp(tester);

    expectNoLock();
    expect(
      (await real(tester, () => reels.getById(goa.id)))!.status,
      ReelStatus.ready,
    );
  });

  testApp('Done editing removes the VN copies', (tester) async {
    final (goa, ids) = await goaReel(tester);
    await real(
      tester,
      () => startEditing(h, goa.id, EditorApp.vn, copied: [ids[0], ids[1]]),
    );
    h.editors.allow({'deleteCopies'});
    await openReelPage(tester, h, goa.id, entitlement: weekEnded);

    await tester.tap(find.widgetWithText(TtButton, 'Done editing'));
    await settleApp(tester);
    expectNoLock();
    await tester.tap(find.text('Delete copies'));
    await tester.runAsync(settle);
    await tester.pump();
    await tester.runAsync(settle);
    await tester.pump();

    expectNoLock();
    expect(h.editors.calls.where((c) => c == 'deleteCopies'), hasLength(1));
    expect(
      await real(
        tester,
        () =>
            h.container.read(editSessionsRepositoryProvider).editState(goa.id),
      ),
      isNull,
    );
    // Let the Published offer come and go, so no timer is left.
    await tester.pump(const Duration(milliseconds: 1500));
    await settleApp(tester);
  });

  testApp('deleting a reel and a clip', (tester) async {
    FakeVideoPlayerPlatform.install();
    final (goa, ids) = await goaReel(tester);
    final (london, londonIds) = await () async {
      final reel = await real(tester, () => reels.create('London'));
      final added = await real(
        tester,
        () => putInReel(h, reel.id, [reelVideo(7)]),
      );
      return (reel, added);
    }();

    // A clip: Remove on the viewer.
    await pumpScreen(
      tester,
      ClipViewerScreen(reelId: goa.id, clipId: ids[1]),
      overrides: h.appOverrides,
      entitlement: weekEnded,
      brightness: Brightness.dark,
      settle: false,
    );
    await settleApp(tester);
    await tester.tap(find.text('Remove'));
    await settleApp(tester);
    expectNoLock();
    expect(await clipIdsOf(tester, goa.id), {ids[0], ids[2], ids[3]});

    // A reel: Delete reel from its page's menu.
    await openReelPage(tester, h, london.id, entitlement: weekEnded);
    await tester.tap(iconButton('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete reel'));
    await tester.pumpAndSettle();
    expectNoLock();
    await tester.tap(find.widgetWithText(TtButton, 'Delete reel').last);
    await settleApp(tester);

    expectNoLock();
    expect(await real(tester, () => reels.getById(london.id)), isNull);
    expect(londonIds, hasLength(1));
  });

  testApp('Settings', (tester) async {
    await pumpScreen(
      tester,
      const SettingsScreen(),
      overrides: [
        ...h.appOverrides,
        mediaAccessControllerProvider.overrideWith(
          () => FakeAccess(MediaAccessLevel.full),
        ),
      ],
      entitlement: weekEnded,
      size: const Size(360, 2400),
      settle: false,
    );
    await settleApp(tester);

    expectNoLock();
    await tester.tap(find.text('Export and import'));
    await settleApp(tester);

    expectNoLock();
    expect(find.text(backupRouteMarker), findsOneWidget);
  });

  testApp('export and import', (tester) async {
    final actions = FakeBackupActions();
    final files = FakeFilesBridge()..openAnswer = '{}';
    await pumpScreen(
      tester,
      const BackupScreen(),
      overrides: <Override>[
        clockProvider.overrideWithValue(h.media.clock),
        backupActionsProvider.overrideWithValue(actions),
        filesBridgeProvider.overrideWithValue(files),
        lastExportProvider.overrideWith((ref) async => null),
      ],
      entitlement: weekEnded,
      settle: false,
    );
    await settleApp(tester);

    await tester.tap(find.widgetWithText(TtButton, 'Export backup'));
    await tester.pumpAndSettle();
    expectNoLock();
    expect(find.text('Backup saved'), findsOneWidget);
    expect(files.saved, hasLength(1));

    await tester.tap(find.widgetWithText(TtButton, 'Import backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TtButton, 'Import'));
    await tester.pumpAndSettle();
    expectNoLock();
    expect(find.text('Backup imported'), findsOneWidget);
    expect(actions.imported, hasLength(1));
  });

  testApp("Skipped's Restore", (tester) async {
    final ids = await real(
      tester,
      () => h.media.store([reelVideo(1), reelVideo(2)]),
    );
    await real(tester, () => clips.skipClips(ids));
    await pumpScreen(
      tester,
      const SkippedScreen(),
      overrides: [
        ...h.appOverrides,
        skippedControllerProvider.overrideWith(DbSkipped.new),
        toTagControllerProvider.overrideWith(DbToTag.new),
        skippedTimesProvider.overrideWith(
          (ref) async => const <int, ClipLocalTime>{},
        ),
      ],
      entitlement: weekEnded,
      settle: false,
    );
    await settleApp(tester);

    await tester.tap(find.byKey(ValueKey(ids[1])));
    await settleApp(tester);

    expectNoLock();
    expect(await pendingIds(tester), [ids[1]]);
    expect(find.text('Restored to To tag'), findsOneWidget);
  });

  testApp("editing a reel's details", (tester) async {
    final (goa, _) = await goaReel(tester);
    await openReelPage(tester, h, goa.id, entitlement: weekEnded);

    await tester.tap(iconButton('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reel details'));
    await tester.pumpAndSettle();
    expectNoLock();
    await tester.enterText(find.byType(EditableText).first, 'Goa trip');
    await tester.tap(find.text('Save'));
    await settleApp(tester);

    expectNoLock();
    expect((await real(tester, () => reels.getById(goa.id)))!.name, 'Goa trip');
  });

  testApp('moving a clip to another reel', (tester) async {
    final (goa, ids) = await goaReel(tester);
    final london = await real(tester, () => reels.create('London'));
    await openInShell(tester, goa.id);

    await tester.longPress(find.byType(TtClipTile).first);
    await tester.pumpAndSettle();
    await tester.tap(dockAction('Move'));
    await settleApp(tester);
    expectNoLock();
    await tester.tap(find.text('London'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TtButton, 'Move'));
    await settleApp(tester);

    expectNoLock();
    expect(await clipIdsOf(tester, london.id), {ids[0]});
    expect(await clipIdsOf(tester, goa.id), {ids[1], ids[2], ids[3]});
  });

  testApp('adding a clip to another reel', (tester) async {
    final (goa, ids) = await goaReel(tester);
    final london = await real(tester, () => reels.create('London'));
    await openInShell(tester, goa.id);

    await tester.longPress(find.byType(TtClipTile).first);
    await tester.pumpAndSettle();
    await tester.tap(dockAction('Add to'));
    await settleApp(tester);
    await tester.tap(find.text('London'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TtButton, 'Add to 1 reel'));
    await settleApp(tester);

    expectNoLock();
    expect(await clipIdsOf(tester, london.id), {ids[0]});
    expect(await clipIdsOf(tester, goa.id), ids.toSet());
  });

  testApp('Share from the choosing dock (F18)', (tester) async {
    h.editors.allow({'shareWithChooser'});
    final (goa, _) = await goaReel(tester);
    await openInShell(tester, goa.id);

    await tester.longPress(find.byType(TtClipTile).first);
    await tester.pumpAndSettle();
    await tester.tap(dockAction('Share'));
    await settleApp(tester);

    expectNoLock();
    expect(h.editors.chooserShares, hasLength(1));
  });

  testApp('Share from the clip viewer (F18)', (tester) async {
    FakeVideoPlayerPlatform.install();
    h.editors.allow({'shareWithChooser'});
    final (goa, ids) = await goaReel(tester);
    await pumpScreen(
      tester,
      ClipViewerScreen(reelId: goa.id, clipId: ids[0]),
      overrides: h.appOverrides,
      entitlement: weekEnded,
      brightness: Brightness.dark,
      settle: false,
    );
    await settleApp(tester);

    await tester.tap(find.text('Share'));
    await settleApp(tester);

    expectNoLock();
    expect(h.editors.chooserShares, hasLength(1));
  });

  test('the lock list holds none of delete, Done editing, Shooting mode, '
      'export, import, watching or opening clips, references, status '
      'changes and Settings (D-233)', () {
    // Every gate in the app, as (file, context): the handoff's list and
    // R15-13, and nothing else.
    final calls = <String>[];
    final gate = RegExp(r'requirePlan\(\s*\w+,\s*LockContext\.(\w+)\s*\)');
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final source = entity.readAsStringSync();
      for (final match in gate.allMatches(source)) {
        calls.add('${entity.uri.pathSegments.last} ${match.group(1)}');
      }
    }
    calls.sort();
    expect(calls, [
      'reel_choosing_dock.dart send',
      'reel_detail_screen.dart add',
      'reel_detail_screen.dart addPhotos',
      'reel_detail_screen.dart send',
      'reel_detail_screen.dart send',
      'reel_picker_sheet.dart reel',
      'reels_screen.dart reel',
      'shooting_mode_section.dart add',
      'tag_player_screen.dart reel',
      'tag_player_screen.dart tag',
      'to_tag_screen.dart add',
      'to_tag_screen.dart add',
      'to_tag_screen.dart tag',
      'to_tag_screen.dart tag',
      'to_tag_screen.dart tag',
      'to_tag_screen.dart tag',
    ]);
    expect(LockContext.values.map((l) => l.name), [
      'tag',
      'send',
      'add',
      'addPhotos',
      'reel',
    ]);

    // The doors that stay open never ask: delete (reels, clips, a missing
    // clip), Done editing, Shooting mode and its scan, backups, the clip
    // viewer (watching, Share, Remove, Add to, Move), references, status
    // changes, Settings, Skipped, the share screen and onboarding.
    const open = [
      'lib/features/reels/views/delete_reel_dialog.dart',
      'lib/features/editors/views/done_editing_dialog.dart',
      'lib/features/shooting_mode/view_models/shooting_mode_controller.dart',
      'lib/features/settings/views/backup_screen.dart',
      'lib/features/settings/views/settings_screen.dart',
      'lib/features/reels/views/clip_viewer_screen.dart',
      'lib/features/references/views/references_section.dart',
      'lib/features/reels/views/reel_status_menu.dart',
      'lib/features/tagging/views/skipped_screen.dart',
      'lib/features/tagging/views/remove_missing_clip.dart',
      'lib/features/editors/views/open_share.dart',
      'lib/features/reels/views/reel_form_sheet.dart',
      'lib/features/add_videos/views/open_add_videos.dart',
    ];
    for (final path in open) {
      final file = File(path);
      expect(file.existsSync(), isTrue, reason: path);
      expect(
        file.readAsStringSync(),
        isNot(contains('requirePlan')),
        reason: path,
      );
    }
  });
}
