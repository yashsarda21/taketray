import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/features/clips/widgets/media_counts.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';

/// `clipsAndPhotosText` (D-200, R13-1): in a mixed count "clips" counts the
/// videos only.
void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  String text(int videos, int photos) =>
      clipsAndPhotosText(l10n, videos: videos, photos: photos);

  test('8 and 2: "8 clips and 2 photos"', () {
    expect(text(8, 2), '8 clips and 2 photos');
  });

  test('1 and 1: "1 clip and 1 photo"', () {
    expect(text(1, 1), '1 clip and 1 photo');
  });

  test('0 and 2: "2 photos"', () {
    expect(text(0, 2), '2 photos');
    expect(text(0, 1), '1 photo');
  });

  test('5 and 0: exactly reelCardClips(5)', () {
    expect(text(5, 0), l10n.reelCardClips(5));
    expect(text(1, 0), l10n.reelCardClips(1));
    expect(text(0, 0), l10n.reelCardClips(0));
  });

  group('shareChooserTitleText (R13-16)', () {
    String title(int videos, int photos) =>
        shareChooserTitleText(l10n, videos: videos, photos: photos);

    test("videos only: exactly today's title", () {
      expect(title(1, 0), 'Share video');
      expect(title(3, 0), 'Share 3 videos');
      expect(title(3, 0), l10n.shareChooserTitle(3));
    });

    test('photos only: "Share 1 photo" and "Share {n} photos"', () {
      expect(title(0, 1), 'Share 1 photo');
      expect(title(0, 2), 'Share 2 photos');
    });

    test('mixed: "Share {v} clips and {p} photos"', () {
      expect(title(8, 2), 'Share 8 clips and 2 photos');
      expect(title(1, 1), 'Share 1 clip and 1 photo');
    });
  });

  group('clipsDotPhotosText (day headers, R13-1)', () {
    String text(int videos, int photos) =>
        clipsDotPhotosText(l10n, videos: videos, photos: photos);

    test('no photos: exactly the old day count', () {
      expect(text(1, 0), '1 clip');
      expect(text(5, 0), l10n.reelDayClips(5));
    });

    test('photos only: "{p} photos"', () {
      expect(text(0, 1), '1 photo');
      expect(text(0, 3), '3 photos');
    });

    test('mixed: "{v} clips · {p} photos"', () {
      expect(text(4, 2), '4 clips · 2 photos');
      expect(text(1, 1), '1 clip · 1 photo');
    });
  });
}
