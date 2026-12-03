import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The practice guide's five sample clips (Phase 14, D-214).
///
/// The clips and their posters are bundled under `assets/practice/` (made by
/// `tool/make_practice_clips`). This is the only file that names that folder:
/// the guide reads them through [PracticeSampleFiles], which copies them to
/// the app's cache for one run and deletes them when the run ends.

/// The folder under the app's cache that holds a run's sample copies.
const String practiceFolderName = 'practice';

const String _assetFolder = 'assets/practice';

/// The size and type of every sample clip, as `tool/make_practice_clips`
/// makes them (it checks `h264,540,960`): what the guide records for the
/// clips it lands, in one place so the tool and the app cannot drift.
const int practiceSampleWidth = 540;
const int practiceSampleHeight = 960;
const String practiceSampleMimeType = 'video/mp4';

/// One bundled sample clip.
@immutable
class PracticeSample {
  const PracticeSample({
    required this.name,
    required this.durationMs,
    this.bad = false,
  });

  /// The file stem: `street`, `food`, `bad_take`, `river` or `sunset`.
  final String name;

  /// How long the clip lasts, in milliseconds.
  final int durationMs;

  /// Whether this is the accidental take the guide asks the person to Skip.
  /// Anything that needs the bad take asks this flag, never the clip's place
  /// in the list.
  final bool bad;

  String get videoAsset => '$_assetFolder/$name.mp4';

  String get posterAsset => '$_assetFolder/$name.jpg';

  String get _fileName => '$name.mp4';
}

/// The samples in filming order (`guide.js` SAMPLES: street 41, food 42, night
/// 45 (the bad take), river 43, sunset 44, of 4, 5, 2, 4 and 6 seconds).
const List<PracticeSample> practiceSamples = [
  PracticeSample(name: 'street', durationMs: 4000),
  PracticeSample(name: 'food', durationMs: 5000),
  PracticeSample(name: 'bad_take', durationMs: 2000, bad: true),
  PracticeSample(name: 'river', durationMs: 4000),
  PracticeSample(name: 'sunset', durationMs: 6000),
];

/// The samples could not be copied (a missing asset, a full disk).
class PracticeSamplesUnavailable implements Exception {
  const PracticeSamplesUnavailable(this.cause);

  /// What went wrong. Its type may be logged; its text may hold a path.
  final Object cause;

  @override
  String toString() => 'PracticeSamplesUnavailable(${cause.runtimeType})';
}

/// A run's copies of the samples, in `<cache>/practice/`.
class PracticeSampleFiles {
  PracticeSampleFiles._(this.folder, this._bundle);

  /// Copies the five clips from [bundle] (default: the app's own) into a fresh
  /// `<cacheDir>/practice/`. When it fails it deletes what it wrote and throws
  /// [PracticeSamplesUnavailable].
  static Future<PracticeSampleFiles> copy({
    required Directory cacheDir,
    AssetBundle? bundle,
  }) async {
    final source = bundle ?? rootBundle;
    final folder = _folderIn(cacheDir);
    try {
      if (folder.existsSync()) {
        await folder.delete(recursive: true);
      }
      await folder.create(recursive: true);
      for (final sample in practiceSamples) {
        final data = await source.load(sample.videoAsset);
        await File('${folder.path}/${sample._fileName}').writeAsBytes(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          flush: true,
        );
      }
    } on Object catch (error) {
      await _deleteQuietly(folder);
      throw PracticeSamplesUnavailable(error);
    }
    return PracticeSampleFiles._(folder, source);
  }

  /// Deletes a `<cacheDir>/practice/` a killed run left behind. Its siblings
  /// in [cacheDir] stay.
  static Future<void> sweep(Directory cacheDir) =>
      _deleteQuietly(_folderIn(cacheDir));

  static Directory _folderIn(Directory cacheDir) =>
      Directory('${cacheDir.path}/$practiceFolderName');

  static Future<void> _deleteQuietly(Directory folder) async {
    try {
      if (folder.existsSync()) {
        await folder.delete(recursive: true);
      }
    } on FileSystemException {
      // Nothing more can be done; the next start sweeps again.
    }
  }

  /// This run's folder.
  final Directory folder;

  final AssetBundle _bundle;

  /// `file://` address of [sample]'s copy.
  Uri uriOf(PracticeSample sample) =>
      File('${folder.path}/${sample._fileName}').uri;

  /// The sample whose copy is at [uri], or null.
  PracticeSample? sampleOf(String uri) {
    final parsed = Uri.tryParse(uri);
    if (parsed == null) {
      return null;
    }
    for (final sample in practiceSamples) {
      if (uriOf(sample) == parsed) {
        return sample;
      }
    }
    return null;
  }

  /// [uri]'s poster JPEG bytes, or null when [uri] is not a sample's.
  Future<Uint8List?> posterOf(String uri) async {
    final sample = sampleOf(uri);
    if (sample == null) {
      return null;
    }
    final data = await _bundle.load(sample.posterAsset);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  /// Deletes this run's copies. A second call does nothing.
  Future<void> delete() => _deleteQuietly(folder);
}
