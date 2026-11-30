import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:logging/logging.dart';
import 'package:taketray/data/repositories/clips_repository.dart';
import 'package:taketray/data/repositories/reels_repository.dart';
import 'package:taketray/domain/models/clip.dart';
import 'package:taketray/domain/models/clip_fingerprint.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/domain/models/undo_record.dart';
import 'package:taketray/features/clips/widgets/clip_scrubber.dart';
import 'package:taketray/features/clips/widgets/clip_thumbnail_image.dart';
import 'package:taketray/features/reels/view_models/clip_viewer_controller.dart';
import 'package:taketray/features/reels/view_models/reel_detail_controller.dart';
import 'package:taketray/features/reels/views/clip_viewer_screen.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../../support/accessibility.dart';
import '../../../support/fake_video_player.dart';
import '../../../support/pump_screen.dart';
import '../../../support/reel_videos.dart';
import '../../../support/test_app.dart';
import '../../../support/vm_harness.dart';
import '../edit_session_support.dart' show startEditing;

String _uri(int mediaStoreId) =>
    'content://media/external_primary/video/media/$mediaStoreId';

/// A real 1x1 JPEG, as the bridge's still would be; Flutter's codec reads it.
final Uint8List _onePixel = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAABAAEDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDgqKKK8M/VD//Z',
);

/// A photo-shaped (3:4) picture in the fake player's first colours, so text
/// over it is judged as over the test videos.
Future<Uint8List> _darkPhoto() async {
  final recorder = ui.PictureRecorder();
  const size = Size(300, 400);
  Canvas(recorder).drawRect(
    Offset.zero & size,
    Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        size.bottomRight(Offset.zero),
        [const Color(0xFF3A6EA5), const Color(0xFF1B2A41)],
      ),
  );
  final image = await recorder.endRecording().toImage(300, 400);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

/// The address of `reelPhoto(n)`.
String _photoUri(int n) => 'content://media/picker/0/x/media/photo-$n';

/// [text] with no-break spaces made plain, for reading a date.
String _plain(String? text) => (text ?? '').replaceAll(RegExp('[  ]'), ' ');

