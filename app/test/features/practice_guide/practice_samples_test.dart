import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/features/practice_guide/practice_samples.dart';

/// The practice guide's sample clips (Task 2, D-214): the list, the bundled
/// files and the per-run copies in `<cache>/practice/`.

/// A bundle that serves the real assets except [missing], which it refuses
/// the way `rootBundle` refuses an asset the app does not have.
class _GappedBundle extends CachingAssetBundle {
  _GappedBundle(this.missing);

  final String missing;

  @override
  Future<ByteData> load(String key) {
    if (key == missing) {
      return Future<ByteData>.error(FlutterError('Unable to load asset: $key'));
    }
    return rootBundle.load(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory cache;

  setUp(() {
    cache = Directory.systemTemp.createTempSync('practice_samples_test');
  });

  tearDown(() {
    if (cache.existsSync()) {
      cache.deleteSync(recursive: true);
    }
  });

  group('the clips size and type, one source (T9-M)', () {
    test('the tool makes clips of the size the app records for them', () {
      expect(practiceSampleWidth, 540);
      expect(practiceSampleHeight, 960);
      expect(practiceSampleMimeType, 'video/mp4');
      final tool = File('../tool/make_practice_clips').readAsStringSync();
      // The tool's own check of what ffmpeg made.
      expect(tool, contains('h264,$practiceSampleWidth,$practiceSampleHeight'));
      expect(tool, contains('${practiceSampleWidth}x$practiceSampleHeight'));
    });
  });

  group('the list', () {
    test(
      'five samples in filming order: street, food, bad_take, river, sunset; '
      'only bad_take is bad',
      () {
        expect(practiceSamples.map((s) => s.name), [
          'street',
          'food',
          'bad_take',
          'river',
          'sunset',
        ]);
        expect(practiceSamples.map((s) => s.durationMs), [
          4000,
          5000,
          2000,
          4000,
          6000,
        ]);
        expect(practiceSamples.map((s) => s.bad), [
          false,
          false,
          true,
          false,
          false,
        ]);
        expect(practiceSamples[0].videoAsset, 'assets/practice/street.mp4');
        expect(practiceSamples[0].posterAsset, 'assets/practice/street.jpg');
      },
    );

    test('the bad take is named by its flag, never by its place', () {
      // A list in another order still has exactly one bad sample, and it is
      // the bad take: nothing may find it by index.
      final reordered = [...practiceSamples.skip(1), practiceSamples.first];
      final bad = reordered.where((s) => s.bad).toList();
      expect(bad, hasLength(1));
      expect(bad.single.name, 'bad_take');
      expect(reordered.indexWhere((s) => s.bad), isNot(2));
    });
  });

  group('the bundled files', () {
    test(
      'every asset exists in the bundle; each mp4 is at most 400 KB, all five '
      'at most 1.9 MB; each starts with an ftyp box',
      () async {
        var total = 0;
        for (final sample in practiceSamples) {
          final video = await rootBundle.load(sample.videoAsset);
          final poster = await rootBundle.load(sample.posterAsset);
          expect(video.lengthInBytes, greaterThan(1000), reason: sample.name);
          expect(
            video.lengthInBytes,
            lessThanOrEqualTo(400 * 1024),
            reason: sample.name,
          );
          expect(poster.lengthInBytes, greaterThan(1000), reason: sample.name);
          // An MP4 starts with a box: 4 bytes of size, then its type.
          final head = video.buffer.asUint8List(video.offsetInBytes + 4, 4);
          expect(String.fromCharCodes(head), 'ftyp', reason: sample.name);
          total += video.lengthInBytes;
        }
        expect(total, lessThanOrEqualTo((1.9 * 1024 * 1024).floor()));
      },
    );

    testWidgets('each poster decodes to 360 x 640', (tester) async {
      await tester.runAsync(() async {
        for (final sample in practiceSamples) {
          final data = await rootBundle.load(sample.posterAsset);
          final codec = await ui.instantiateImageCodec(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          );
          final frame = await codec.getNextFrame();
          expect(frame.image.width, 360, reason: sample.name);
          expect(frame.image.height, 640, reason: sample.name);
          frame.image.dispose();
          codec.dispose();
        }
      });
    });
  });

  group('the copies', () {
    test('copy writes five files under <cache>/practice/ and uriOf is file:// '
        'to them', () async {
      final files = await PracticeSampleFiles.copy(cacheDir: cache);
      expect(files.folder.path, '${cache.path}/$practiceFolderName');
      expect(practiceFolderName, 'practice');
      for (final sample in practiceSamples) {
        final uri = files.uriOf(sample);
        expect(uri.scheme, 'file');
        final file = File.fromUri(uri);
        expect(file.parent.path, files.folder.path);
        expect(file.existsSync(), isTrue, reason: sample.name);
        final bundled = await rootBundle.load(sample.videoAsset);
        expect(file.lengthSync(), bundled.lengthInBytes);
      }
      expect(files.folder.listSync(), hasLength(practiceSamples.length));
    });

    test('a copy starts fresh: a stale file in the folder is gone', () async {
      final stale = File('${cache.path}/$practiceFolderName/old.mp4')
        ..createSync(recursive: true);
      final files = await PracticeSampleFiles.copy(cacheDir: cache);
      expect(stale.existsSync(), isFalse);
      expect(files.folder.listSync(), hasLength(practiceSamples.length));
    });

    test('a cache folder that does not exist yet is made', () async {
      final nested = Directory('${cache.path}/not/yet');
      final files = await PracticeSampleFiles.copy(cacheDir: nested);
      expect(files.folder.existsSync(), isTrue);
    });

    test("sampleOf maps each copy's uri back; another uri is null", () async {
      final files = await PracticeSampleFiles.copy(cacheDir: cache);
      for (final sample in practiceSamples) {
        expect(files.sampleOf(files.uriOf(sample).toString()), sample);
      }
      expect(files.sampleOf('content://media/external/video/media/7'), isNull);
      expect(files.sampleOf('file:///somewhere/else/street.mp4'), isNull);
      expect(files.sampleOf(''), isNull);
      expect(files.sampleOf('not a uri %%'), isNull);
    });

    test(
      'posterOf a sample uri is its poster bytes; content://… is null',
      () async {
        final files = await PracticeSampleFiles.copy(cacheDir: cache);
        for (final sample in practiceSamples) {
          final bytes = await files.posterOf(files.uriOf(sample).toString());
          final bundled = await rootBundle.load(sample.posterAsset);
          expect(bytes, isNotNull, reason: sample.name);
          expect(bytes, Uint8List.sublistView(bundled), reason: sample.name);
        }
        expect(
          await files.posterOf('content://media/external/video/media/7'),
          isNull,
        );
      },
    );

    test('a missing asset: PracticeSamplesUnavailable, and no practice folder '
        'is left', () async {
      // The fourth clip is missing, so three copies are written first.
      final bundle = _GappedBundle('assets/practice/river.mp4');
      await expectLater(
        PracticeSampleFiles.copy(cacheDir: cache, bundle: bundle),
        throwsA(isA<PracticeSamplesUnavailable>()),
      );
      expect(
        Directory('${cache.path}/$practiceFolderName').existsSync(),
        isFalse,
      );
    });

    test('a cache that cannot be written to (here: a file where the folder '
        'should be) is PracticeSamplesUnavailable', () async {
      final notADirectory = File('${cache.path}/blocked')
        ..writeAsStringSync('x');
      await expectLater(
        PracticeSampleFiles.copy(cacheDir: Directory(notADirectory.path)),
        throwsA(isA<PracticeSamplesUnavailable>()),
      );
      expect(notADirectory.readAsStringSync(), 'x');
    });

    test(
      'sweep deletes a leftover practice folder and leaves its siblings',
      () async {
        File('${cache.path}/$practiceFolderName/street.mp4')
            .createSync(recursive: true);
        final sibling = File('${cache.path}/image_cache/keep.bin')
          ..createSync(recursive: true);
        await PracticeSampleFiles.sweep(cache);
        expect(
          Directory('${cache.path}/$practiceFolderName').existsSync(),
          isFalse,
        );
        expect(cache.existsSync(), isTrue);
        expect(sibling.existsSync(), isTrue);
      },
    );

    test('sweep with nothing left behind is harmless', () async {
      await PracticeSampleFiles.sweep(cache);
      await PracticeSampleFiles.sweep(Directory('${cache.path}/missing'));
      expect(cache.existsSync(), isTrue);
    });

    test('delete removes the folder; a second delete is harmless', () async {
      final files = await PracticeSampleFiles.copy(cacheDir: cache);
      await files.delete();
      expect(files.folder.existsSync(), isFalse);
      await files.delete();
      expect(cache.existsSync(), isTrue);
    });
  });

  test(
    'no file under lib/ but practice_samples.dart names assets/practice/',
    () {
      final offenders = <String>[];
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) {
          continue;
        }
        if (entity.path.endsWith('practice_guide/practice_samples.dart')) {
          continue;
        }
        if (entity.readAsStringSync().contains('assets/practice')) {
          offenders.add(entity.path);
        }
      }
      expect(offenders, isEmpty);
    },
  );
}
