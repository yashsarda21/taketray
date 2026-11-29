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
/// another clip of one second can never be told apart by extension. A stem
/// used by any other clip, with any extension, is taken for a photo, and a
/// stem used by a photo is taken for any clip. This holds against the stems
/// of [taken] as well (F18): a photo added later next to a video already in
/// the folder gets `_2`, and so does a video next to a photo. A taken name
/// is a photo's when its extension is a photo extension. The keys are clip
/// ids, so every [CopyNameSource.clipId] must be different: a repeated id
/// would let one name overwrite the other in the map, so it throws an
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
  // Each used stem (lower case) and whether a photo uses it.
  final stems = <String, bool>{};
  for (final name in used) {
    final dot = name.lastIndexOf('.');
    final stem = dot < 0 ? name : name.substring(0, dot);
    final photo =
        dot >= 0 && _photoExtensions.contains(name.substring(dot + 1));
    stems[stem] = (stems[stem] ?? false) || photo;
  }
  final names = <int, String>{};
  for (final clip in inShootingOrder) {
    final base = _stem(clip.localShotAt);
    var stem = base;
    for (var n = 2; _clashes(clip, stem, used, stems); n++) {
      stem = '${base}_$n';
    }
    final name = '$stem.${clip.extension}';
    used.add(name.toLowerCase());
    // The clip also uses the stem of its own second: a photo that took `_2`
    // still stands in the second's place in shooting order, so a clip after
    // it never takes the plain stem back.
    for (final key in {base.toLowerCase(), stem.toLowerCase()}) {
      stems[key] = (stems[key] ?? false) || clip.photo;
    }
    names[clip.clipId] = name;
  }
  return names;
}

/// Whether [clip] cannot take [stem]: its full name is used (D-119), or the
/// stem is used under another extension and one of the two is a photo
/// (R13-10).
bool _clashes(
  CopyNameSource clip,
  String stem,
  Set<String> used,
  Map<String, bool> stems,
) {
  final lower = stem.toLowerCase();
  if (used.contains('$lower.${clip.extension.toLowerCase()}')) return true;
  final photoUsesIt = stems[lower];
  return photoUsesIt != null && (clip.photo || photoUsesIt);
}

String _stem(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  final year = t.year.toString().padLeft(4, '0');
  return '$year-${two(t.month)}-${two(t.day)}_'
      '${two(t.hour)}-${two(t.minute)}-${two(t.second)}';
}
