import 'package:taketray/domain/rules/photo_clip.dart';

const _knownExtensions = {'mp4', 'mov', 'm4v', '3gp', 'mkv', 'webm'};

const _mimeExtensions = {
  'video/mp4': 'mp4',
  'video/quicktime': 'mov',
  'video/3gpp': '3gp',
  'video/x-matroska': 'mkv',
  'video/webm': 'webm',
};

const _photoExtensions = {
  'jpg',
  'jpeg',
  'heic',
  'heif',
  'png',
  'webp',
  'gif',
  'avif',
  'dng',
};

const _photoMimeExtensions = {
  'image/jpeg': 'jpg',
  'image/heic': 'heic',
  'image/heif': 'heif',
  'image/png': 'png',
  'image/webp': 'webp',
  'image/gif': 'gif',
  'image/avif': 'avif',
};

/// The extension a copy keeps (D-119, D-205).
///
/// - **A video:** the display name's, lower-cased, when it is one of
///   `mp4 mov m4v 3gp mkv webm`; otherwise the one for the MIME type;
///   otherwise `mp4`. A name with no dot, or a trailing dot, has no
///   extension (the empty text after the dot is not a known one), so it uses
///   the MIME type. A video named `x.jpg` still gets this rule.
/// - **A photo** (an `image/` type, ignoring case): the display name's,
///   lower-cased, when it is one of `jpg jpeg heic heif png webp gif avif
///   dng`; otherwise the one for the MIME type (`image/jpeg` is `jpg`);
///   otherwise `jpg`. The copy is byte for byte, so the extension only names
///   what the bytes already are.
String copyExtension(String displayName, String mimeType) {
  final photo = isPhotoMimeType(mimeType);
  final dot = displayName.lastIndexOf('.');
  if (dot >= 0) {
    final extension = displayName.substring(dot + 1).toLowerCase();
    if ((photo ? _photoExtensions : _knownExtensions).contains(extension)) {
      return extension;
    }
  }
  return photo
      ? _photoMimeExtensions[mimeType.toLowerCase()] ?? 'jpg'
      : _mimeExtensions[mimeType.toLowerCase()] ?? 'mp4';
}

/// What [copyFileNames] needs to know about one clip.
class CopyNameSource {
  const CopyNameSource({
    required this.clipId,
    required this.localShotAt,
    required this.extension,
    this.photo = false,
  });

  final int clipId;

  /// The clip's `ClipLocalTime.wallClock`: the local wall clock held in the
  /// fields of a UTC [DateTime] (D-83). Only year to second are read; never
  /// `toLocal()` or `toUtc()`.
  final DateTime localShotAt;

  /// Without the dot, as [copyExtension] gives it.
  final String extension;

  /// Whether the clip is a photo (`Clip.isPhoto`): a photo and another clip
  /// of the same second never share a stem (R13-10).
  final bool photo;
}

