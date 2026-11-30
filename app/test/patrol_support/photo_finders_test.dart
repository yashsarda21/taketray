import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/data/repositories/reels_repository.dart';
import 'package:taketray/features/reels/views/clip_viewer_screen.dart';
import 'package:taketray/features/reels/views/reel_detail_screen.dart';
import 'package:taketray/features/reels/views/reel_picker_sheet.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../patrol_test/support/photo_finders.dart';
import '../support/fake_video_player.dart';
import '../support/pump_screen.dart';
import '../support/reel_videos.dart';
import '../support/test_app.dart';
import '../support/vm_harness.dart';

/// The finders the photo Patrol flows (D-209) tap and wait on, checked here
/// against the real reel page and viewer with a video, a photo and a video:
/// each one finds what the flow means, and nothing else.
void main() {
  late VmHarness h;
  late ReelsRepository reels;
  late FakeVideoPlayerPlatform platform;

  setUp(() {
    h = reelHarness();
    reels = h.container.read(reelsRepositoryProvider);
    platform = FakeVideoPlayerPlatform.install();
  });

  Future<void> settleApp(WidgetTester tester) async {
    await tester.runAsync(settle);
    await tester.pump();
    await tester.pumpAndSettle();
    await tester.runAsync(settle);
    await tester.pump();
  }

  Future<T> real<T>(WidgetTester tester, Future<T> Function() job) async =>
      (await tester.runAsync(job)) as T;

  /// A reel of a video, a photo and a video, in that shooting order: the
  /// reel's id and the three clip ids.
  Future<(int, List<int>)> mixedReel(WidgetTester tester) async {
    final goa = await real(tester, () => reels.create('Goa'));
    final videos = await real(
      tester,
      () => putInReel(h, goa.id, [reelVideo(1), reelVideo(3)]),
    );
    final [photo] = await real(
      tester,
      () => putPhotosInReel(h, goa.id, [reelPhoto(2)]),
    );
    return (goa.id, [videos[0], photo, videos[1]]);
  }

  group('the reel page', () {
    Future<(int, List<int>)> open(WidgetTester tester) async {
      final mixed = await mixedReel(tester);
      await pumpScreen(
        tester,
        ReelDetailScreen(reelId: mixed.$1),
        overrides: h.appOverrides,
        settle: false,
      );
      await settleApp(tester);
      return mixed;
    }

    testApp('reelTiles finds the three tiles, reelPhotoTiles the photo alone '
        'and reelVideoTiles the two videos', (tester) async {
      final (_, ids) = await open(tester);

      expect(reelTiles(), findsNWidgets(3));
      expect(reelPhotoTiles(), findsOneWidget);
      expect(reelVideoTiles(), findsNWidgets(2));
      final photo = tester.widget<TtClipTile>(reelPhotoTiles());
      expect((photo.key! as ValueKey<int>).value, ids[1]);
      expect(photo.photo, isTrue);
      for (final tile in tester.widgetList<TtClipTile>(reelVideoTiles())) {
        expect(tile.photo, isFalse);
        expect(tile.durationText, '0:04');
      }
    });

    testApp('a tile finder matches nothing on a reel without photos', (
      tester,
    ) async {
      final goa = await real(tester, () => reels.create('Goa'));
      await real(tester, () => putInReel(h, goa.id, [reelVideo(1)]));
      await pumpScreen(
        tester,
        ReelDetailScreen(reelId: goa.id),
        overrides: h.appOverrides,
        settle: false,
      );
      await settleApp(tester);

      expect(reelTiles(), findsOneWidget);
      expect(reelPhotoTiles(), findsNothing);
      expect(reelVideoTiles(), findsOneWidget);
    });

    testApp('reelFacts finds the header line by its exact words, one widget', (
      tester,
    ) async {
      await open(tester);

      expect(reelFacts('2 videos · 1 photo · 0:08'), findsOneWidget);
      expect(reelFacts('2 videos · 1 photo'), findsNothing);
      expect(reelFacts('2 clips · 0:08'), findsNothing);
    });

    testApp('the photo tile reads "Clip, {time}, Photo" and a video tile '
        '"Clip, {time}, 0:04"', (tester) async {
      await open(tester);

      final photo = tester.widget<TtClipTile>(reelPhotoTiles());
      expect(isPhotoTileLabel(photo.semanticLabel), isTrue);
      expect(isVideoTileLabel(photo.semanticLabel, length: '0:04'), isFalse);
      for (final tile in tester.widgetList<TtClipTile>(reelVideoTiles())) {
        expect(isVideoTileLabel(tile.semanticLabel, length: '0:04'), isTrue);
        expect(isPhotoTileLabel(tile.semanticLabel), isFalse);
      }
    });
  });

  group('the tile labels, alone', () {
    test('a photo label is exactly "Clip, {time}, Photo"', () {
      expect(isPhotoTileLabel('Clip, 9:41 AM, Photo'), isTrue);
      expect(isPhotoTileLabel('Clip, 21:05, Photo'), isTrue);
      // Not a video's, not in another reel, not a bare word, no time.
      expect(isPhotoTileLabel('Clip, 9:41 AM, 0:04'), isFalse);
      expect(isPhotoTileLabel('Clip, 9:41 AM, Photo, in 2 reels'), isFalse);
      expect(isPhotoTileLabel('Photo'), isFalse);
      expect(isPhotoTileLabel('Clip, , Photo'), isFalse);
      expect(isPhotoTileLabel('Clip,Photo'), isFalse);
      expect(isPhotoTileLabel(''), isFalse);
      expect(isPhotoTileLabel('clip, 9:41 AM, photo'), isFalse);
    });

    test('a video label is exactly "Clip, {time}, {length}"', () {
      expect(isVideoTileLabel('Clip, 9:41 AM, 0:04', length: '0:04'), isTrue);
      expect(isVideoTileLabel('Clip, 9:41 AM, 0:05', length: '0:04'), isFalse);
      expect(isVideoTileLabel('Clip, 9:41 AM, Photo', length: '0:04'), isFalse);
      expect(
        isVideoTileLabel('Clip, 9:41 AM, 0:04, in 2 reels', length: '0:04'),
        isFalse,
      );
      expect(isVideoTileLabel('Clip, , 0:04', length: '0:04'), isFalse);
      expect(isVideoTileLabel('', length: '0:04'), isFalse);
    });
  });

  group('the reel picker', () {
    testApp('reelPickRow finds the picker row of a reel whose id is also the '
        'id of a clip under the sheet; a key finder finds both', (
      tester,
    ) async {
      // On a fresh database the reels and the clips both count from 1, so
      // clip 2 and reel 2 share a key: the first match of the key finder is
      // the page's tile, not the row (I-1).
      final goa = await real(tester, () => reels.create('Goa'));
      final london = await real(tester, () => reels.create('London'));
      final ids = await real(
        tester,
        () => putInReel(h, goa.id, [reelVideo(1), reelVideo(2), reelVideo(3)]),
      );
      expect(ids, contains(london.id), reason: 'a clip has the id of the reel');
      await pumpScreen(
        tester,
        ReelDetailScreen(reelId: goa.id),
        overrides: h.appOverrides,
        settle: false,
      );
      await settleApp(tester);
      unawaited(
        showReelPicker(
          tester.element(find.byType(ReelDetailScreen)),
          mode: ReelPickerMode.move,
          clipCount: 1,
          excludeReelId: goa.id,
        ),
      );
      await settleApp(tester);

      final byKey = find.byKey(ValueKey<int>(london.id));
      expect(byKey, findsNWidgets(2), reason: 'the tile and the row');
      expect(reelPickRow(london.id), findsOneWidget);
      expect(tester.widget(reelPickRow(london.id)), isA<TtReelPickRow>());
      expect(reelPickRow(goa.id), findsNothing, reason: 'not listed');
      expect(reelPickRow(london.id).hitTestable(), findsOneWidget);
    });
  });

  group('the viewer pager', () {
    testApp('viewerPager finds the one PageView of the viewer', (tester) async {
      final (reelId, ids) = await mixedReel(tester);
      h.bridge.stills['content://media/picker/0/x/media/photo-2'] =
          await _onePixel();
      await pumpScreen(
        tester,
        ClipViewerScreen(reelId: reelId, clipId: ids[1]),
        overrides: h.appOverrides,
        settle: false,
      );
      await settleApp(tester);

      expect(viewerPager(), findsOneWidget);
      expect(tester.widget(viewerPager()), isA<PageView>());
      expect(
        find.descendant(of: viewerPager(), matching: find.byType(Scrollable)),
        findsOneWidget,
      );
    });
  });

  group('the viewer', () {
    String address(int mediaStoreId) =>
        'content://media/external_primary/video/media/$mediaStoreId';

    Future<void> open(WidgetTester tester, {required int page}) async {
      final (reelId, ids) = await mixedReel(tester);
      h.bridge.stills['content://media/picker/0/x/media/photo-2'] =
          await _onePixel();
      await pumpScreen(
        tester,
        ClipViewerScreen(reelId: reelId, clipId: ids[page]),
        overrides: h.appOverrides,
        settle: false,
      );
      await settleApp(tester);
    }

    testApp('on the photo page: the still, and no play mark, mute switch, '
        'scrubber or player', (tester) async {
      await open(tester, page: 1);

      expect(viewerStill(), findsOneWidget);
      expect(viewerPlayMark(), findsNothing);
      expect(viewerMute(), findsNothing);
      expect(viewerScrubber(), findsNothing);
      expect(videoControllers(), isEmpty);
      expect(playerOf(address(1)), isNull);
      expect(platform.players, isEmpty);
    });

    testApp('on a video page: a player that plays, the mute switch and the '
        'scrubber, and no still', (tester) async {
      await open(tester, page: 0);

      expect(viewerStill(), findsNothing);
      expect(viewerMute(), findsOneWidget);
      expect(viewerScrubber(), findsOneWidget);
      expect(videoControllers(), hasLength(1));
      final player = playerOf(address(1));
      expect(player, isNotNull);
      expect(player!.value.isPlaying, isTrue);
      expect(playerOf(address(3)), isNull, reason: 'the other video has none');
      expect(playingVideos(), [player]);
    });

    testApp('the mute finder still finds the switch once it says Unmute', (
      tester,
    ) async {
      await open(tester, page: 0);

      await tester.tap(viewerMute());
      await settleApp(tester);

      expect(viewerMute(), findsOneWidget);
      expect(tester.widget<TtIconButton>(viewerMute()).semanticLabel, 'Unmute');
    });
  });
}

/// A real 1x1 JPEG, as the bridge's still would be.
Future<Uint8List> _onePixel() async => base64Decode(_jpeg);

const String _jpeg =
    '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAABAAEDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDgqKKK8M/VD//Z';