void main() {
  late VmHarness h;
  late ReelsRepository reels;
  late ClipsRepository clips;
  late FakeVideoPlayerPlatform platform;

  setUp(() {
    h = reelHarness();
    reels = h.container.read(reelsRepositoryProvider);
    clips = h.container.read(clipsRepositoryProvider);
    platform = FakeVideoPlayerPlatform.install();
  });

  /// Lets the database and the media jobs answer, redraws, and lets what the
  /// redraw let go of (a player to dispose) finish.
  Future<void> settleApp(WidgetTester tester) async {
    await tester.runAsync(settle);
    await tester.pump();
    await tester.pumpAndSettle();
    await tester.runAsync(settle);
    await tester.pump();
  }

  Future<T> real<T>(WidgetTester tester, Future<T> Function() job) async =>
      (await tester.runAsync(job)) as T;

  /// A reel with clips of the given MediaStore ids; returns the clip ids.
  Future<List<int>> reelWith(
    WidgetTester tester,
    int reelId,
    List<int> videos, {
    String? zoneId,
  }) => real(
    tester,
    () => putInReel(h, reelId, [
      for (final v in videos) reelVideo(v),
    ], zoneId: zoneId),
  );

  Future<ProviderContainer> open(
    WidgetTester tester,
    int reelId,
    int clipId, {
    double textScale = 1,
    Brightness brightness = Brightness.dark,
    List<Override> overrides = const [],
    Size size = const Size(360, 800),
    double devicePixelRatio = 1,
  }) async {
    final container = await pumpScreen(
      tester,
      ClipViewerScreen(reelId: reelId, clipId: clipId),
      overrides: [...h.appOverrides, ...overrides],
      textScale: textScale,
      brightness: brightness,
      size: size,
      devicePixelRatio: devicePixelRatio,
      settle: false,
    );
    await settleApp(tester);
    return container;
  }

  String title(WidgetTester tester) =>
      tester.widget<TtPlayerHeader>(find.byType(TtPlayerHeader)).title;

  String? subtitle(WidgetTester tester) => _plain(
    tester.widget<TtPlayerHeader>(find.byType(TtPlayerHeader)).subtitle,
  );

  Finder arrow(TtArrowSide side) => find.byWidgetPredicate(
    (w) => w is TtStageArrow && w.side == side,
    description: '$side arrow',
  );

  bool enabled(WidgetTester tester, TtArrowSide side) =>
      tester.widget<TtStageArrow>(arrow(side)).onPressed != null;

  Finder iconButton(String label) => find.byWidgetPredicate(
    (w) => w is TtIconButton && w.semanticLabel == label,
    description: 'the "$label" button',
  );

  Future<Set<int>> clipIdsOf(WidgetTester tester, int reelId) async => {
    for (final c in await real(
      tester,
      () => clips.watchReelClips(reelId).first,
    ))
      c.clip.id,
  };

  group('the pager', () {
    testApp('missing clips are not in the pager', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2, 3, 4]);
      await real(tester, () => flagForTest(h, {ids[1], ids[3]}, missing: true));

      await open(tester, goa.id, ids[0]);

      expect(title(tester), '1 of 2 · Goa');
      await tester.tap(arrow(TtArrowSide.next));
      await settleApp(tester);
      // The clip after the first is the third: the missing one was skipped.
      expect(title(tester), '2 of 2 · Goa');
      expect(platform.uris, [_uri(1), _uri(3)]);
    });

    testApp('opens on the tapped clip', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2, 3]);

      await open(tester, goa.id, ids[1]);

      expect(title(tester), '2 of 3 · Goa');
      expect(platform.uris, [_uri(2)]);
    });

    testApp('a missing clip is not opened: back to the reel, nothing plays', (
      tester,
    ) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      await real(tester, () => flagForTest(h, {ids[0]}, missing: true));

      await open(tester, goa.id, ids[0]);

      expect(find.text(reelRouteMarker(goa.id)), findsOneWidget);
      expect(platform.players, isEmpty);
    });

    testApp('a clip that is not in the reel is not opened', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final london = await real(tester, () => reels.create('London'));
      await reelWith(tester, goa.id, [1]);
      final other = await reelWith(tester, london.id, [2]);

      await open(tester, goa.id, other.single);

      expect(find.text(reelRouteMarker(goa.id)), findsOneWidget);
      expect(platform.players, isEmpty);
    });

    testApp('swipe and arrows move; arrows disabled at the ends', (
      tester,
    ) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2, 3]);
      await open(tester, goa.id, ids[0]);

      expect(enabled(tester, TtArrowSide.previous), isFalse);
      expect(enabled(tester, TtArrowSide.next), isTrue);

      // Swipe left: the next clip.
      await tester.fling(find.byType(PageView), const Offset(-200, 0), 2000);
      await settleApp(tester);
      expect(title(tester), '2 of 3 · Goa');
      expect(enabled(tester, TtArrowSide.previous), isTrue);
      expect(enabled(tester, TtArrowSide.next), isTrue);

      await tester.tap(arrow(TtArrowSide.next));
      await settleApp(tester);
      expect(title(tester), '3 of 3 · Goa');
      expect(enabled(tester, TtArrowSide.next), isFalse);
      expect(enabled(tester, TtArrowSide.previous), isTrue);

      // Swipe on past the end: it stays.
      await tester.fling(find.byType(PageView), const Offset(-200, 0), 2000);
      await settleApp(tester);
      expect(title(tester), '3 of 3 · Goa');

      // Swipe right, and the previous arrow, go back.
      await tester.fling(find.byType(PageView), const Offset(200, 0), 2000);
      await settleApp(tester);
      expect(title(tester), '2 of 3 · Goa');
      await tester.tap(arrow(TtArrowSide.previous));
      await settleApp(tester);
      expect(title(tester), '1 of 3 · Goa');
      expect(platform.uris, [_uri(1), _uri(2), _uri(3), _uri(2), _uri(1)]);
    });

    testApp('a swipe keeps the outgoing page until it settles', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2, 3]);
      await open(tester, goa.id, ids[0]);
      expect(find.byKey(const ValueKey('fake-video-1')), findsOneWidget);

      // Past the middle of the first page: the pager has changed its page
      // (the header already says 2 of 3) while the finger is still down.
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PageView)),
      );
      await gesture.moveBy(const Offset(-40, 0));
      await gesture.moveBy(const Offset(-200, 0));
      await tester.runAsync(settle);
      await tester.pump();
      await tester.runAsync(settle);
      await tester.pump();
      expect(title(tester), '2 of 3 · Goa');

      // Both pages show their video: the outgoing one is not black.
      expect(find.byKey(const ValueKey('fake-video-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('fake-video-2')), findsOneWidget);
      expect(platform.player(1).disposed, isFalse);

      await gesture.up();
      await settleApp(tester);

      // Settled: one page, one player.
      expect(find.byKey(const ValueKey('fake-video-1')), findsNothing);
      expect(find.byKey(const ValueKey('fake-video-2')), findsOneWidget);
      expect(platform.live.map((p) => p.id), [2]);
      expect(platform.calls, contains('dispose:1'));

      // The page that went out is not kept for later: a small drag back,
      // short of the middle, shows the first page black and starts no
      // player for it.
      final back = await tester.startGesture(
        tester.getCenter(find.byType(PageView)),
      );
      await back.moveBy(const Offset(40, 0));
      await back.moveBy(const Offset(40, 0));
      await tester.runAsync(settle);
      await tester.pump();
      expect(find.byKey(const ValueKey('fake-video-1')), findsNothing);
      expect(platform.players, hasLength(2));
      await back.up();
      await settleApp(tester);
      expect(title(tester), '2 of 3 · Goa');
    });

    testApp('a swipe pauses the outgoing video at once: two never sound '
        'together', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      await open(tester, goa.id, ids[0]);
      expect(platform.player(1).playing, isTrue);

      // Past the middle, the finger still down: the page has changed and the
      // next video plays, while the outgoing one is still on the screen.
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PageView)),
      );
      await gesture.moveBy(const Offset(-40, 0));
      await gesture.moveBy(const Offset(-200, 0));
      await tester.runAsync(settle);
      await tester.pump();
      await tester.runAsync(settle);
      await tester.pump();
      expect(title(tester), '2 of 2 · Goa');
      expect(find.byKey(const ValueKey('fake-video-1')), findsOneWidget);
      expect(platform.player(1).disposed, isFalse);

      // Only the incoming one is playing; the outgoing one keeps its frame,
      // paused.
      expect(platform.player(2).playing, isTrue);
      expect(platform.player(1).playing, isFalse);
      expect(platform.calls, contains('pause:1'));

      await gesture.up();
      await settleApp(tester);
      expect(platform.live.map((p) => p.id), [2]);
      expect(platform.player(2).playing, isTrue);
    });

    testApp('a swipe that returns to the first page leaves one player', (
      tester,
    ) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      await open(tester, goa.id, ids[0]);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PageView)),
      );
      await gesture.moveBy(const Offset(-40, 0));
      await gesture.moveBy(const Offset(-200, 0));
      await tester.runAsync(settle);
      await tester.pump();
      await gesture.moveBy(const Offset(200, 0));
      await tester.pump();
      await gesture.up();
      await settleApp(tester);

      expect(title(tester), '1 of 2 · Goa');
      expect(platform.live, hasLength(1));
      expect(find.byKey(const ValueKey('fake-video-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('fake-video-2')), findsNothing);
      // Paused when the swipe passed the middle, and playing again now that
      // its page is back.
      expect(platform.calls, contains('pause:1'));
      expect(platform.live.single.id, 1);
      expect(platform.live.single.playing, isTrue);
    });

    testApp('a disabled arrow does nothing', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      await open(tester, goa.id, ids[0]);

      await tester.tap(arrow(TtArrowSide.previous), warnIfMissed: false);
      await settleApp(tester);

      expect(title(tester), '1 of 2 · Goa');
    });
  });

  group('the header', () {
    testApp('header shows London time only when the zone differs', (
      tester,
    ) async {
      h.bridge.currentZone = 'Asia/Kolkata';
      final goa = await real(tester, () => reels.create('Goa'));
      // 12:00 UTC on 1 July: 13:00 in London (summer time), 17:30 in India.
      final abroad = await real(
        tester,
        () => putInReel(h, goa.id, [
          reelVideo(1, shot: DateTime.utc(2026, 7, 1, 12)),
        ], zoneId: 'Europe/London'),
      );
      final home = await real(
        tester,
        () => putInReel(h, goa.id, [
          reelVideo(2, shot: DateTime.utc(2026, 7, 2, 12)),
        ], zoneId: 'Asia/Kolkata'),
      );
      final unknownZone = await real(
        tester,
        () => putInReel(h, goa.id, [
          reelVideo(3, shot: DateTime.utc(2026, 7, 3, 12)),
        ]),
      );
      await open(tester, goa.id, abroad.single);

      expect(subtitle(tester), 'Wed, Jul 1 · 1:00 PM · London time');

      await tester.tap(arrow(TtArrowSide.next));
      await settleApp(tester);
      // The phone's own zone: no city.
      expect(home, isNotEmpty);
      expect(subtitle(tester), 'Thu, Jul 2 · 5:30 PM');

      await tester.tap(arrow(TtArrowSide.next));
      await settleApp(tester);
      // No zone known: the phone's, so no city either.
      expect(unknownZone, isNotEmpty);
      expect(subtitle(tester), 'Fri, Jul 3 · 5:30 PM');
    });

    testApp("the time is the one where the clip was shot, not the phone's", (
      tester,
    ) async {
      h.bridge.currentZone = 'Asia/Kolkata';
      final goa = await real(tester, () => reels.create('Goa'));
      // 23:30 UTC on 1 July is 00:30 on the 2nd in London.
      final ids = await real(
        tester,
        () => putInReel(h, goa.id, [
          reelVideo(1, shot: DateTime.utc(2026, 7, 1, 23, 30)),
        ], zoneId: 'Europe/London'),
      );

      await open(tester, goa.id, ids.single);

      expect(subtitle(tester), 'Thu, Jul 2 · 12:30 AM · London time');
    });

    testApp("the phone's 24-hour setting is followed", (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await real(
        tester,
        () => putInReel(h, goa.id, [
          reelVideo(1, shot: DateTime.utc(2026, 7, 1, 15, 5)),
        ]),
      );
      await pumpScreen(
        tester,
        ClipViewerScreen(reelId: goa.id, clipId: ids.single),
        overrides: h.appOverrides,
        brightness: Brightness.dark,
        use24Hour: true,
        settle: false,
      );
      await settleApp(tester);

      expect(subtitle(tester), 'Wed, Jul 1 · 15:05');
    });

    testApp('the time waits for the zone answer, and is never the wrong one', (
      tester,
    ) async {
      h.bridge.currentZone = 'Asia/Kolkata';
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await real(
        tester,
        () => putInReel(h, goa.id, [
          reelVideo(1, shot: DateTime.utc(2026, 7, 1, 12)),
        ], zoneId: 'Europe/London'),
      );
      final gate = h.bridge.gate('zoneOffsetsMs');

      await open(tester, goa.id, ids.single);
      expect(title(tester), '1 of 1 · Goa');
      expect(subtitle(tester), '');

      gate.complete();
      await settleApp(tester);
      expect(subtitle(tester), 'Wed, Jul 1 · 1:00 PM · London time');
    });

    testApp("the phone's time shows when the clip times fail (not while "
        'they load)', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final shot = DateTime.utc(2026, 7, 1, 12);
      final ids = await real(
        tester,
        () => putInReel(h, goa.id, [reelVideo(1, shot: shot)]),
      );
      await open(
        tester,
        goa.id,
        ids.single,
        overrides: [
          reelClipTimesProvider(
            goa.id,
          ).overrideWith((ref) async => throw StateError('the service failed')),
        ],
      );

      // The phone's own zone, as the tiles show it in this case (D-87).
      final local = shot.toLocal();
      expect(
        subtitle(tester),
        '${_plain(DateFormat.MMMEd('en_US').format(local))} · '
        '${_plain(DateFormat.jm('en_US').format(local))}',
      );
      // No city: the phone's own time is not "somewhere else".
      expect(subtitle(tester), isNot(contains('time')));
    });

    testApp('in-reels chips', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final london = await real(tester, () => reels.create('London'));
      await real(tester, () => reels.create('Paris'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      await real(tester, () => clips.addClipsToReel(london.id, {ids[0]}));

      await open(tester, goa.id, ids[0]);

      List<String> chips() => [
        for (final t in tester.widgetList<TtReelTag>(find.byType(TtReelTag)))
          t.name,
      ];
      expect(find.text('In'), findsOneWidget);
      expect(chips(), ['Goa', 'London']);

      // The next clip is in Goa only.
      await tester.tap(arrow(TtArrowSide.next));
      await settleApp(tester);
      expect(chips(), ['Goa']);
    });

    testApp("the In row stays while the next clip's reels load", (
      tester,
    ) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final london = await real(tester, () => reels.create('London'));
      final paris = await real(tester, () => reels.create('Paris'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      await real(tester, () => clips.addClipsToReel(london.id, {ids[0]}));
      await real(tester, () => clips.addClipsToReel(paris.id, {ids[1]}));
      await open(tester, goa.id, ids[0]);

      List<String> chips() => [
        for (final t in tester.widgetList<TtReelTag>(find.byType(TtReelTag)))
          t.name,
      ];
      expect(chips(), ['Goa', 'London']);

      await tester.tap(arrow(TtArrowSide.next));
      // Frame by frame, with real time between them for the database: the
      // row is never absent.
      for (var frame = 0; frame < 8; frame++) {
        await tester.pump();
        expect(find.byType(TtReelTagRow), findsOneWidget, reason: '$frame');
        expect(find.text('In'), findsOneWidget, reason: '$frame');
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
      }
      await settleApp(tester);
      expect(chips(), ['Goa', 'Paris']);
    });

    testApp('mute toggle label', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      await open(tester, goa.id, ids[0]);

      expect(iconButton('Mute'), findsOneWidget);
      expect(iconButton('Unmute'), findsNothing);
      expect(platform.player(1).volume, 1);

      await tester.tap(iconButton('Mute'));
      await settleApp(tester);
      expect(iconButton('Unmute'), findsOneWidget);
      expect(iconButton('Mute'), findsNothing);
      expect(platform.player(1).volume, 0);

      // The next clip is muted too: the switch is kept for the session.
      await tester.tap(arrow(TtArrowSide.next));
      await settleApp(tester);
      expect(iconButton('Unmute'), findsOneWidget);
      expect(platform.player(2).volume, 0);

      await tester.tap(iconButton('Unmute'));
      await settleApp(tester);
      expect(iconButton('Mute'), findsOneWidget);
      expect(platform.player(2).volume, 1);
    });
  });

  group('playing', () {
    testApp('a tap plays and pauses', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1]);
      await open(tester, goa.id, ids.single);
      expect(platform.player(1).playing, isTrue);

      await tester.tap(find.byKey(const ValueKey('fake-video-1')));
      await settleApp(tester);
      expect(platform.player(1).playing, isFalse);
      // The play mark shows while it is paused.
      expect(find.byIcon(Symbols.play_arrow_rounded), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('fake-video-1')));
      await settleApp(tester);
      expect(platform.player(1).playing, isTrue);
      expect(find.byIcon(Symbols.play_arrow_rounded), findsNothing);
    });

    testApp('the scrubber seeks', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1]);
      await open(tester, goa.id, ids.single);
      expect(find.text('0:10'), findsOneWidget);

      final track = tester.getRect(
        find.byKey(const ValueKey('tt-scrub-track')),
      );
      await tester.tapAt(Offset(track.left + track.width / 2, track.center.dy));
      await settleApp(tester);

      expect(platform.player(1).seeks, [const Duration(seconds: 5)]);
    });

    testApp('the scrubber says position of length and steps by 5 percent', (
      tester,
    ) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1]);
      await open(tester, goa.id, ids.single);
      final semantics = tester.ensureSemantics();

      final data = tester
          .getSemantics(find.byType(TtScrubBar))
          .getSemanticsData();
      expect(data.label, 'Playback position');
      expect(data.value, '0:00 of 0:10');
      // 5 % of 10 s is half a second, written the way the time is (nearest
      // whole second): a step back from the start stays at 0:00.
      expect(data.increasedValue, '0:01 of 0:10');
      expect(data.decreasedValue, '0:00 of 0:10');

      tester.semantics.increase(
        find.semantics.byAction(SemanticsAction.increase),
      );
      await settleApp(tester);
      expect(platform.player(1).seeks, [const Duration(milliseconds: 500)]);
      semantics.dispose();
    });

    testApp('pauses on app pause', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1]);
      await open(tester, goa.id, ids.single);
      expect(platform.player(1).playing, isTrue);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.runAsync(settle);
      expect(platform.player(1).playing, isFalse);

      // Back in the app it does not start again by itself; the play mark
      // shows (no frames are drawn while the app is in the background).
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settleApp(tester);
      expect(platform.player(1).playing, isFalse);
      expect(find.byIcon(Symbols.play_arrow_rounded), findsOneWidget);
    });

    testApp('one controller alive; disposed on page change and on pop', (
      tester,
    ) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2, 3]);
      await open(tester, goa.id, ids[0]);
      expect(platform.live.map((p) => p.id), [1]);

      await tester.tap(arrow(TtArrowSide.next));
      await settleApp(tester);
      expect(platform.live.map((p) => p.id), [2]);
      expect(platform.calls, contains('dispose:1'));

      await tester.fling(find.byType(PageView), const Offset(-200, 0), 2000);
      await settleApp(tester);
      expect(platform.live.map((p) => p.id), [3]);

      // Pop: Back leaves the viewer, and the player goes with it.
      await tester.tap(iconButton('Back'));
      await settleApp(tester);
      expect(find.text(reelRouteMarker(goa.id)), findsOneWidget);
      expect(platform.live, isEmpty);
      expect(platform.calls, contains('dispose:3'));
    });

    testApp('a picked clip plays its picker address', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      const picked = 'content://media/picker/0/photopicker/media/1000000033';
      final ids = await real(
        tester,
        () => h.media.clips.addNewClipsToReel(goa.id, [
          NewClip.picker(
            pickerUri: picked,
            fingerprint: ClipFingerprint(
              sizeBytes: 1234,
              durationMs: 5000,
              dateTakenUtc: DateTime.utc(2026, 10, 28, 9),
              displayName: 'picked.mp4',
            ),
            width: 1080,
            height: 1920,
            mimeType: 'video/mp4',
          ),
        ]),
      );

      await open(tester, goa.id, ids.single);

      expect(platform.uris, [picked]);
    });
  });

  group("can't play", () {
    testApp("player error shows the can't-play state and Remove from reel", (
      tester,
    ) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      platform.failUris.add(_uri(1));

      await open(tester, goa.id, ids[0]);

      expect(find.text("This video can't be played"), findsOneWidget);
      expect(
        find.text(
          "It may be damaged, or in a format your phone doesn't support. "
          'The file is still in your gallery.',
        ),
        findsOneWidget,
      );
      expect(find.widgetWithText(TtButton, 'Remove from reel'), findsOneWidget);
      expect(
        tester
            .widget<TtButton>(find.widgetWithText(TtButton, 'Remove from reel'))
            .kind,
        TtButtonKind.tonal,
      );
      // The other clip was not played in its place.
      expect(platform.uris, [_uri(1)]);
      expect(find.byKey(const ValueKey('fake-video-2')), findsNothing);
    });

    testApp('an error in the middle of playing shows it too', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1]);
      await open(tester, goa.id, ids.single);
      expect(find.text("This video can't be played"), findsNothing);

      platform.failPlayer(1);
      await settleApp(tester);

      expect(find.text("This video can't be played"), findsOneWidget);
    });

    testApp('a clip with no usable address is never played', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await real(
        tester,
        () => h.media.clips.addNewClipsToReel(goa.id, [
          NewClip.picker(
            pickerUri: 'content://[bad',
            fingerprint: ClipFingerprint(
              sizeBytes: 1,
              durationMs: 1000,
              dateTakenUtc: DateTime.utc(2026, 10, 28, 9),
              displayName: 'x.mp4',
            ),
            width: 1,
            height: 1,
            mimeType: 'video/mp4',
          ),
        ]),
      );

      await open(tester, goa.id, ids.single);

      expect(find.text("This video can't be played"), findsOneWidget);
      expect(platform.players, isEmpty);
    });

    testApp('Remove from reel removes with Undo and leaves to the next', (
      tester,
    ) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      platform.failUris.add(_uri(1));
      await open(tester, goa.id, ids[0]);

      await tester.tap(find.text('Remove from reel'));
      await settleApp(tester);

      expect(
        find.text('Removed from Goa. The video is still in your gallery.'),
        findsOneWidget,
      );
      expect(await clipIdsOf(tester, goa.id), {ids[1]});
      // On to the next clip, which plays.
      expect(title(tester), '1 of 1 · Goa');
      expect(find.text("This video can't be played"), findsNothing);
      expect(platform.uris.last, _uri(2));

      await tester.tap(find.text('Undo'));
      await settleApp(tester);
      expect(await clipIdsOf(tester, goa.id), ids.toSet());
    });
  });

  group('a photo page (D-201)', () {
    /// A reel of a video, a photo and a video, in that shooting order;
    /// returns the reel's id and the three clip ids.
    Future<(int, List<int>)> mixedReel(WidgetTester tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final videos = await reelWith(tester, goa.id, [1, 3]);
      final [photo] = await real(
        tester,
        () => putPhotosInReel(h, goa.id, [reelPhoto(2)]),
      );
      return (goa.id, [videos[0], photo, videos[1]]);
    }

    Finder still() => find.byWidgetPredicate(
      (w) => w is Image && w.image is MemoryImage,
      description: 'the still',
    );

    Finder thumbnailOf(int clipId) => find.byWidgetPredicate(
      (w) =>
          w is Image &&
          w.image is ClipThumbnailImage &&
          (w.image as ClipThumbnailImage).clip.id == clipId,
      description: 'the thumbnail of clip $clipId',
    );

    List<String> actionLabels(WidgetTester tester) => [
      for (final a
          in tester
              .widget<TtViewerActions>(find.byType(TtViewerActions))
              .actions)
        a.label,
    ];

    Future<void> pick(WidgetTester tester, String reel, String confirm) async {
      await tester.tap(find.text(reel));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TtButton, confirm));
      await settleApp(tester);
    }

    testApp('Share on a photo page shares the photo alone, so the share '
        'is image/* (D-206)', (tester) async {
      h.editors.allow({'shareWithChooser'});
      final (reelId, ids) = await mixedReel(tester);
      h.bridge.stills[_photoUri(2)] = _onePixel;
      await open(tester, reelId, ids[1]);

      await tester.tap(find.text('Share'));
      await settleApp(tester);

      final (clipsShared, _) = h.editors.chooserShares.single;
      expect(clipsShared.single.isPhoto, isTrue);
      expect(clipsShared.single.pickerUri, _photoUri(2));
      expect(clipsShared.single.mediaStoreId, isNull);
      expect(h.editors.sent, isEmpty);
    });

    testApp('Share on a photo page: the chooser says "Share 1 photo" '
        '(R13-16)', (tester) async {
      h.editors.allow({'shareWithChooser'});
      final (reelId, ids) = await mixedReel(tester);
      h.bridge.stills[_photoUri(2)] = _onePixel;
      await open(tester, reelId, ids[1]);

      await tester.tap(find.text('Share'));
      await settleApp(tester);

      expect(h.editors.chooserShares.single.$2, 'Share 1 photo');
    });

    testApp('a photo page: the still fitted whole, read "Photo 2 of 3", no '
        'play, no mute, no scrubber', (tester) async {
      final (reelId, ids) = await mixedReel(tester);
      h.bridge.stills[_photoUri(2)] = _onePixel;

      await open(tester, reelId, ids[1]);

      expect(title(tester), '2 of 3 · Goa');
      final image = tester.widget<Image>(still());
      expect((image.image as MemoryImage).bytes, same(_onePixel));
      expect(image.fit, BoxFit.contain);
      // The whole page is its frame: contain fits the picture whole in it.
      expect(tester.getSize(still()), tester.getSize(find.byType(PageView)));
      // Nothing plays: no player, no play mark, no mute, no scrubber.
      expect(platform.players, isEmpty);
      expect(find.byIcon(Symbols.play_arrow_rounded), findsNothing);
      expect(iconButton('Mute'), findsNothing);
      expect(iconButton('Unmute'), findsNothing);
      expect(find.byType(ClipScrubber), findsNothing);
      expect(find.byType(TtScrubBar), findsNothing);
      // The rest is as for a video.
      expect(iconButton('Back'), findsOneWidget);
      expect(actionLabels(tester), ['Add to reel', 'Move', 'Remove', 'Share']);
      expect(find.byType(TtStageArrow), findsNWidgets(2));

      final semantics = tester.ensureSemantics();
      final data = tester
          .getSemantics(find.bySemanticsLabel('Photo 2 of 3'))
          .getSemanticsData();
      expect(data.label, 'Photo 2 of 3');
      expect(data.flagsCollection.isImage, isTrue);
      expect(data.flagsCollection.isButton, isFalse);
      expect(data.hasAction(SemanticsAction.tap), isFalse);
      expect(data.value, isEmpty);
      expect(data.hint, isEmpty);
      expect(find.bySemanticsLabel('Clip 2 of 3'), findsNothing);
      semantics.dispose();

      // A tap does nothing.
      await tester.tap(still());
      await settleApp(tester);
      expect(platform.players, isEmpty);
      expect(find.byIcon(Symbols.play_arrow_rounded), findsNothing);
      expect(title(tester), '2 of 3 · Goa');
      expect(tester.takeException(), isNull);
    });

    testApp('while the still decodes the thumbnail shows', (tester) async {
      final (reelId, ids) = await mixedReel(tester);
      h.bridge.stills[_photoUri(2)] = _onePixel;
      final gate = h.bridge.gate('photoStill');

      await open(tester, reelId, ids[1]);

      final thumbnail = tester.widget<Image>(thumbnailOf(ids[1]));
      expect(thumbnail.fit, BoxFit.contain);
      // Asked at the screen's shorter side, as the brief says.
      expect((thumbnail.image as ClipThumbnailImage).logicalSize, 360);
      expect(
        tester.getSize(thumbnailOf(ids[1])),
        tester.getSize(find.byType(PageView)),
      );
      expect(still(), findsNothing);
      expect(find.text("This photo can't be shown"), findsNothing);
      final semantics = tester.ensureSemantics();
      expect(find.bySemanticsLabel('Photo 2 of 3'), findsOneWidget);
      semantics.dispose();

      // The bytes are here, but Flutter has not drawn them yet (its decoder
      // runs outside the fake clock): the thumbnail stays, never black.
      gate.complete();
      await tester.pump();
      await tester.pump();
      expect(still(), findsOneWidget);
      expect(thumbnailOf(ids[1]), findsOneWidget);
      expect(
        find.descendant(of: still(), matching: thumbnailOf(ids[1])),
        findsOneWidget,
      );
      // The thumbnail's own failure (this photo has none) is not the
      // still's: the page does not say it can't be shown.
      expect(find.text("This photo can't be shown"), findsNothing);

      await settleApp(tester);
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await settleApp(tester);

      expect(still(), findsOneWidget);
      expect(thumbnailOf(ids[1]), findsNothing);
      expect(platform.players, isEmpty);
    });

    testApp("a still that cannot be read: \"This photo can't be shown\" and "
        'Remove from reel', (tester) async {
      final (reelId, ids) = await mixedReel(tester);
      // No still for the photo: the bridge answers null.

      await open(tester, reelId, ids[1]);

      expect(find.text("This photo can't be shown"), findsOneWidget);
      expect(
        find.text('It may have been moved, deleted or damaged.'),
        findsOneWidget,
      );
      expect(find.byIcon(Symbols.error_rounded), findsOneWidget);
      expect(find.text("This video can't be played"), findsNothing);
      expect(
        tester
            .widget<TtButton>(find.widgetWithText(TtButton, 'Remove from reel'))
            .kind,
        TtButtonKind.tonal,
      );
      expect(still(), findsNothing);
      expect(platform.players, isEmpty);

      await tester.tap(find.text('Remove from reel'));
      await settleApp(tester);

      expect(
        find.text('Removed from Goa. The photo is still in your gallery.'),
        findsOneWidget,
      );
      expect(await clipIdsOf(tester, reelId), {ids[0], ids[2]});
      // On to the clip that takes its place, a video, which plays.
      expect(title(tester), '2 of 2 · Goa');
      expect(platform.uris, [_uri(3)]);
    });

    testApp("a still that throws: the same can't-show state", (tester) async {
      final (reelId, ids) = await mixedReel(tester);
      h.bridge.stills[_photoUri(2)] = _onePixel;
      h.bridge.failNext('photoStill');
      final records = <LogRecord>[];
      final sub = Logger.root.onRecord.listen(records.add);
      addTearDown(sub.cancel);

      await open(tester, reelId, ids[1]);

      expect(tester.takeException(), isNull);
      expect(find.text("This photo can't be shown"), findsOneWidget);
      expect(
        find.text('It may have been moved, deleted or damaged.'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TtButton, 'Remove from reel'), findsOneWidget);
      expect(still(), findsNothing);
      // Asked once: a failure is not tried again by itself.
      expect(h.bridge.stillRequests, hasLength(1));
      // The log has the type, never the address (D-10).
      final lines = [for (final r in records) '${r.message} ${r.error ?? ''}'];
      expect(lines.any((l) => l.contains('PlatformException')), isTrue);
      expect(lines.where((l) => l.contains('photo-2')), isEmpty);
      expect(lines.where((l) => l.contains('content://')), isEmpty);
    });

    testApp('video → photo → video: pause, no player for the photo, play '
        'again', (tester) async {
      final (reelId, ids) = await mixedReel(tester);
      h.bridge.stills[_photoUri(2)] = _onePixel;
      await open(tester, reelId, ids[0]);
      expect(platform.player(1).playing, isTrue);

      // Past the middle, the finger still down: the video is paused at once
      // and keeps its frame; the photo's page is up.
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PageView)),
      );
      await gesture.moveBy(const Offset(-40, 0));
      await gesture.moveBy(const Offset(-200, 0));
      await tester.runAsync(settle);
      await tester.pump();
      expect(title(tester), '2 of 3 · Goa');
      expect(platform.player(1).playing, isFalse);
      expect(find.byKey(const ValueKey('fake-video-1')), findsOneWidget);
      await gesture.up();
      await settleApp(tester);

      // Settled on the photo: no player at all.
      expect(platform.live, isEmpty);
      expect(platform.calls, containsAllInOrder(['pause:1', 'dispose:1']));
      expect(still(), findsOneWidget);
      expect(iconButton('Mute'), findsNothing);

      // On to the next video: it plays, with its mute and scrubber.
      await tester.tap(arrow(TtArrowSide.next));
      await settleApp(tester);
      expect(title(tester), '3 of 3 · Goa');
      expect(platform.live.map((p) => p.id), [2]);
      expect(platform.player(2).playing, isTrue);
      expect(iconButton('Mute'), findsOneWidget);
      expect(find.byType(TtScrubBar), findsOneWidget);

      // And back through the photo to the first video, which plays again.
      await tester.fling(find.byType(PageView), const Offset(200, 0), 2000);
      await settleApp(tester);
      expect(title(tester), '2 of 3 · Goa');
      expect(platform.live, isEmpty);
      expect(platform.calls, containsAllInOrder(['pause:2', 'dispose:2']));
      await tester.tap(arrow(TtArrowSide.previous));
      await settleApp(tester);
      expect(title(tester), '1 of 3 · Goa');
      expect(platform.live.map((p) => p.id), [3]);
      expect(platform.player(3).playing, isTrue);

      // The player factory never saw the photo's address.
      expect(platform.uris, [_uri(1), _uri(3), _uri(1)]);
      expect(platform.peakLive, 1);
    });

    for (final (size, ratio, wanted) in [
      (const Size(400, 800), 3.0, 2400),
      (const Size(800, 400), 3.0, 2400),
      (const Size(411, 914.5), 2.625, 2401),
    ]) {
      testApp("the still is asked at the screen's longest side in pixels "
          '(${size.width}x${size.height} at $ratio)', (tester) async {
        final (reelId, ids) = await mixedReel(tester);
        h.bridge.stills[_photoUri(2)] = _onePixel;

        await open(tester, reelId, ids[1], size: size, devicePixelRatio: ratio);

        expect(h.bridge.stillRequests, [(_photoUri(2), wanted)]);
      });
    }

    testApp('leaving a photo page lets go of its still and its picture', (
      tester,
    ) async {
      final (reelId, ids) = await mixedReel(tester);
      // Bytes of this test only, so the image cache knows them from nowhere
      // else.
      final bytes = Uint8List.fromList(_onePixel);
      h.bridge.stills[_photoUri(2)] = bytes;
      final cache = PaintingBinding.instance.imageCache..clear();
      addTearDown(cache.clear);

      final container = await open(tester, reelId, ids[1]);
      expect(container.exists(photoStillProvider(_photoUri(2), 800)), isTrue);
      expect(cache.containsKey(MemoryImage(bytes)), isTrue);

      await tester.tap(arrow(TtArrowSide.next));
      await settleApp(tester);

      expect(title(tester), '3 of 3 · Goa');
      expect(container.exists(photoStillProvider(_photoUri(2), 800)), isFalse);
      expect(cache.containsKey(MemoryImage(bytes)), isFalse);
    });

    testApp('Remove, Move and Add to work on a photo page, and Move goes to '
        'the next clip', (tester) async {
      final (reelId, ids) = await mixedReel(tester);
      final london = await real(tester, () => reels.create('London'));
      final paris = await real(tester, () => reels.create('Paris'));
      h.bridge.stills[_photoUri(2)] = _onePixel;
      await open(tester, reelId, ids[1]);

      // Add to reel: the photo is in London too, and the viewer stays.
      await tester.tap(find.text('Add to reel'));
      await settleApp(tester);
      await pick(tester, 'London', 'Add to 1 reel');
      expect(find.text('Added to London'), findsOneWidget);
      expect(await clipIdsOf(tester, london.id), {ids[1]});
      expect(title(tester), '2 of 3 · Goa');
      expect(
        [
          for (final t in tester.widgetList<TtReelTag>(find.byType(TtReelTag)))
            t.name,
        ],
        ['Goa', 'London'],
      );

      // Remove: the photo words, on to the next clip; Undo brings it back.
      await tester.tap(find.text('Remove'));
      await settleApp(tester);
      expect(
        find.text('Removed from Goa. The photo is still in your gallery.'),
        findsOneWidget,
      );
      expect(await clipIdsOf(tester, reelId), {ids[0], ids[2]});
      expect(title(tester), '2 of 2 · Goa');
      await tester.tap(find.text('Undo'));
      await settleApp(tester);
      expect(await clipIdsOf(tester, reelId), ids.toSet());
      await tester.tap(arrow(TtArrowSide.previous));
      await settleApp(tester);
      expect(title(tester), '2 of 3 · Goa');
      expect(still(), findsOneWidget);

      // Move: out of Goa into Paris, and on to the next clip, which plays.
      await tester.tap(find.text('Move'));
      await settleApp(tester);
      await pick(tester, 'Paris', 'Move');
      expect(find.text('Moved to Paris'), findsOneWidget);
      expect(await clipIdsOf(tester, reelId), {ids[0], ids[2]});
      expect(await clipIdsOf(tester, paris.id), {ids[1]});
      expect(title(tester), '2 of 2 · Goa');
      expect(platform.uris.last, _uri(3));
      expect(platform.uris.where((u) => u!.contains('photo')), isEmpty);
    });

    for (final brightness in Brightness.values) {
      testApp("2x text: a photo page's bottom controls scroll, nothing "
          'overflows, ${brightness.name}', (tester) async {
        final goa = await real(
          tester,
          () => reels.create('Summer road trip with the whole family'),
        );
        final [photo] = await real(
          tester,
          () => putPhotosInReel(h, goa.id, [reelPhoto(2)]),
        );
        for (final name in [
          'London food adventures with a long name',
          'Paris',
          'Goa beaches',
          'Everything else I shot this year',
        ]) {
          final other = await real(tester, () => reels.create(name));
          await real(tester, () => clips.addClipsToReel(other.id, {photo}));
        }
        h.bridge.stills[_photoUri(2)] = await real(tester, _darkPhoto);

        await open(tester, goa.id, photo, textScale: 2, brightness: brightness);

        expect(tester.takeException(), isNull);
        expect(still(), findsOneWidget);
        for (final label in ['Add to reel', 'Move', 'Remove', 'Share']) {
          expect(find.text(label), findsOneWidget);
        }
        // The bottom scrolls, and stays inside the screen.
        final scroll = find.ancestor(
          of: find.byType(TtViewerActions),
          matching: find.byType(SingleChildScrollView),
        );
        expect(scroll, findsOneWidget);
        expect(tester.getRect(scroll).bottom, lessThanOrEqualTo(800));
        expect(
          tester.getSize(scroll).height,
          lessThanOrEqualTo(800 * 0.6 + 0.01),
        );
        await expectTtAccessible(tester);
      });

      testApp("2x text: a photo that can't be shown, ${brightness.name}", (
        tester,
      ) async {
        final goa = await real(tester, () => reels.create('Goa'));
        final [photo] = await real(
          tester,
          () => putPhotosInReel(h, goa.id, [reelPhoto(2)]),
        );

        await open(tester, goa.id, photo, textScale: 2, brightness: brightness);

        expect(tester.takeException(), isNull);
        expect(find.text("This photo can't be shown"), findsOneWidget);
        expect(find.text('Remove from reel'), findsOneWidget);
        await expectTtAccessible(tester);
      });
    }
  });

  group('remove', () {
    testApp('remove leaves to the next clip, then the previous, then closes', (
      tester,
    ) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2, 3]);
      await open(tester, goa.id, ids[1]);

      // The middle clip: on to the one after it.
      await tester.tap(find.text('Remove'));
      await settleApp(tester);
      expect(
        find.text('Removed from Goa. The video is still in your gallery.'),
        findsOneWidget,
      );
      expect(title(tester), '2 of 2 · Goa');
      expect(platform.uris.last, _uri(3));
      expect(await clipIdsOf(tester, goa.id), {ids[0], ids[2]});

      // The last clip: back to the one before it.
      await tester.tap(find.text('Remove'));
      await settleApp(tester);
      expect(title(tester), '1 of 1 · Goa');
      expect(platform.uris.last, _uri(1));

      // The only clip: the viewer closes.
      await tester.tap(find.text('Remove'));
      await settleApp(tester);
      expect(find.byType(ClipViewerScreen), findsNothing);
      expect(find.text(reelRouteMarker(goa.id)), findsOneWidget);
      expect(await clipIdsOf(tester, goa.id), isEmpty);
      expect(platform.live, isEmpty);
    });

    testApp('Undo after the viewer closed restores the clip', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1]);
      await open(tester, goa.id, ids.single);

      await tester.tap(find.text('Remove'));
      await settleApp(tester);
      expect(find.text(reelRouteMarker(goa.id)), findsOneWidget);
      expect(await clipIdsOf(tester, goa.id), isEmpty);

      await tester.tap(find.text('Undo'));
      await settleApp(tester);

      // The same clip, with its id, is back (the orphan sweep had deleted it).
      expect(await clipIdsOf(tester, goa.id), ids.toSet());
    });

    testApp('Remove twice removes once', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      await open(tester, goa.id, ids[0]);

      await tester.tap(find.text('Remove'));
      await tester.tap(find.text('Remove'), warnIfMissed: false);
      await settleApp(tester);

      expect(await clipIdsOf(tester, goa.id), {ids[1]});
    });

    testApp('Remove on a photo: "Removed from Goa. The photo is still in '
        'your gallery." (D-200, R13-5)', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final videos = await reelWith(tester, goa.id, [1]);
      final [photo] = await real(
        tester,
        () => putPhotosInReel(h, goa.id, [reelPhoto(2)]),
      );
      await open(tester, goa.id, photo);

      await tester.tap(find.text('Remove'));
      await settleApp(tester);

      expect(
        find.text('Removed from Goa. The photo is still in your gallery.'),
        findsOneWidget,
      );
      expect(find.textContaining('The video is still'), findsNothing);
      expect(await clipIdsOf(tester, goa.id), videos.toSet());
    });

    testApp('a failed remove says so and keeps the clip', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1]);
      await open(
        tester,
        goa.id,
        ids.single,
        overrides: [
          clipsRepositoryProvider.overrideWithValue(_FailingRemove(h)),
        ],
      );

      await tester.tap(find.text('Remove'));
      await settleApp(tester);

      expect(find.text('Something went wrong. Try again.'), findsOneWidget);
      expect(title(tester), '1 of 1 · Goa');
      expect(await clipIdsOf(tester, goa.id), ids.toSet());
    });
  });

  group('remove while the reel is being edited (R8, p8-task11-fix)', () {
    const plain = 'Removed from Goa. The video is still in your gallery.';

    testApp('the clip with a copy: the snack says the copy was deleted, the '
        'copy is gone, and Undo brings only the clip back', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      final copies = await real(
        tester,
        () => startEditing(h, goa.id, EditorApp.vn, copied: [ids[0]]),
      );
      h.editors.allow({'deleteCopies'});
      await open(tester, goa.id, ids[0]);

      await tester.tap(find.text('Remove'));
      await settleApp(tester);

      expect(
        find.text('$plain Its copy in the folder was deleted.'),
        findsOneWidget,
      );
      expect(find.text(plain), findsNothing);
      expect(await clipIdsOf(tester, goa.id), {ids[1]});
      expect(h.editors.calls, contains('deleteCopies'));
      expect(h.editors.existing, isNot(contains(copies.single)));

      await tester.tap(find.text('Undo'));
      await settleApp(tester);
      expect(await clipIdsOf(tester, goa.id), ids.toSet());
      expect(h.editors.existing, isNot(contains(copies.single)));
    });

    testApp('a clip with no copy in a session: the plain snack', (
      tester,
    ) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      await real(
        tester,
        () => startEditing(h, goa.id, EditorApp.vn, copied: [ids[1]]),
      );
      h.editors.allow({'deleteCopies'});
      await open(tester, goa.id, ids[0]);

      await tester.tap(find.text('Remove'));
      await settleApp(tester);

      expect(find.text(plain), findsOneWidget);
      expect(find.textContaining('copy in the folder'), findsNothing);
      expect(h.editors.calls, isNot(contains('deleteCopies')));
    });

    testApp('a clip sent to CapCut (no copy): the plain snack', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      await real(
        tester,
        () => startEditing(h, goa.id, EditorApp.capcut, sent: [ids[0]]),
      );
      await open(tester, goa.id, ids[0]);

      await tester.tap(find.text('Remove'));
      await settleApp(tester);

      expect(find.text(plain), findsOneWidget);
    });

    testApp('no session: the plain snack and the editors bridge is not '
        'touched', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      await open(tester, goa.id, ids[0]);

      await tester.tap(find.text('Remove'));
      await settleApp(tester);

      expect(find.text(plain), findsOneWidget);
      expect(h.editors.calls, isEmpty);
    });

    testApp('a copy that cannot be deleted: "Couldn\'t delete the copies", '
        'nothing removed, and a retry works', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      await real(
        tester,
        () => startEditing(h, goa.id, EditorApp.vn, copied: [ids[0]]),
      );
      h.editors
        ..allow({'deleteCopies'})
        ..failNext('deleteCopies');
      await open(tester, goa.id, ids[0]);

      await tester.tap(find.text('Remove'));
      await settleApp(tester);

      expect(
        find.text("Couldn't delete the copies. Try again."),
        findsOneWidget,
      );
      expect(find.text('Something went wrong. Try again.'), findsNothing);
      expect(find.textContaining('Removed from Goa'), findsNothing);
      expect(title(tester), '1 of 2 · Goa');
      expect(await clipIdsOf(tester, goa.id), ids.toSet());

      await tester.tap(find.text('Remove'));
      await settleApp(tester);
      expect(
        find.text('$plain Its copy in the folder was deleted.'),
        findsOneWidget,
      );
      expect(await clipIdsOf(tester, goa.id), {ids[1]});
    });

    testApp('"Remove from reel" under "can\'t be played" says it too', (
      tester,
    ) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      await real(
        tester,
        () => startEditing(h, goa.id, EditorApp.vn, copied: [ids[0]]),
      );
      h.editors.allow({'deleteCopies'});
      platform.failUris.add(_uri(1));
      await open(tester, goa.id, ids[0]);

      await tester.tap(find.text('Remove from reel'));
      await settleApp(tester);

      expect(
        find.text('$plain Its copy in the folder was deleted.'),
        findsOneWidget,
      );
    });
  });

  group('add and move', () {
    Future<void> pick(WidgetTester tester, String reel, String confirm) async {
      await tester.tap(find.text(reel));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TtButton, confirm));
      await settleApp(tester);
    }

    testApp('Add and Move open one picker however often they are pressed', (
      tester,
    ) async {
      final goa = await real(tester, () => reels.create('Goa'));
      await real(tester, () => reels.create('London'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      await open(tester, goa.id, ids[0]);

      for (final label in ['Add to reel', 'Move']) {
        // Two presses before a frame is drawn.
        final press = tester
            .widget<TtViewerActions>(find.byType(TtViewerActions))
            .actions
            .firstWhere((a) => a.label == label)
            .onPressed;
        press();
        press();
        await settleApp(tester);
        expect(find.byType(TtSheet), findsOneWidget, reason: label);
        await tester.tap(find.text('Cancel'));
        await settleApp(tester);
        expect(find.byType(TtSheet), findsNothing, reason: label);
      }
    });

    testApp('Add to reel puts the clip in another reel and stays', (
      tester,
    ) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final london = await real(tester, () => reels.create('London'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      await open(tester, goa.id, ids[0]);

      await tester.tap(find.text('Add to reel'));
      await settleApp(tester);
      expect(find.text('Add clip to reels'), findsOneWidget);
      // The reel the clip is in is not offered.
      expect(
        find.descendant(of: find.byType(TtSheet), matching: find.text('Goa')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(TtSheet),
          matching: find.text('London'),
        ),
        findsOneWidget,
      );
      await pick(tester, 'London', 'Add to 1 reel');

      expect(find.text('Added to London'), findsOneWidget);
      expect(await clipIdsOf(tester, london.id), {ids[0]});
      expect(await clipIdsOf(tester, goa.id), ids.toSet());
      expect(title(tester), '1 of 2 · Goa');
      expect(
        [
          for (final t in tester.widgetList<TtReelTag>(find.byType(TtReelTag)))
            t.name,
        ],
        ['Goa', 'London'],
      );

      await tester.tap(find.text('Undo'));
      await settleApp(tester);
      expect(await clipIdsOf(tester, london.id), isEmpty);
    });

    testApp('move leaves the same way', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final london = await real(tester, () => reels.create('London'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      await open(tester, goa.id, ids[0]);

      await tester.tap(find.text('Move'));
      await settleApp(tester);
      expect(find.text('Move clip to'), findsOneWidget);
      await pick(tester, 'London', 'Move');

      expect(find.text('Moved to London'), findsOneWidget);
      expect(await clipIdsOf(tester, goa.id), {ids[1]});
      expect(await clipIdsOf(tester, london.id), {ids[0]});
      // On to the next clip.
      expect(title(tester), '1 of 1 · Goa');
      expect(platform.uris.last, _uri(2));

      // The last one moved: the viewer closes, after the picker has.
      await tester.tap(find.text('Move'));
      await settleApp(tester);
      await pick(tester, 'London', 'Move');
      expect(find.byType(TtSheet), findsNothing);
      expect(find.byType(ClipViewerScreen), findsNothing);
      expect(find.text(reelRouteMarker(goa.id)), findsOneWidget);
      expect(await clipIdsOf(tester, goa.id), isEmpty);
      expect(await clipIdsOf(tester, london.id), ids.toSet());
      expect(find.text('Moved to London'), findsOneWidget);

      // Undo after the viewer closed puts the clip back in Goa.
      await tester.tap(find.text('Undo'));
      await settleApp(tester);
      expect(await clipIdsOf(tester, goa.id), {ids[1]});
      expect(await clipIdsOf(tester, london.id), {ids[0]});
    });

    testApp('move from the middle goes to the next, at the end to the '
        'previous', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      await real(tester, () => reels.create('London'));
      final ids = await reelWith(tester, goa.id, [1, 2, 3]);
      await open(tester, goa.id, ids[1]);

      await tester.tap(find.text('Move'));
      await settleApp(tester);
      await pick(tester, 'London', 'Move');
      expect(title(tester), '2 of 2 · Goa');
      expect(platform.uris.last, _uri(3));

      await tester.tap(find.text('Move'));
      await settleApp(tester);
      await pick(tester, 'London', 'Move');
      expect(title(tester), '1 of 1 · Goa');
      expect(platform.uris.last, _uri(1));
    });

    testApp('a failed move says so in the sheet', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      await real(tester, () => reels.create('London'));
      final ids = await reelWith(tester, goa.id, [1]);
      await open(
        tester,
        goa.id,
        ids.single,
        overrides: [
          clipsRepositoryProvider.overrideWithValue(_FailingRemove(h)),
        ],
      );
      await tester.tap(find.text('Move'));
      await settleApp(tester);
      await tester.tap(find.text('London'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(TtButton, 'Move'));
      await settleApp(tester);

      expect(
        find.descendant(
          of: find.byType(TtSheet),
          matching: find.text('Something went wrong. Try again.'),
        ),
        findsOneWidget,
      );
      expect(find.byType(ClipViewerScreen), findsOneWidget);
      expect(await clipIdsOf(tester, goa.id), ids.toSet());
    });
  });

  group('Share (Phase 8)', () {
    setUp(() => h.editors.allow({'shareWithChooser'}));

    testApp('Share is the fourth action, after Remove', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1]);

      await open(tester, goa.id, ids.single);

      expect(
        [
          for (final a
              in tester
                  .widget<TtViewerActions>(find.byType(TtViewerActions))
                  .actions)
            a.label,
        ],
        ['Add to reel', 'Move', 'Remove', 'Share'],
      );
    });

    testApp("Share opens Android's share menu with this clip, no session", (
      tester,
    ) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      await open(tester, goa.id, ids[1]);

      await tester.tap(find.text('Share'));
      await settleApp(tester);

      expect(h.editors.chooserShares, hasLength(1));
      final (clipsShared, chooserTitle) = h.editors.chooserShares.single;
      expect([for (final c in clipsShared) c.mediaStoreId], [2]);
      expect(chooserTitle, 'Share video');
      expect(h.editors.sent, isEmpty);
      expect(find.byType(TtSnack), findsNothing);
      expect(title(tester), '2 of 2 · Goa');
    });

    testApp('a second tap while the share is opening opens no second '
        'chooser', (tester) async {
      h.editors.hold('shareWithChooser');
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1]);
      await open(tester, goa.id, ids.single);

      await tester.tap(find.text('Share'));
      await tester.runAsync(settle);
      await tester.tap(find.text('Share'), warnIfMissed: false);
      await tester.runAsync(settle);
      h.editors.release('shareWithChooser');
      await settleApp(tester);

      expect(h.editors.chooserShares, hasLength(1));

      // Once it is over, Share works again.
      await tester.tap(find.text('Share'));
      await settleApp(tester);
      expect(h.editors.chooserShares, hasLength(2));
    });

    testApp('a clip that went missing meanwhile: the missing snack, no '
        'share', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      await open(tester, goa.id, ids[0]);
      // The viewer has not noticed yet; the share finds out.
      await real(tester, () => flagForTest(h, {ids[0]}, missing: true));

      await tester.tap(find.text('Share'));
      await tester.runAsync(settle);
      await tester.pump();

      expect(h.editors.chooserShares, isEmpty);
      expect(
        find.text('These clips are missing from your phone.'),
        findsOneWidget,
      );
    });

    testApp('nothing opened: the failure snack, not "missing" (T9-m3)', (
      tester,
    ) async {
      h.editors.chooserResult = false;
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1]);
      await open(tester, goa.id, ids.single);

      await tester.tap(find.text('Share'));
      await settleApp(tester);

      expect(find.text('Something went wrong. Try again.'), findsOneWidget);
    });

    testApp('a share that throws says something went wrong, and can be '
        'tried again', (tester) async {
      h.editors.failNext('shareWithChooser');
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1]);
      await open(tester, goa.id, ids.single);

      await tester.tap(find.text('Share'));
      await settleApp(tester);
      expect(find.text('Something went wrong. Try again.'), findsOneWidget);

      await tester.tap(find.text('Share'));
      await settleApp(tester);
      // The attempt that threw is not recorded by the fake.
      expect(h.editors.chooserShares, hasLength(1));
    });
  });

  group('large text and accessibility', () {
    for (final brightness in Brightness.values) {
      testApp('2x text at 360 dp, ${brightness.name}', (tester) async {
        final goa = await real(
          tester,
          () => reels.create('Summer road trip with the whole family'),
        );
        final others = [
          for (final name in [
            'London food adventures with a long name',
            'Paris',
            'Goa beaches',
            'Everything else I shot this year',
          ])
            await real(tester, () => reels.create(name)),
        ];
        final ids = await reelWith(tester, goa.id, [1, 2]);
        for (final other in others) {
          await real(tester, () => clips.addClipsToReel(other.id, {ids[0]}));
        }
        await open(
          tester,
          goa.id,
          ids[0],
          textScale: 2,
          brightness: brightness,
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Add to reel'), findsOneWidget);
        expect(find.text('Move'), findsOneWidget);
        expect(find.text('Remove'), findsOneWidget);
        expect(find.text('Share'), findsOneWidget);
        await expectTtAccessible(tester);
      });

      testApp("2x text at 360 dp, can't play, ${brightness.name}", (
        tester,
      ) async {
        final goa = await real(tester, () => reels.create('Goa'));
        final ids = await reelWith(tester, goa.id, [1]);
        platform.failUris.add(_uri(1));
        await open(
          tester,
          goa.id,
          ids.single,
          textScale: 2,
          brightness: brightness,
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Remove from reel'), findsOneWidget);
        await expectTtAccessible(tester);
      });
    }

    testApp('expectTtAccessible on dark', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final london = await real(tester, () => reels.create('London'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      await real(tester, () => clips.addClipsToReel(london.id, {ids[0]}));
      await open(tester, goa.id, ids[0]);

      await expectTtAccessible(tester);
    });

    testApp('the stage says what a tap does and the state', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1]);
      await open(tester, goa.id, ids.single);
      final semantics = tester.ensureSemantics();

      SemanticsData stage() => tester
          .getSemantics(find.bySemanticsLabel('Clip 1 of 1'))
          .getSemanticsData();

      expect(stage().hint, 'Pause');
      expect(stage().value, 'Playing');
      expect(stage().flagsCollection.isButton, isTrue);

      await tester.tap(find.byKey(const ValueKey('fake-video-1')));
      await settleApp(tester);
      expect(stage().hint, 'Play');
      expect(stage().value, 'Paused');
      expect(stage().label, 'Clip 1 of 1');

      await tester.tap(find.byKey(const ValueKey('fake-video-1')));
      await settleApp(tester);
      expect(stage().hint, 'Pause');
      semantics.dispose();
    });

    testApp('semantics: arrows, scrubber and the clip label', (tester) async {
      final goa = await real(tester, () => reels.create('Goa'));
      final ids = await reelWith(tester, goa.id, [1, 2]);
      await open(tester, goa.id, ids[0]);

      final semantics = tester.ensureSemantics();
      expect(find.bySemanticsLabel('Previous clip'), findsOneWidget);
      expect(find.bySemanticsLabel('Next clip'), findsOneWidget);
      expect(find.bySemanticsLabel('Playback position'), findsOneWidget);
      final scrub = tester
          .getSemantics(find.byType(TtScrubBar))
          .getSemanticsData();
      expect(scrub.value, '0:00 of 0:10');
      expect(find.bySemanticsLabel('Clip 1 of 2'), findsOneWidget);
      expect(find.bySemanticsLabel('Mute'), findsOneWidget);
      expect(find.bySemanticsLabel('Back'), findsOneWidget);
      semantics.dispose();
    });
  });
}

/// A clips repository whose `removeClipsFromReel` and `moveClips` fail.
class _FailingRemove extends ClipsRepository {
  _FailingRemove(VmHarness h) : super(h.media.db, h.media.clock);

  @override
  Future<RemoveUndo> removeClipsFromReel(int reelId, Iterable<int> clipIds) =>
      Future.error(StateError('disk full'));

  @override
  Future<MoveUndo> moveClips(int from, int to, Iterable<int> clipIds) =>
      Future.error(StateError('disk full'));
}