/// File names for the copies of a reel's clips: `yyyy-MM-dd_HH-mm-ss.ext`
/// from the clip's local shooting time (D-119, R2).
///
/// [inShootingOrder] decides who keeps the plain name when two clips share a
/// second (the repeated hour at a clock change gives the same wall clock
/// twice): the first keeps it, the next gets `_2`, then `_3`. A name in
/// [taken] (files already in the folder) is also skipped. Names are compared
/// without regard to case, as Android's storage does.
///
/// **Two videos** of one second with different extensions keep both plain
/// names (D-119). **A photo changes that** (R13-10, D-205): VN lists a folder
/// by name, so the name order must be the shooting order, and a photo and
/// another clip of one second can never be told apart by extension. In a
/// second that has a photo, every clip takes a stem of its own (`_2`, `_3`,
/// ...) whatever its extension, so a mov after an mp4 sorts after it. A clip
/// with no photo in its second keeps D-119's rule. This holds against the
/// stems of [taken] as well (F18): a photo added later next to a video
/// already in the folder gets `_2`, and so does a video next to a photo. A
/// taken name is a photo's when its extension is a photo extension (its
/// second is the stem without a `_n`). In a second with a photo and ten or
/// more clips, the numbers are zero-padded to the width of the count (`_02`
/// to `_10`) so the name order stays the shooting order (a burst can make ten
/// photos in a second); a second of nine or fewer is unchanged. The keys
/// are clip ids, so every [CopyNameSource.clipId] must be different: a
/// repeated id would let one name overwrite the other in the map, so it throws
/// an
/// [ArgumentError].
Map<int, String> copyFileNames(
  List<CopyNameSource> inShootingOrder,
  Set<String> taken,
) {
  final ids = <int>{};
  for (final clip in inShootingOrder) {
    if (!ids.add(clip.clipId)) {
      throw ArgumentError('clip ids must be unique');
    }
  }
  final used = {for (final name in taken) name.toLowerCase()};
  // Every used stem (lower case), and the seconds (their plain stems) in
  // which a photo has a copy: once a second has a photo, every item of it
  // takes a stem of its own, whatever its extension.
  final stems = <String>{};
  final photoSeconds = <String>{};
  for (final name in used) {
    final dot = name.lastIndexOf('.');
    final stem = dot < 0 ? name : name.substring(0, dot);
    stems.add(stem);
    if (dot >= 0 && _photoExtensions.contains(name.substring(dot + 1))) {
      photoSeconds.add(_secondOf(stem));
    }
  }
  // How many clips share each second, and whether a photo is among them:
  // the width of the `_n` numbers of a second with a photo (M-7).
  final inSecond = <String, int>{};
  final photoAmong = <String>{};
  for (final clip in inShootingOrder) {
    final second = _stem(clip.localShotAt).toLowerCase();
    inSecond[second] = (inSecond[second] ?? 0) + 1;
    if (clip.photo) photoAmong.add(second);
  }
  final names = <int, String>{};
  for (final clip in inShootingOrder) {
    final base = _stem(clip.localShotAt);
    final second = base.toLowerCase();
    // A photo anywhere in this batch's second (also one after the clip) makes
    // every clip of it take its own `_n`, so the name order stays the shooting
    // order (R-1).
    final own =
        clip.photo ||
        photoSeconds.contains(second) ||
        photoAmong.contains(second);
    // VN lists a folder by name, so in a second with a photo and ten or more
    // clips the numbers are padded to the width of the count (`_02` ...
    // `_10`), or `_10` would sort before `_2`. A second of nine or fewer, and
    // a second of videos only, keep the plain numbers (D-119).
    final width = photoAmong.contains(second) || photoSeconds.contains(second)
        ? '${inSecond[second]}'.length
        : 1;
    var stem = base;
    for (var n = 2; _clashes(clip, stem, own, used, stems); n++) {
      stem = '${base}_${'$n'.padLeft(width, '0')}';
    }
    final name = '$stem.${clip.extension}';
    used.add(name.toLowerCase());
    stems.add(stem.toLowerCase());
    if (clip.photo) photoSeconds.add(second);
    names[clip.clipId] = name;
  }
  return names;
}

/// The plain stem of the second a stem belongs to: `<second>_<n>` is
/// `<second>`, and a name that is not one of ours is its own second.
String _secondOf(String stem) {
  final match = _suffixed.firstMatch(stem);
  return match == null ? stem : match.group(1)!;
}

final RegExp _suffixed = RegExp(r'^(\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2})_\d+$');

/// Whether [clip] cannot take [stem]: its full name is used (D-119), or the
/// stem is used under another extension and a photo is in the clip's second
/// ([photoSecond], R13-10).
bool _clashes(
  CopyNameSource clip,
  String stem,
  bool photoSecond,
  Set<String> used,
  Set<String> stems,
) {
  final lower = stem.toLowerCase();
  if (used.contains('$lower.${clip.extension.toLowerCase()}')) return true;
  return photoSecond && stems.contains(lower);
}

String _stem(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  final year = t.year.toString().padLeft(4, '0');
  return '$year-${two(t.month)}-${two(t.day)}_'
      '${two(t.hour)}-${two(t.minute)}-${two(t.second)}';
}
