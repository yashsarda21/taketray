import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/features/practice_guide/practice_seams.dart';
import 'package:taketray/features/practice_guide/views/practice_handoff_screen.dart';
import 'package:taketray/features/practice_guide/views/practice_loop.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../support/pump_screen.dart';
import '../../support/reel_videos.dart';
import '../../support/test_app.dart';
import '../../support/vm_harness.dart';
import '../editors/copy_support.dart';
import 'practice_pages_support.dart';

/// The hand-off page and the done page of the practice guide (Phase 14,
/// D-218), over a reel of four clips and the practice seams.
void main() {
  late VmHarness h;
  late PracticeRig rig;

  setUp(() {
    h = reelHarness();
    rig = PracticeRig(h);
  });

  Future<GoRouter> handoff(
    WidgetTester tester,
    EditorPick pick, {
    double textScale = 1,
    Size size = const Size(360, 800),
  }) async {
    await rig.setUp(tester);
    final router = await pumpPracticePage(
      tester,
      rig,
      location: Routes.practiceSendOf(pick),
      textScale: textScale,
      size: size,
    );
    return router;
  }

  Future<GoRouter> done(
    WidgetTester tester, {
    double textScale = 1,
    Size size = const Size(360, 800),
  }) async {
    await rig.setUp(tester);
    final router = await pumpPracticePage(
      tester,
      rig,
      location: Routes.practiceDone,
      textScale: textScale,
      size: size,
    );
    return router;
  }

  Finder inCard(Finder what) => find.descendant(
    of: find.byKey(PracticeHandoffScreen.cardKey),
    matching: what,
  );

  TtThemeData themeOf(WidgetTester tester) =>
      tester.element(find.byType(Scaffold).first).tt;

  ColorScheme schemeOf(WidgetTester tester) =>
      Theme.of(tester.element(find.byType(Scaffold).first)).colorScheme;

  Finder button(String label) => find.widgetWithText(TtButton, label);

  String path(GoRouter router) =>
      router.routeInformationProvider.value.uri.path;

  const capcutTitle =
      'In real use, CapCut opens now with your 4 clips in order.';

  group('the seams, in the real app', () {
    test('practice mode is off, and there is no hand-off', () {
      final container = ProviderContainer.test();
      expect(container.read(practiceModeProvider), isFalse);
      expect(container.read(practiceHandOffProvider), isNull);
    });

    test('the practice reel and the exit exist only in a practice run', () {
      final container = ProviderContainer.test();
      expect(() => container.read(practiceReelIdProvider), throwsA(anything));
      expect(() => container.read(practiceExitProvider), throwsA(anything));
    });

    test('a practice container sets them', () async {
      final ends = <PracticeEnd>[];
      final container = ProviderContainer.test(
        overrides: [
          practiceModeProvider.overrideWithValue(true),
          practiceReelIdProvider.overrideWithValue(7),
          practiceExitProvider.overrideWithValue((how) async => ends.add(how)),
          practiceHandOffProvider.overrideWithValue((pick) {}),
        ],
      );
      expect(container.read(practiceModeProvider), isTrue);
      expect(container.read(practiceReelIdProvider), 7);
      await container.read(practiceExitProvider)(PracticeEnd.skip);
      expect(ends, [PracticeEnd.skip]);
      expect(container.read(practiceHandOffProvider), isNotNull);
    });
  });

  group('the hand-off page, by editor', () {
    testApp('CapCut: the title, the name and Practice preview', (tester) async {
      await handoff(tester, EditorPick.capcut);
      expect(find.text(capcutTitle), findsOneWidget);
      expect(
        find.text('You edit there as usual. A practice run sends nothing.'),
        findsOneWidget,
      );
      expect(inCard(find.text('CapCut')), findsOneWidget);
      expect(inCard(find.text('Practice preview')), findsOneWidget);
      // The editor's tile is the sheet's letters, never a picture.
      final icon = tester.widget<TtAppIcon>(find.byType(TtAppIcon));
      expect(icon.png, isNull);
      expect(icon.fallbackLetters, 'C');
    });

    testApp('Edits: the same, with "Instagram Edits"', (tester) async {
      await handoff(tester, EditorPick.edits);
      expect(
        find.text(
          'In real use, Instagram Edits opens now with your 4 clips in order.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('You edit there as usual. A practice run sends nothing.'),
        findsOneWidget,
      );
      expect(inCard(find.text('Instagram Edits')), findsOneWidget);
      expect(
        tester.widget<TtAppIcon>(find.byType(TtAppIcon)).fallbackLetters,
        'E',
      );
    });

    testApp('VN: the copies title and body', (tester) async {
      await handoff(tester, EditorPick.vn);
      expect(
        find.text(
          'In real use, TakeTray copies your 4 clips for VN, then VN opens.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'VN needs its own copies. TakeTray deletes them when you tap Done '
          'editing.',
        ),
        findsOneWidget,
      );
      // Not the CapCut and Edits wording.
      expect(find.textContaining('opens now'), findsNothing);
      expect(find.textContaining('You edit there'), findsNothing);
      expect(inCard(find.text('VN')), findsNWidgets(2)); // the tile, the name
      expect(
        tester.widget<TtAppIcon>(find.byType(TtAppIcon)).fallbackLetters,
        'VN',
      );
    });

    testApp('Other app: the share title and body, "Your editor" on the card', (
      tester,
    ) async {
      await handoff(tester, EditorPick.other);
      expect(
        find.text(
          "In real use, Android's share menu opens with your 4 clips in order.",
        ),
        findsOneWidget,
      );
      expect(
        find.text('Pick any app there. A practice run sends nothing.'),
        findsOneWidget,
      );
      expect(inCard(find.text('Your editor')), findsOneWidget);
      expect(find.textContaining('opens now'), findsNothing);
      // No app icon: the apps glyph, like the sheet's Other app row.
      expect(find.byType(TtAppIcon), findsNothing);
      expect(inCard(find.byIcon(Symbols.apps_rounded)), findsOneWidget);
    });

    test(
      'Routes.practiceSendOf(EditorPick.vn) is /practice/send?editor=vn',
      () {
        expect(
          Routes.practiceSendOf(EditorPick.vn),
          '/practice/send?editor=vn',
        );
        expect(
          Routes.practiceSendOf(EditorPick.capcut),
          '/practice/send?editor=capcut',
        );
      },
    );
  });

  group('the hand-off page, its card', () {
    testApp('the timeline shows the 4 clips in shooting order, numbered 1-4', (
      tester,
    ) async {
      await handoff(tester, EditorPick.capcut);
      expect(
        rig.shootingIds,
        isNot(orderedEquals(rig.savedIds)),
        reason: 'the test only means something if the two orders differ',
      );
      final keys = [
        for (final id in rig.shootingIds) PracticeHandoffScreen.clipKey(id),
      ];
      for (final key in keys) {
        expect(find.byKey(key), findsOneWidget);
      }
      // Left to right in the order they were filmed, not the order saved.
      final xs = [for (final k in keys) tester.getTopLeft(find.byKey(k)).dx];
      expect(xs, orderedEquals([...xs]..sort()));
      expect(xs.toSet(), hasLength(4));
      // The numbers 1 to 4 sit on the clips in that order.
      for (var i = 0; i < 4; i++) {
        expect(
          find.descendant(
            of: find.byKey(keys[i]),
            matching: find.text('${i + 1}'),
          ),
          findsOneWidget,
        );
      }
    });

    testApp('the badges are marigold with dark numbers', (tester) async {
      await handoff(tester, EditorPick.capcut);
      final first = find.byKey(
        PracticeHandoffScreen.clipKey(rig.shootingIds[0]),
      );
      final badge = tester.widget<DecoratedBox>(
        find.descendant(
          of: first,
          matching: find.byKey(PracticeHandoffScreen.badgeKey),
        ),
      );
      expect(
        (badge.decoration as BoxDecoration).color,
        themeOf(tester).colors.practiceBadge,
      );
      final number = tester.widget<Text>(
        find.descendant(of: first, matching: find.text('1')),
      );
      expect(number.style!.color, themeOf(tester).colors.onPracticeBadge);
    });

    testApp('the card is the neutral dark one, radius 24', (tester) async {
      await handoff(tester, EditorPick.capcut);
      final card = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byKey(PracticeHandoffScreen.cardKey),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final decoration = card.decoration as BoxDecoration;
      expect(decoration.color, themeOf(tester).colors.practiceArt);
      expect(decoration.borderRadius, BorderRadius.circular(24));
    });

    testApp(
      'the card reads "CapCut with clips 1, 2, 3 and 4 in filming order"; '
      'the headline is focused',
      (tester) async {
        final semantics = tester.ensureSemantics();
        await handoff(tester, EditorPick.capcut);
        expect(
          tester.getSemantics(find.byKey(PracticeHandoffScreen.cardKey)).label,
          'CapCut with clips 1, 2, 3 and 4 in filming order',
        );
        // One node: its inside is not read on its own.
        expect(find.bySemanticsLabel('Practice preview'), findsNothing);
        expect(
          Focus.of(tester.element(find.text(capcutTitle))).hasPrimaryFocus,
          isTrue,
        );
        expect(
          tester.getSemantics(find.text(capcutTitle)).flagsCollection.isHeader,
          isTrue,
        );
        semantics.dispose();
      },
    );

    testApp('Other app: the card reads "Your editor with clips …"', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await handoff(tester, EditorPick.other);
      expect(
        tester.getSemantics(find.byKey(PracticeHandoffScreen.cardKey)).label,
        'Your editor with clips 1, 2, 3 and 4 in filming order',
      );
      semantics.dispose();
    });

    testApp('while the clips load the card already has its four-clip height: '
        'nothing jumps when they arrive (T6-M3)', (tester) async {
      rig.clipsGate = Completer<void>();
      await rig.setUp(tester);
      await pumpPracticePage(
        tester,
        rig,
        location: Routes.practiceSendOf(EditorPick.capcut),
        settle: false,
      );
      await tester.pump();
      await tester.pump();
      expect(find.byKey(PracticeHandoffScreen.cardKey), findsOneWidget);
      expect(
        find.byKey(PracticeHandoffScreen.clipKey(rig.shootingIds.first)),
        findsNothing,
        reason: 'the clips have not arrived yet',
      );
      final loading = tester.getSize(find.byKey(PracticeHandoffScreen.cardKey));

      rig.clipsGate!.complete();
      await settleApp(tester);

      expect(
        find.byKey(PracticeHandoffScreen.clipKey(rig.shootingIds.first)),
        findsOneWidget,
      );
      expect(
        tester.getSize(find.byKey(PracticeHandoffScreen.cardKey)),
        loading,
      );
    });

    testApp('a reel with no clips shows the card with an empty timeline', (
      tester,
    ) async {
      await rig.setUp(tester, clips: false);
      await pumpPracticePage(
        tester,
        rig,
        location: Routes.practiceSendOf(EditorPick.capcut),
      );
      expect(find.byKey(PracticeHandoffScreen.cardKey), findsOneWidget);
      expect(find.byKey(PracticeHandoffScreen.badgeKey), findsNothing);
      expect(button('Next'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('the hand-off page, Next and Skip guide', () {
    testApp('Next goes to /practice/done and ends nothing', (tester) async {
      final router = await handoff(tester, EditorPick.capcut);
      await tester.tap(button('Next'));
      await settleApp(tester);
      expect(path(router), Routes.practiceDone);
      expect(rig.ends, isEmpty);
      expect(find.text("That's TakeTray"), findsOneWidget);
    });

    testApp('Next, Skip guide and Finish touch no bridge: nothing is sent, '
        'shared, opened or copied (T6-M5)', (tester) async {
      final router = await handoff(tester, EditorPick.capcut);
      await tester.tap(button('Next'));
      await settleApp(tester);
      expect(path(router), Routes.practiceDone);
      await tester.tap(button('Finish'));
      await settleApp(tester);

      expect(rig.ends, [PracticeEnd.finish]);
      // The pictures are read (thumbnails); nothing else of the phone is.
      expect(
        rig.h.bridge.calls.where((c) => c != 'thumbnail'),
        isEmpty,
        reason: 'media',
      );
      expect(rig.h.editors.calls, isEmpty, reason: 'editors');
      expect(rig.h.background.calls, isEmpty, reason: 'background');
      expect(rig.h.copy.calls, isEmpty, reason: 'copy');
      expect(rig.h.files.methods, isEmpty, reason: 'files');
      expect(rig.h.links.opened, isEmpty, reason: 'links');
    });

    testApp('Skip guide calls practiceExit(skip) once, and does not move on', (
      tester,
    ) async {
      final router = await handoff(tester, EditorPick.capcut);
      expect(find.text('Step 6 of 7'), findsOneWidget);
      await tester.tap(find.text('Skip guide'));
      await settleApp(tester);
      expect(rig.ends, [PracticeEnd.skip]);
      expect(path(router), Routes.practiceSend);
    });

    testApp('a second tap while the exit runs does nothing', (tester) async {
      await handoff(tester, EditorPick.vn);
      rig.exitGate = Completer<void>();
      await tester.tap(find.text('Skip guide'));
      await tester.pump();
      await tester.tap(find.text('Skip guide'));
      await tester.pump();
      expect(rig.ends, [PracticeEnd.skip]);
      rig.exitGate!.complete();
      await settleApp(tester);
      expect(rig.ends, [PracticeEnd.skip]);
    });

    testApp('an exit that fails can be tried again, and nothing throws', (
      tester,
    ) async {
      await handoff(tester, EditorPick.edits);
      rig.exitError = Exception('no');
      await tester.tap(find.text('Skip guide'));
      await settleApp(tester);
      expect(rig.ends, [PracticeEnd.skip]);
      expect(tester.takeException(), isNull);
      rig.exitError = null;
      await tester.tap(find.text('Skip guide'));
      await settleApp(tester);
      expect(rig.ends, [PracticeEnd.skip, PracticeEnd.skip]);
    });

    testApp('Next is a large filled button, at least 48 dp tall', (
      tester,
    ) async {
      await handoff(tester, EditorPick.capcut);
      final next = tester.widget<TtButton>(button('Next'));
      expect(next.kind, TtButtonKind.filled);
      expect(next.size, TtButtonSize.large);
      expect(next.expand, isTrue);
      expect(tester.getSize(button('Next')).height, greaterThanOrEqualTo(48));
    });
  });

  group('the exit runs once, whichever page asks', () {
    testApp('Skip guide, then Next: Next does nothing while the exit runs', (
      tester,
    ) async {
      final router = await handoff(tester, EditorPick.capcut);
      rig.exitGate = Completer<void>();
      await tester.tap(find.text('Skip guide'));
      await tester.pump();
      await tester.tap(button('Next'));
      await tester.pump();
      expect(path(router), Routes.practiceSend);
      expect(rig.ends, [PracticeEnd.skip]);
      rig.exitGate!.complete();
      await settleApp(tester);
    });

    testApp('Skip guide, then the done page, then Finish: one exit', (
      tester,
    ) async {
      final router = await handoff(tester, EditorPick.capcut);
      rig.exitGate = Completer<void>();
      await tester.tap(find.text('Skip guide'));
      await tester.pump();
      // Something else takes the person to the done page (a Back, a link).
      router.go(Routes.practiceDone);
      await settleApp(tester);
      await tester.tap(button('Finish'));
      await tester.pump();
      expect(rig.ends, [PracticeEnd.skip]);
      rig.exitGate!.complete();
      await settleApp(tester);
      expect(rig.ends, [PracticeEnd.skip]);
    });

    testApp('once an exit has finished, no page ends the run again', (
      tester,
    ) async {
      final router = await handoff(tester, EditorPick.edits);
      await tester.tap(find.text('Skip guide'));
      await settleApp(tester);
      router.go(Routes.practiceDone);
      await settleApp(tester);
      await tester.tap(button('Finish'));
      await settleApp(tester);
      expect(rig.ends, [PracticeEnd.skip]);
    });

    testApp('a failed exit on one page can be retried on the other', (
      tester,
    ) async {
      final router = await handoff(tester, EditorPick.vn);
      rig.exitError = Exception('no');
      await tester.tap(find.text('Skip guide'));
      await settleApp(tester);
      expect(tester.takeException(), isNull);
      rig.exitError = null;
      router.go(Routes.practiceDone);
      await settleApp(tester);
      await tester.tap(button('Finish'));
      await settleApp(tester);
      expect(rig.ends, [PracticeEnd.skip, PracticeEnd.finish]);
    });
  });

  group('the done page', () {
    testApp('Step 7 of 7, no Skip guide; Finish calls practiceExit(finish)', (
      tester,
    ) async {
      await done(tester);
      expect(find.text('Step 7 of 7'), findsOneWidget);
      expect(find.text('Skip guide'), findsNothing);
      expect(find.text("That's TakeTray"), findsOneWidget);
      expect(
        find.text('Shooting mode on → film → off → tag → edit.'),
        findsOneWidget,
      );
      expect(
        find.text('You can replay this guide from Settings.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Finish clears the practice reel and clips. Your own reels stay as '
          'they are.',
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Symbols.verified_user_rounded), findsOneWidget);
      await tester.tap(button('Finish'));
      await settleApp(tester);
      expect(rig.ends, [PracticeEnd.finish]);
    });

    testApp('the heading is focused, and a heading to a screen reader', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await done(tester);
      expect(
        Focus.of(tester.element(find.text("That's TakeTray"))).hasPrimaryFocus,
        isTrue,
      );
      expect(
        tester
            .getSemantics(find.text("That's TakeTray"))
            .flagsCollection
            .isHeader,
        isTrue,
      );
      semantics.dispose();
    });

    testApp(
      'Finish twice while it runs is one; a failed Finish can be retried',
      (tester) async {
        await done(tester);
        rig
          ..exitGate = Completer<void>()
          ..exitError = Exception('no');
        await tester.tap(button('Finish'));
        await tester.pump();
        await tester.tap(button('Finish'));
        await tester.pump();
        expect(rig.ends, [PracticeEnd.finish]);
        rig.exitGate!.complete();
        await settleApp(tester);
        expect(tester.takeException(), isNull);
        rig
          ..exitGate = null
          ..exitError = null;
        await tester.tap(button('Finish'));
        await settleApp(tester);
        expect(rig.ends, [PracticeEnd.finish, PracticeEnd.finish]);
      },
    );

    testApp('Finish is a large filled button, at least 48 dp tall', (
      tester,
    ) async {
      await done(tester);
      final finish = tester.widget<TtButton>(button('Finish'));
      expect(finish.kind, TtButtonKind.filled);
      expect(finish.size, TtButtonSize.large);
      expect(tester.getSize(button('Finish')).height, greaterThanOrEqualTo(48));
    });
  });

  group('the loop', () {
    testApp('the loop reads "Shooting mode on, film, off, tag, edit"', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await done(tester);
      expect(
        find.bySemanticsLabel('Shooting mode on, film, off, tag, edit'),
        findsOneWidget,
      );
      // Its five labels are not read one by one.
      expect(find.bySemanticsLabel('Film'), findsNothing);
      semantics.dispose();
    });

    testApp('five 52 dp tiles in a row with four chevrons between them', (
      tester,
    ) async {
      await done(tester);
      final tiles = [
        for (var i = 0; i < 5; i++) find.byKey(PracticeLoop.tileKey(i)),
      ];
      for (final tile in tiles) {
        expect(tester.getSize(tile), const Size.square(52));
      }
      expect({for (final t in tiles) tester.getTopLeft(t).dy}, hasLength(1));
      final lefts = [for (final t in tiles) tester.getTopLeft(t).dx];
      expect(lefts, orderedEquals([...lefts]..sort()));
      expect(find.byKey(PracticeLoop.chevronKey), findsNWidgets(4));
      for (final label in ['On', 'Film', 'Off', 'Tag', 'Edit']) {
        expect(find.text(label), findsOneWidget);
      }
    });

    testApp('the tiles wear the colours of the handoff', (tester) async {
      await done(tester);
      final colors = themeOf(tester).colors;
      final scheme = schemeOf(tester);
      Color fill(int i) =>
          (tester
                      .widget<DecoratedBox>(
                        find.descendant(
                          of: find.byKey(PracticeLoop.tileKey(i)),
                          matching: find.byType(DecoratedBox),
                        ),
                      )
                      .decoration
                  as BoxDecoration)
              .color!;
      Color glyph(int i) => tester
          .widget<Icon>(
            find.descendant(
              of: find.byKey(PracticeLoop.tileKey(i)),
              matching: find.byType(Icon),
            ),
          )
          .color!;
      expect(fill(0), scheme.secondaryContainer);
      expect(glyph(0), scheme.onSecondaryContainer);
      expect(glyph(1), colors.record); // Film: the record dot
      expect(fill(2), scheme.surfaceContainerHigh); // Off: plain
      expect(glyph(2), scheme.onSurface);
      expect(fill(3), scheme.tertiaryContainer);
      expect(glyph(3), scheme.onTertiaryContainer);
      expect(fill(4), scheme.primary);
      expect(glyph(4), scheme.onPrimary);
    });

    testApp('mini: 40 dp tiles, labelMedium', (tester) async {
      await pumpScreen(tester, const Scaffold(body: PracticeLoop(mini: true)));
      for (var i = 0; i < 5; i++) {
        expect(
          tester.getSize(find.byKey(PracticeLoop.tileKey(i))),
          const Size.square(40),
        );
      }
      expect(
        tester.widget<Text>(find.text('Film')).style!.fontSize,
        themeOf(tester).text.material.labelMedium!.fontSize,
      );
    });

    testApp('at text 1.5 and up it is a list: one tile under the next', (
      tester,
    ) async {
      await done(tester, textScale: 1.5);
      final tiles = [
        for (var i = 0; i < 5; i++) find.byKey(PracticeLoop.tileKey(i)),
      ];
      expect({for (final t in tiles) tester.getTopLeft(t).dx}, hasLength(1));
      final tops = [for (final t in tiles) tester.getTopLeft(t).dy];
      expect(tops, orderedEquals([...tops]..sort()));
      expect(find.byKey(PracticeLoop.chevronKey), findsNothing);
    });

    testApp('just under 1.5 it is still a row', (tester) async {
      await done(tester, textScale: 1.4);
      final tops = {
        for (var i = 0; i < 5; i++)
          tester.getTopLeft(find.byKey(PracticeLoop.tileKey(i))).dy,
      };
      expect(tops, hasLength(1));
    });
  });

  group('large text', () {
    testApp(
      'done at 2x: the loop is a list, the body scrolls, Finish stays pinned '
      'and visible',
      (tester) async {
        await done(tester, textScale: 2, size: const Size(360, 560));
        final finish = button('Finish');
        // Finish is not in the scrolling body.
        expect(
          find.descendant(
            of: find.byType(Scrollable),
            matching: find.byType(TtButton),
          ),
          findsNothing,
        );
        final before = tester.getRect(finish);
        expect(before.bottom, lessThanOrEqualTo(560));
        expect(before.top, greaterThan(0));
        // The body is taller than what shows, and it scrolls.
        expect(
          tester
              .state<ScrollableState>(find.byType(Scrollable).first)
              .position
              .maxScrollExtent,
          greaterThan(0),
        );
        final tile = find.byKey(PracticeLoop.tileKey(0));
        final tileTop = tester.getTopLeft(tile).dy;
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
        await tester.pump();
        expect(tester.getTopLeft(tile).dy, lessThan(tileTop));
        // Finish has not moved, and still works.
        expect(tester.getRect(finish), before);
        await tester.tap(finish);
        await settleApp(tester);
        expect(rig.ends, [PracticeEnd.finish]);
      },
    );

    testApp('done at 2x: the last line is reachable by scrolling', (
      tester,
    ) async {
      await done(tester, textScale: 2, size: const Size(360, 560));
      final safe = find.textContaining('Finish clears the practice reel');
      // Before scrolling the last line is under the pinned Finish.
      expect(
        tester.getRect(safe).bottom,
        greaterThan(tester.getRect(button('Finish')).top),
      );
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(
            tester
                .state<ScrollableState>(find.byType(Scrollable).first)
                .position
                .maxScrollExtent,
          );
      await tester.pump();
      expect(
        tester.getRect(safe).bottom,
        lessThanOrEqualTo(tester.getRect(button('Finish')).top),
      );
      expect(tester.getRect(safe).top, greaterThan(0));
    });

    testApp('hand-off at 2x: preview 110 dp, Next pinned and visible', (
      tester,
    ) async {
      await handoff(
        tester,
        EditorPick.capcut,
        textScale: 2,
        size: const Size(360, 560),
      );
      expect(
        tester.getSize(find.byKey(PracticeHandoffScreen.previewKey)).height,
        110,
      );
      expect(
        find.descendant(
          of: find.byType(Scrollable),
          matching: find.byType(TtButton),
        ),
        findsNothing,
      );
      final before = tester.getRect(button('Next'));
      expect(before.bottom, lessThanOrEqualTo(560));
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
      await tester.pump();
      expect(tester.getRect(button('Next')), before);
    });

    testApp('hand-off at 1x: preview 150 dp', (tester) async {
      await handoff(tester, EditorPick.capcut);
      expect(
        tester.getSize(find.byKey(PracticeHandoffScreen.previewKey)).height,
        150,
      );
    });

    testApp('hand-off at 1.5x: preview 110 dp; at 1.4x it is still 150', (
      tester,
    ) async {
      await handoff(tester, EditorPick.capcut, textScale: 1.5);
      expect(
        tester.getSize(find.byKey(PracticeHandoffScreen.previewKey)).height,
        110,
      );
    });

    testApp('hand-off just under 1.5x: preview still 150 dp', (tester) async {
      await handoff(tester, EditorPick.capcut, textScale: 1.4);
      expect(
        tester.getSize(find.byKey(PracticeHandoffScreen.previewKey)).height,
        150,
      );
    });

    testApp('hand-off at 2x with the long editor name: nothing overflows', (
      tester,
    ) async {
      await handoff(
        tester,
        EditorPick.edits,
        textScale: 2,
        size: const Size(360, 640),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('nothing overflows, at any text size on a small phone', () {
    for (final scale in [1.0, 1.3, 1.5, 2.0]) {
      testApp('done at ${scale}x on 360 x 640', (tester) async {
        await done(tester, textScale: scale, size: const Size(360, 640));
        expect(tester.takeException(), isNull);
        expect(button('Finish'), findsOneWidget);
        expect(tester.getRect(button('Finish')).bottom, lessThanOrEqualTo(640));
      });

      for (final pick in EditorPick.values) {
        testApp('hand-off for ${pick.name} at ${scale}x on 360 x 640', (
          tester,
        ) async {
          await handoff(
            tester,
            pick,
            textScale: scale,
            size: const Size(360, 640),
          );
          expect(tester.takeException(), isNull);
          expect(button('Next'), findsOneWidget);
          expect(tester.getRect(button('Next')).bottom, lessThanOrEqualTo(640));
        });
      }
    }
  });

  group('the timeline slides in', () {
    double opacityOf(WidgetTester tester, int clipId) => tester
        .widget<FadeTransition>(
          find.descendant(
            of: find.byKey(PracticeHandoffScreen.clipKey(clipId)),
            matching: find.byType(FadeTransition),
          ),
        )
        .opacity
        .value;

    double dxOf(WidgetTester tester, int clipId) => tester
        .widget<Transform>(
          find.descendant(
            of: find.byKey(PracticeHandoffScreen.clipKey(clipId)),
            matching: find.byType(Transform),
          ),
        )
        .transform
        .getTranslation()
        .x;

    /// Pumps until the first frame that has the timeline's clips.
    Future<void> untilClips(WidgetTester tester) async {
      final first = find.byKey(
        PracticeHandoffScreen.clipKey(rig.shootingIds[0]),
      );
      for (var i = 0; i < 100 && first.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(first, findsOneWidget);
    }

    testApp('reduced motion: the 4 clips are in place at the first frame', (
      tester,
    ) async {
      await rig.setUp(tester);
      await pumpPracticePage(
        tester,
        rig,
        location: Routes.practiceSendOf(EditorPick.capcut),
        settle: false,
      );
      await untilClips(tester);
      // No time has passed since the clips appeared.
      for (final id in rig.shootingIds) {
        expect(opacityOf(tester, id), 1);
        expect(dxOf(tester, id), 0);
      }
    });

    testApp(
      'with animations: hidden and 28 dp right, then one by one, 110 ms apart '
      'after 200 ms',
      (tester) async {
        await rig.setUp(tester);
        await pumpPracticePage(
          tester,
          rig,
          location: Routes.practiceSendOf(EditorPick.capcut),
          animations: true,
          settle: false,
        );
        await untilClips(tester);
        // The first tick starts the clock.
        await tester.pump();
        final ids = rig.shootingIds;
        for (final id in ids) {
          expect(opacityOf(tester, id), 0);
          expect(dxOf(tester, id), 28);
        }
        // 250 ms: past the first clip's 200 ms, before the second's 310 ms.
        await tester.pump(const Duration(milliseconds: 250));
        expect(opacityOf(tester, ids[0]), greaterThan(0));
        expect(dxOf(tester, ids[0]), lessThan(28));
        expect(opacityOf(tester, ids[1]), 0);
        expect(opacityOf(tester, ids[3]), 0);
        // 400 ms: the second has started, the third (420 ms) has not.
        await tester.pump(const Duration(milliseconds: 150));
        expect(opacityOf(tester, ids[1]), greaterThan(0));
        expect(opacityOf(tester, ids[2]), 0);
        // All the way: 200 + 3 * 110 + 300 = 830 ms.
        await tester.pump(const Duration(milliseconds: 600));
        for (final id in ids) {
          expect(opacityOf(tester, id), 1);
          expect(dxOf(tester, id), 0);
        }
      },
    );
  });
}
