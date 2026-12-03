import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/domain/models/enums.dart';
import 'package:taketray/features/clips/widgets/clip_scrubber.dart';
import 'package:taketray/features/reels/views/clip_viewer_screen.dart';
import 'package:taketray/features/reels/views/reel_detail_screen.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray_ui/taketray_ui.dart';
import 'package:video_player/video_player.dart';

/// Finders for the photo flows (D-209) that a Patrol tap or wait can rely on,
/// on the phone as in a widget test (`photo_finders_test.dart`): on the reel's
/// page, in the viewer, and the players the viewer opens.
///
/// Each one finds what the flow means and nothing else, so a count read from
/// it is a count of that thing. They never read a clip's address or name.

/// The app's own words, in English (the flows run with the phone in English).
final AppLocalizations _l10n = lookupAppLocalizations(const Locale('en'));

// ------------------------------------------------------------ reel page

/// Every clip tile on the reel's page: the videos and the photos.
Finder reelTiles() => find.descendant(
  of: find.byType(ReelDetailScreen),
  matching: find.byType(TtClipTile),
);

/// The tiles of photos (the photo symbol where a video's length is).
Finder reelPhotoTiles() => find.descendant(
  of: find.byType(ReelDetailScreen),
  matching: find.byWidgetPredicate(
    (w) => w is TtClipTile && w.photo,
    description: 'a photo tile',
  ),
);

/// The tiles of videos.
Finder reelVideoTiles() => find.descendant(
  of: find.byType(ReelDetailScreen),
  matching: find.byWidgetPredicate(
    (w) => w is TtClipTile && !w.photo,
    description: 'a video tile',
  ),
);

/// The reel page's facts line (under the name) when it reads exactly [text],
/// such as "2 videos · 1 photo · 0:04". By the header's own text, not by a
/// search through every `Text`: a count in a day's header or a snack could
/// read the same.
Finder reelFacts(String text) => find.byWidgetPredicate(
  (w) => w is TtReelHeader<ReelStatus> && w.metaText == text,
  description: 'the reel header reading "$text"',
);

/// Whether [label] is exactly a photo tile's words, "Clip, {time}, Photo"
/// (D-200, R13-2): a time, and nothing after Photo (a tile in two reels reads
/// ", in 2 reels" and is not this).
bool isPhotoTileLabel(String label) => _fits(label, _l10n.clipKindPhoto);

/// Whether [label] is exactly a video tile's words, "Clip, {time}, {length}".
bool isVideoTileLabel(String label, {required String length}) =>
    _fits(label, length);

/// Whether [label] is `clipTileSemantics(time, last)` for some one time: the
/// words around the time come from the app's own template, so they are never
/// typed twice.
bool _fits(String label, String last) {
  const mark = '\u0000';
  final parts = _l10n.clipTileSemantics(mark, last).split(mark);
  final prefix = parts.first;
  final suffix = parts.last;
  if (label.length < prefix.length + suffix.length) return false;
  if (!label.startsWith(prefix) || !label.endsWith(suffix)) return false;
  final time = label.substring(prefix.length, label.length - suffix.length);
  return time.trim().isNotEmpty && !time.contains(', ');
}

/// The row of the reel [reelId] in the reel picker sheet (Move, Add to).
///
/// Not `find.byKey(ValueKey<int>(reelId))`: the picker's rows are keyed by
/// the reel's id, the clip tiles under the sheet by the clip's id, and on a
/// fresh database the two count from 1, so that key finds a covered tile as
/// well (and a tap on the first match lands on the wrong thing).
Finder reelPickRow(int reelId) => find.descendant(
  of: find.byType(TtSheet),
  matching: find.byWidgetPredicate(
    (w) => w is TtReelPickRow && w.key == ValueKey<int>(reelId),
    description: 'the picker row of reel $reelId',
  ),
);

// -------------------------------------------------------------- viewer

/// The viewer's pager, the one that moves between clips (a swipe goes here).
Finder viewerPager() => find.descendant(
  of: find.byType(ClipViewerScreen),
  matching: find.byType(PageView),
);

/// The decoded still of a photo page: it is there only once Android's bytes
/// have come (the thumbnail that shows while they decode is not it).
Finder viewerStill() => find.byKey(const ValueKey<String>('photo-still'));

/// The play mark of a paused video, in the viewer. A photo page never has it.
Finder viewerPlayMark() => find.descendant(
  of: find.byType(ClipViewerScreen),
  matching: find.byIcon(Symbols.play_arrow_rounded),
);

/// The viewer's mute switch, whichever way it reads (Mute or Unmute). A photo
/// has no sound, so its page has none.
Finder viewerMute() => find.byWidgetPredicate(
  (w) =>
      w is TtIconButton &&
      (w.semanticLabel == _l10n.viewerMute ||
          w.semanticLabel == _l10n.viewerUnmute),
  description: 'the viewer mute switch',
);

/// The viewer's scrubber under a video. A photo page has none.
Finder viewerScrubber() => find.byType(ClipScrubber);

// ------------------------------------------------------------- players

/// The controllers of the `VideoPlayer`s on the screen now, in tree order.
List<VideoPlayerController> videoControllers() => [
  for (final element in find.byType(VideoPlayer).evaluate())
    (element.widget as VideoPlayer).controller,
];

/// The controller of the player on screen that was opened from [address]
/// (the address a video clip plays from), or null when there is none.
VideoPlayerController? playerOf(String address) {
  for (final controller in videoControllers()) {
    if (controller.dataSource == address) return controller;
  }
  return null;
}

/// The players on screen that are ready and playing now.
List<VideoPlayerController> playingVideos() => [
  for (final controller in videoControllers())
    if (controller.value.isInitialized && controller.value.isPlaying)
      controller,
];
