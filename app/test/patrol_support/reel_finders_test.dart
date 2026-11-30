import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:taketray/app.dart';
import 'package:taketray/data/repositories/reels_repository.dart';
import 'package:taketray/data/repositories/references_repository.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/features/reels/views/reel_detail_screen.dart';
import 'package:taketray/features/reels/views/reel_edit_banner.dart';
import 'package:taketray/features/reels/views/reels_screen.dart';
import 'package:taketray/features/references/views/references_section.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../patrol_test/support/player_finders.dart' show canBeTapped;
import '../../patrol_test/support/reel_finders.dart';
import '../features/reels/edit_session_support.dart';
import '../support/reel_videos.dart';
import '../support/test_app.dart';
import '../support/vm_harness.dart';

/// The finders the Patrol flows tap and wait on (D-161, D-197), checked here
/// against the widgets they find on the phone: the S24 run of 2026-11-22 timed
/// out on both of the references flows' old finders, and Phase 12B moved the
/// New reel button, the reel card and the chosen-clips actions to new widgets.
void main() {
  group('Home: newReelButton, reelCardOf', () {
    late VmHarness h;

    setUp(() {
      h = VmHarness();
      h.editors.allowOnly({'apps'});
    });

    Future<void> settleApp(WidgetTester tester) async {
      await tester.runAsync(settle);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> pumpHome(WidgetTester tester, {required int reels}) async {
      // Tall enough that both cards are on the screen (a finder that asks for
      // a hit-testable one needs it there).
      tester.view
        ..physicalSize = const Size(360, 1600)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repository = h.container.read(reelsRepositoryProvider);
      await tester.runAsync(() async {
        if (reels > 0) await repository.create('Goa');
        if (reels > 1) await repository.create('London');
      });
      await tester.pumpWidget(
        ProviderScope(overrides: h.appOverrides, child: const TakeTrayApp()),
      );
      await settleApp(tester);
    }

    testApp('newReelButton finds one, on an empty Home and with reels', (
      tester,
    ) async {
      await pumpHome(tester, reels: 0);
      // The empty state has a New reel button of its own with the same words:
      // the finder is the header's pill, never both.
      expect(find.text('New reel'), findsOneWidget);
      expect(newReelButton(), findsOneWidget);
      expect(tester.widget(newReelButton()), isA<TtHeaderPill>());
      expect(canBeTapped(newReelButton()), isTrue);

      // With reels there is only the pill; it is still one, and still tappable.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await pumpHome(tester, reels: 2);
      expect(find.text('New reel'), findsNothing);
      expect(newReelButton(), findsOneWidget);
      expect(canBeTapped(newReelButton()), isTrue);
    });

    testApp('newReelButton is the one that opens the New reel form', (
      tester,
    ) async {
      await pumpHome(tester, reels: 2);

      await tester.tap(newReelButton());
      await settleApp(tester);

      expect(find.byType(TtSheet), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(TtSheet),
          matching: find.text('New reel'),
        ),
        findsOneWidget,
      );
    });

    testApp('reelCardOf finds the one card of that name, hit-testable, and '
        'a tap on it opens that reel', (tester) async {
      await pumpHome(tester, reels: 2);

      expect(reelCardOf('Goa'), findsOneWidget);
      expect(reelCardOf('London'), findsOneWidget);
      expect(canBeTapped(reelCardOf('Goa')), isTrue);
      expect(canBeTapped(reelCardOf('London')), isTrue);
      expect(reelCardOf('Paris'), findsNothing);
      expect(
        tester.widget<TtReelCard>(reelCardOf('London')).name,
        'London',
        reason: 'the card, not a text inside it',
      );

      await tester.tap(reelCardOf('London'));
      await settleApp(tester);

      expect(find.byType(ReelDetailScreen), findsOneWidget);
      final page = tester.widget<ReelDetailScreen>(
        find.byType(ReelDetailScreen),
      );
      final london = await tester.runAsync(
        () => h.container.read(reelsRepositoryProvider).watchAll().first,
      );
      expect(page.reelId, london!.singleWhere((r) => r.name == 'London').id);
    });
  });

  group('a reel page while choosing: dockAction, dockEdit', () {
    late VmHarness h;

    setUp(() => h = reelHarness());

    /// "Goa" with three clips, open in the shell with the first one chosen
    /// (a hold), the dock settled in.
    Future<int> choosing(WidgetTester tester) async {
      final goa = await real(
        tester,
        () => h.container.read(reelsRepositoryProvider).create('Goa'),
      );
      await real(
        tester,
        () => putInReel(h, goa.id, [for (var i = 1; i <= 3; i++) reelVideo(i)]),
      );
      await openReelPage(
        tester,
        h,
        goa.id,
        size: const Size(360, 1600),
        inShell: true,
      );
      await tester.longPress(find.byType(TtClipTile).first);
      await tester.pumpAndSettle();
      return goa.id;
    }

    testApp('each of the four actions is found once, by its visible words, '
        'and is hit-testable', (tester) async {
      await choosing(tester);

      expect(find.byType(TtSelectionDock), findsOneWidget);
      for (final label in ['Share', 'Add to', 'Move', 'Remove']) {
        expect(dockAction(label), findsOneWidget, reason: label);
        expect(canBeTapped(dockAction(label)), isTrue, reason: label);
      }
      expect(dockAction('Choose'), findsNothing);
    });

    testApp("dockAction is the dock's, not a button of the page with the same "
        'words', (tester) async {
      await choosing(tester);
      // "Select all" is on the page's selection bar, not in the dock.
      expect(find.text('Select all'), findsWidgets);
      expect(dockAction('Select all'), findsNothing);
    });

    testApp('dockEdit finds the one Edit button, hit-testable; its words '
        'follow what is chosen', (tester) async {
      await choosing(tester);

      expect(dockEdit(), findsOneWidget);
      expect(canBeTapped(dockEdit()), isTrue);
      expect(isEnabledButton(dockEdit()), isTrue, reason: 'a clip is chosen');
      expect(readyToTap(dockEdit(), enabled: true), isTrue);
      expect(
        find.descendant(of: dockEdit(), matching: find.text('Edit 1 clip')),
        findsOneWidget,
      );

      await tester.tap(find.byType(TtClipTile).at(2));
      await tester.pumpAndSettle();
      expect(dockEdit(), findsOneWidget);
      expect(
        find.descendant(of: dockEdit(), matching: find.text('Edit 2 clips')),
        findsOneWidget,
      );
    });

    testApp('while the reel is being edited the dock has a note, so there is '
        'no Edit button to find (R1)', (tester) async {
      final goa = await real(
        tester,
        () => h.container.read(reelsRepositoryProvider).create('Goa'),
      );
      final ids = await real(
        tester,
        () => putInReel(h, goa.id, [reelVideo(1), reelVideo(2)]),
      );
      await real(
        tester,
        () => startEditing(h, goa.id, EditorApp.vn, copied: [ids.first]),
      );
      await openReelPage(
        tester,
        h,
        goa.id,
        size: const Size(360, 1600),
        inShell: true,
      );
      await tester.longPress(find.byType(TtClipTile).first);
      await tester.pumpAndSettle();

      expect(find.byType(TtSelectionDock), findsOneWidget);
      expect(dockEdit(), findsNothing);
      // The four actions are still there.
      expect(dockAction('Remove'), findsOneWidget);
    });

    testApp('no dock, no finders: before a hold nothing is found', (
      tester,
    ) async {
      final goa = await real(
        tester,
        () => h.container.read(reelsRepositoryProvider).create('Goa'),
      );
      await real(tester, () => putInReel(h, goa.id, [reelVideo(1)]));
      await openReelPage(tester, h, goa.id, size: const Size(360, 1600));

      expect(dockAction('Remove'), findsNothing);
      expect(dockEdit(), findsNothing);
      expect(canBeTapped(dockEdit()), isFalse);
    });
  });

  group('readyToTap: a target a tap can land on, and (for a button) one that '
      'is on', () {
    Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Center(child: child)),
      ),
    );

    testWidgets('nothing found is not ready, enabled or not', (tester) async {
      await pump(tester, const SizedBox());
      expect(readyToTap(find.text('Edit')), isFalse);
      expect(readyToTap(find.text('Edit'), enabled: true), isFalse);
      expect(isEnabledButton(find.text('Edit')), isFalse);
    });

    testWidgets('a disabled button can be hit, so only enabled: true waits '
        'for it to come on', (tester) async {
      await pump(
        tester,
        const FilledButton(onPressed: null, child: Text('Edit')),
      );
      final button = find.byType(FilledButton);
      expect(canBeTapped(button), isTrue, reason: 'a hit lands on it');
      expect(isEnabledButton(button), isFalse);
      expect(readyToTap(button), isTrue, reason: 'no enabled: true asked');
      expect(readyToTap(button, enabled: true), isFalse);
    });

    testWidgets('the same button once it has a handler is ready', (
      tester,
    ) async {
      await pump(
        tester,
        FilledButton(onPressed: () {}, child: const Text('Edit')),
      );
      final button = find.byType(FilledButton);
      expect(isEnabledButton(button), isTrue);
      expect(readyToTap(button, enabled: true), isTrue);
    });

    testWidgets('an enabled button under a scrim is not ready: a tap would '
        'hit the scrim', (tester) async {
      await pump(
        tester,
        Stack(
          alignment: Alignment.center,
          children: [
            FilledButton(onPressed: () {}, child: const Text('Edit')),
            const ModalBarrier(dismissible: false),
          ],
        ),
      );
      final button = find.byType(FilledButton);
      expect(isEnabledButton(button), isTrue);
      expect(readyToTap(button, enabled: true), isFalse);
    });

    testWidgets('a widget that is no button is not an enabled button', (
      tester,
    ) async {
      await pump(tester, const Text('Edit'));
      expect(isEnabledButton(find.text('Edit')), isFalse);
      expect(readyToTap(find.text('Edit')), isTrue);
      expect(readyToTap(find.text('Edit'), enabled: true), isFalse);
    });
  });

  group('revealClipTile: a tile the banner and sections push off the '
      'screen', () {
    late VmHarness h;

    setUp(() => h = reelHarness());

    /// "Goa" with three clips in a VN session with one copy (so the page has
    /// its banner), on a short screen: the first row of tiles is built (it is
    /// within the list's cache) but lies below the bottom of the screen. (At
    /// 600 dp tall its middle is just on screen; at 700 dp the page fits.)
    Future<void> sessionPage(WidgetTester tester) async {
      final goa = await real(
        tester,
        () => h.container.read(reelsRepositoryProvider).create('Goa'),
      );
      final ids = await real(
        tester,
        () => putInReel(h, goa.id, [for (var i = 1; i <= 3; i++) reelVideo(i)]),
      );
      await real(
        tester,
        () => startEditing(h, goa.id, EditorApp.vn, copied: [ids.first]),
      );
      await openReelPage(
        tester,
        h,
        goa.id,
        size: const Size(360, 560),
        inShell: true,
      );
    }

    final tile = find.descendant(
      of: find.byType(ReelDetailScreen),
      matching: find.byType(TtClipTile),
    );

    testApp('the first tile is in the tree but cannot be hit until it is '
        'scrolled into view (the S24 failure)', (tester) async {
      await sessionPage(tester);

      expect(find.byType(ReelEditBanner), findsOneWidget);
      expect(tile, findsWidgets, reason: 'in the tree');
      expect(
        canBeTapped(tile.first),
        isFalse,
        reason: 'under the page above it: a Patrol tap waits for this',
      );
      expect(tile.first.hitTestable(), findsNothing);

      await revealClipTile(tester, tile.first);

      expect(canBeTapped(tile.first), isTrue);
      expect(tile.first.hitTestable(), findsOneWidget);
      // Clear of the top bar and the bottom (the dock and nav pill lie there).
      final rect = tester.getRect(tile.first);
      final body = tester.getRect(find.byType(CustomScrollView));
      expect(rect.top, greaterThanOrEqualTo(body.top));
      expect(rect.bottom, lessThanOrEqualTo(body.bottom));
    });

    testApp('a revealed tile can be held, and another tapped to add it', (
      tester,
    ) async {
      await sessionPage(tester);
      // Choosing starts with a hold on the first tile, once it is on screen.
      await revealClipTile(tester, tile.first);
      await tester.longPress(tile.first);
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);

      // The second tile, revealed and tapped the way the flow does it.
      await revealClipTile(tester, tile.at(1));
      await tester.tap(tile.at(1).hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);
    });

    testApp('a tile already in the middle stays where it is', (tester) async {
      await sessionPage(tester);
      await revealClipTile(tester, tile.first);
      final before = tester.getRect(tile.first);
      await revealClipTile(tester, tile.first);
      expect(tester.getRect(tile.first), before);
    });
  });

  group('reelPageOf', () {
    late VmHarness h;

    setUp(() {
      h = VmHarness();
      // Home asks which editor apps are on the phone.
      h.editors.allowOnly({'apps'});
    });

    Future<void> settleApp(WidgetTester tester) async {
      await tester.runAsync(settle);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testApp('finds the page opened at its References, with the name scrolled '
        'away', (tester) async {
      final reels = h.container.read(reelsRepositoryProvider);
      final references = h.container.read(referencesRepositoryProvider);
      final ids = await tester.runAsync(() async {
        final goa = await reels.create(
          'Goa',
          description: 'Wide shot of the harbour at dawn',
        );
        final other = await reels.create('London');
        await references.add(goa.id, 'https://example.com/a1');
        await references.add(goa.id, 'https://example.com/a2');
        return (goa: goa.id, other: other.id);
      });
      await tester.pumpWidget(
        ProviderScope(overrides: h.appOverrides, child: const TakeTrayApp()),
      );
      await settleApp(tester);
      unawaited(
        GoRouter.of(tester.element(find.byType(ReelsScreen)))
            .push(Routes.reelReferences(ids!.goa)),
      );
      await settleApp(tester);

      // As on the S24: the page scrolled to its References section, and the
      // header with the name went off the screen (a finder skips it then).
      expect(find.byType(ReferencesSection), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ReelDetailScreen),
          matching: find.text('Goa'),
        ),
        findsNothing,
      );
      expect(reelPageOf(ids.goa, 'Goa'), findsOneWidget);
      expect(reelPageOf(ids.other, 'London'), findsNothing);
    });
  });
}
