import 'package:taketray/domain/models/reel_clip.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';

/// How many videos and photos, in one phrase (Phase 13, D-200, R13-1).
///
/// In a mixed count "clips" counts the videos only: "8 clips and 2 photos",
/// "1 clip and 1 photo". With no videos it is the photos alone ("2 photos"),
/// and with no photos it is exactly `reelCardClips(videos)`, so a reel with
/// no photos reads as it always did.
String clipsAndPhotosText(
  AppLocalizations l10n, {
  required int videos,
  required int photos,
}) {
  if (photos == 0) return l10n.reelCardClips(videos);
  if (videos == 0) return l10n.photoCount(photos);
  return l10n.clipsAndPhotos(
    l10n.reelCardClips(videos),
    l10n.photoCount(photos),
  );
}

/// The title of Android's share menu for [videos] videos and [photos] photos
/// (R13-16): with no photos exactly `shareChooserTitle(videos)` ("Share
/// video", "Share 3 videos"), otherwise "Share 2 photos" or "Share 8 clips and
/// 2 photos" (the same words as [clipsAndPhotosText]).
String shareChooserTitleText(
  AppLocalizations l10n, {
  required int videos,
  required int photos,
}) => photos == 0
    ? l10n.shareChooserTitle(videos)
    : l10n.shareChooserTitleCounts(
        clipsAndPhotosText(l10n, videos: videos, photos: photos),
      );

/// A shooting day's count, and "In your edit"'s (R13-1): with no photos
/// exactly `reelDayClips(videos)` ("4 clips"), with photos only "2 photos",
/// and with both "4 clips · 2 photos" (the clips count the videos only).
String clipsDotPhotosText(
  AppLocalizations l10n, {
  required int videos,
  required int photos,
}) {
  if (photos == 0) return l10n.reelDayClips(videos);
  if (videos == 0) return l10n.photoCount(photos);
  return l10n.clipsDotPhotos(
    l10n.reelDayClips(videos),
    l10n.photoCount(photos),
  );
}

/// [clipsDotPhotosText] for the items of one shooting day or one part of a
/// reel's page ([clips] holds both kinds).
String clipsDotPhotosOf(AppLocalizations l10n, Iterable<ReelClip> clips) {
  final photos = clips.where((c) => c.clip.isPhoto).length;
  return clipsDotPhotosText(
    l10n,
    videos: clips.length - photos,
    photos: photos,
  );
}
