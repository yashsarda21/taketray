import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/domain/rules/copy_file_names.dart';

CopyNameSource src(int id, DateTime at, [String ext = 'mp4']) =>
    CopyNameSource(clipId: id, localShotAt: at, extension: ext);

CopyNameSource photoSrc(int id, DateTime at, [String ext = 'jpg']) =>
    CopyNameSource(clipId: id, localShotAt: at, extension: ext, photo: true);

void main() {
  final shot = DateTime.utc(2026, 10, 12, 14, 32, 5);

  group('copyExtension', () {
    test('the display name wins when it is a known video extension', () {
      for (final e in ['mp4', 'mov', 'm4v', '3gp', 'mkv', 'webm']) {
        expect(copyExtension('clip.$e', 'video/avi'), e);
      }
    });

    test('the extension is lower-cased', () {
      expect(copyExtension('IMG_1.MOV', 'video/mp4'), 'mov');
      expect(copyExtension('a.Mp4', 'video/quicktime'), 'mp4');
    });

    test('the last dot counts', () {
      expect(copyExtension('a.mov.mp4', 'video/quicktime'), 'mp4');
      expect(copyExtension('my.trip.mov', 'video/mp4'), 'mov');
    });

    test('an unknown extension falls back to the MIME type', () {
      expect(copyExtension('a.xyz', 'video/quicktime'), 'mov');
      expect(copyExtension('a.avi', 'video/mp4'), 'mp4');
    });

    test('MIME mapping', () {
      expect(copyExtension('a', 'video/mp4'), 'mp4');
      expect(copyExtension('a', 'video/quicktime'), 'mov');
      expect(copyExtension('a', 'video/3gpp'), '3gp');
      expect(copyExtension('a', 'video/x-matroska'), 'mkv');
      expect(copyExtension('a', 'video/webm'), 'webm');
    });

    test('the MIME type is matched without regard to case', () {
      expect(copyExtension('a', 'Video/QuickTime'), 'mov');
    });

    test('an unknown MIME type gives mp4', () {
      expect(copyExtension('a', 'video/x-unknown'), 'mp4');
      expect(copyExtension('a', ''), 'mp4');
      expect(copyExtension('a.xyz', 'application/octet-stream'), 'mp4');
    });

    test('a name that starts with the dot is its extension', () {
      expect(copyExtension('.mov', 'video/mp4'), 'mov');
      expect(copyExtension('.xyz', 'video/quicktime'), 'mov');
    });

    test('no dot or a trailing dot falls back to the MIME type', () {
      expect(copyExtension('noext', 'video/quicktime'), 'mov');
      expect(copyExtension('trailing.', 'video/webm'), 'webm');
      expect(copyExtension('', 'video/3gpp'), '3gp');
    });
  });

  group('copyExtension for photos (D-205)', () {
    test('IMG_1.HEIC -> heic, a.jpeg -> jpeg, no name + image/png -> png, '
        'no name + image/x-foo -> jpg', () {
      expect(copyExtension('IMG_1.HEIC', 'image/heic'), 'heic');
      expect(copyExtension('a.jpeg', 'image/jpeg'), 'jpeg');
      expect(copyExtension('', 'image/png'), 'png');
      expect(copyExtension('noext', 'image/png'), 'png');
      expect(copyExtension('', 'image/x-foo'), 'jpg');
    });

    test('every known photo extension is kept, lower-cased, ahead of the '
        'type', () {
      for (final e in [
        'jpg',
        'jpeg',
        'heic',
        'heif',
        'png',
        'webp',
        'gif',
        'avif',
        'dng',
      ]) {
        expect(copyExtension('p.${e.toUpperCase()}', 'image/x-foo'), e);
      }
    });

    test('the type decides when the name has no known photo extension', () {
      expect(copyExtension('a.xyz', 'image/jpeg'), 'jpg');
      expect(copyExtension('a', 'image/heic'), 'heic');
      expect(copyExtension('a', 'image/heif'), 'heif');
      expect(copyExtension('a', 'image/png'), 'png');
      expect(copyExtension('a', 'image/webp'), 'webp');
      expect(copyExtension('a', 'image/gif'), 'gif');
      expect(copyExtension('a', 'image/avif'), 'avif');
      expect(copyExtension('a', 'Image/PNG'), 'png');
    });

    test('a picked photo with the stored type image/* is a jpg unless its '
        'name says more', () {
      expect(copyExtension('', 'image/*'), 'jpg');
      expect(copyExtension('x.webp', 'image/*'), 'webp');
    });

    test(
      'a video keeps its rule: x.jpg + video/mp4 -> mp4 (characterization)',
      () {
        expect(copyExtension('x.jpg', 'video/mp4'), 'mp4');
        expect(copyExtension('x.png', 'video/quicktime'), 'mov');
        expect(copyExtension('x.heic', ''), 'mp4');
      },
    );

    test('a photo name never gives a video extension', () {
      expect(copyExtension('x.mp4', 'image/jpeg'), 'jpg');
    });
  });

  group('copyFileNames', () {
    test('an empty list gives an empty map', () {
      expect(copyFileNames([], {}), <int, String>{});
    });

    test('names come from the fields as given', () {
      expect(copyFileNames([src(7, shot)], {}), {7: '2026-10-12_14-32-05.mp4'});
    });

    test('numbers are zero padded', () {
      expect(copyFileNames([src(1, DateTime.utc(2026, 1, 2, 3, 4, 5))], {}), {
        1: '2026-01-02_03-04-05.mp4',
      });
    });

    test('a local-zone DateTime is read by its fields too', () {
      expect(copyFileNames([src(1, DateTime(2026, 10, 12, 14, 32, 5))], {}), {
        1: '2026-10-12_14-32-05.mp4',
      });
    });

    test('the extension is used as given', () {
      expect(copyFileNames([src(1, shot, 'mov')], {}), {
        1: '2026-10-12_14-32-05.mov',
      });
    });

    test('two clips in one second get _2, a third _3, in order', () {
      expect(copyFileNames([src(5, shot), src(3, shot), src(9, shot)], {}), {
        5: '2026-10-12_14-32-05.mp4',
        3: '2026-10-12_14-32-05_2.mp4',
        9: '2026-10-12_14-32-05_3.mp4',
      });
    });

    test('sub-second differences do not matter', () {
      final a = DateTime.utc(2026, 10, 12, 14, 32, 5, 100);
      final b = DateTime.utc(2026, 10, 12, 14, 32, 5, 900);
      expect(copyFileNames([src(1, a), src(2, b)], {}), {
        1: '2026-10-12_14-32-05.mp4',
        2: '2026-10-12_14-32-05_2.mp4',
      });
    });

    test('a taken name blocks it, case-insensitively', () {
      expect(copyFileNames([src(1, shot)], {'2026-10-12_14-32-05.mp4'}), {
        1: '2026-10-12_14-32-05_2.mp4',
      });
      expect(copyFileNames([src(1, shot)], {'2026-10-12_14-32-05.MP4'}), {
        1: '2026-10-12_14-32-05_2.mp4',
      });
    });

    test('an upper-case extension still clashes with the same name', () {
      expect(copyFileNames([src(1, shot, 'MP4'), src(2, shot, 'MP4')], {}), {
        1: '2026-10-12_14-32-05.MP4',
        2: '2026-10-12_14-32-05_2.MP4',
      });
      expect(
        copyFileNames([src(1, shot, 'MP4')], {'2026-10-12_14-32-05.mp4'}),
        {1: '2026-10-12_14-32-05_2.MP4'},
      );
    });

    test('taken _2 is skipped too', () {
      expect(
        copyFileNames(
          [src(1, shot)],
          {'2026-10-12_14-32-05.mp4', '2026-10-12_14-32-05_2.mp4'},
        ),
        {1: '2026-10-12_14-32-05_3.mp4'},
      );
    });

    test('a taken _2 alone does not block the plain name', () {
      expect(copyFileNames([src(1, shot)], {'2026-10-12_14-32-05_2.mp4'}), {
        1: '2026-10-12_14-32-05.mp4',
      });
    });

    test('a clash with a taken name and an earlier clip both count', () {
      expect(
        copyFileNames(
          [src(1, shot), src(2, shot)],
          {'2026-10-12_14-32-05.mp4'},
        ),
        {1: '2026-10-12_14-32-05_2.mp4', 2: '2026-10-12_14-32-05_3.mp4'},
      );
    });

    test('the same stem with different extensions does not clash', () {
      expect(copyFileNames([src(1, shot), src(2, shot, 'mov')], {}), {
        1: '2026-10-12_14-32-05.mp4',
        2: '2026-10-12_14-32-05.mov',
      });
      expect(
        copyFileNames([src(1, shot, 'mov')], {'2026-10-12_14-32-05.mp4'}),
        {1: '2026-10-12_14-32-05.mov'},
      );
    });

    test('two videos in the same second with different extensions keep '
        "D-119's rule (characterization)", () {
      expect(copyFileNames([src(1, shot), src(2, shot, 'mov')], {}), {
        1: '2026-10-12_14-32-05.mp4',
        2: '2026-10-12_14-32-05.mov',
      });
    });

    test('a photo and a video in the same second: the later in shooting order '
        'takes _2 (R13-10)', () {
      expect(copyFileNames([src(1, shot), photoSrc(2, shot)], {}), {
        1: '2026-10-12_14-32-05.mp4',
        2: '2026-10-12_14-32-05_2.jpg',
      });
      expect(copyFileNames([photoSrc(1, shot), src(2, shot)], {}), {
        1: '2026-10-12_14-32-05.jpg',
        2: '2026-10-12_14-32-05_2.mp4',
      });
    });

    test('a photo and a video of the same second, then a second video: the '
        'photo still blocks the plain stem for the next one', () {
      expect(
        copyFileNames([
          src(1, shot),
          photoSrc(2, shot),
          src(3, shot, 'mov'),
        ], {}),
        {
          1: '2026-10-12_14-32-05.mp4',
          2: '2026-10-12_14-32-05_2.jpg',
          3: '2026-10-12_14-32-05_3.mov',
        },
      );
    });

    test('a photo with an mp4 and a mov in one second: each extra item has '
        'its own _n, so name order is shooting order (R13-10)', () {
      expect(
        copyFileNames([
          photoSrc(1, shot),
          src(2, shot),
          src(3, shot, 'mov'),
        ], {}),
        {
          1: '2026-10-12_14-32-05.jpg',
          2: '2026-10-12_14-32-05_2.mp4',
          3: '2026-10-12_14-32-05_3.mov',
        },
      );
      // The mov first: it must still sort after the mp4 that came earlier.
      expect(
        copyFileNames([
          photoSrc(1, shot),
          src(2, shot, 'mov'),
          src(3, shot),
        ], {}),
        {
          1: '2026-10-12_14-32-05.jpg',
          2: '2026-10-12_14-32-05_2.mov',
          3: '2026-10-12_14-32-05_3.mp4',
        },
      );
      // The photo in the middle or last of the second (R-1): every clip of
      // the second has its own _n, the videos before the photo included.
      expect(
        copyFileNames([
          src(1, shot),
          src(2, shot, 'mov'),
          photoSrc(3, shot),
          src(4, shot, 'm4v'),
        ], {}),
        {
          1: '2026-10-12_14-32-05.mp4',
          2: '2026-10-12_14-32-05_2.mov',
          3: '2026-10-12_14-32-05_3.jpg',
          4: '2026-10-12_14-32-05_4.m4v',
        },
      );
    });

    group('name order is shooting order wherever the photo is in the second '
        '(R-1)', () {
      // Sorting the names (as VN does) must give the shooting order.
      List<int> byName(List<CopyNameSource> sources) {
        final names = copyFileNames(sources, {});
        final ids = names.keys.toList()
          ..sort((a, b) => names[a]!.compareTo(names[b]!));
        return ids;
      }

      test('the photo first', () {
        final sources = [photoSrc(1, shot), src(2, shot), src(3, shot, 'mov')];
        expect(copyFileNames(sources, {}), {
          1: '2026-10-12_14-32-05.jpg',
          2: '2026-10-12_14-32-05_2.mp4',
          3: '2026-10-12_14-32-05_3.mov',
        });
        expect(byName(sources), [1, 2, 3]);
      });

      test('the photo in the middle', () {
        final sources = [src(1, shot), photoSrc(2, shot), src(3, shot, 'mov')];
        expect(copyFileNames(sources, {}), {
          1: '2026-10-12_14-32-05.mp4',
          2: '2026-10-12_14-32-05_2.jpg',
          3: '2026-10-12_14-32-05_3.mov',
        });
        expect(byName(sources), [1, 2, 3]);
      });

      test('the photo last (mp4, mov, photo)', () {
        final sources = [src(1, shot), src(2, shot, 'mov'), photoSrc(3, shot)];
        expect(copyFileNames(sources, {}), {
          1: '2026-10-12_14-32-05.mp4',
          2: '2026-10-12_14-32-05_2.mov',
          3: '2026-10-12_14-32-05_3.jpg',
        });
        expect(byName(sources), [1, 2, 3]);
      });

      test('a video then the photo last still names the photo _2', () {
        final sources = [src(1, shot), photoSrc(2, shot)];
        expect(copyFileNames(sources, {}), {
          1: '2026-10-12_14-32-05.mp4',
          2: '2026-10-12_14-32-05_2.jpg',
        });
        expect(byName(sources), [1, 2]);
      });
    });

    test('the same two videos without any photo keep both plain names '
        '(characterization)', () {
      expect(
        copyFileNames([src(1, shot), src(2, shot, 'mov'), src(3, shot)], {}),
        {
          1: '2026-10-12_14-32-05.mp4',
          2: '2026-10-12_14-32-05.mov',
          3: '2026-10-12_14-32-05_2.mp4',
        },
      );
    });

    test(
      'a photo in one second does not change the names of another second',
      () {
        final later = shot.add(const Duration(seconds: 1));
        expect(
          copyFileNames([
            photoSrc(1, shot),
            src(2, later),
            src(3, later, 'mov'),
          ], {}),
          {
            1: '2026-10-12_14-32-05.jpg',
            2: '2026-10-12_14-32-06.mp4',
            3: '2026-10-12_14-32-06.mov',
          },
        );
      },
    );

    test("add-later: a photo already in the folder makes the second's next "
        'videos take their own _n too', () {
      expect(
        copyFileNames(
          [src(1, shot), src(2, shot, 'mov')],
          {'2026-10-12_14-32-05.jpg'},
        ),
        {1: '2026-10-12_14-32-05_2.mp4', 2: '2026-10-12_14-32-05_3.mov'},
      );
      // The photo is the _2 copy of the second; the base is still its second.
      expect(
        copyFileNames(
          [src(1, shot, 'mov')],
          {'2026-10-12_14-32-05.mp4', '2026-10-12_14-32-05_2.jpg'},
        ),
        {1: '2026-10-12_14-32-05_3.mov'},
      );
    });

    test('two photos in a second with different extensions take _2', () {
      expect(
        copyFileNames([photoSrc(1, shot), photoSrc(2, shot, 'heic')], {}),
        {1: '2026-10-12_14-32-05.jpg', 2: '2026-10-12_14-32-05_2.heic'},
      );
    });

    test('a photo alone keeps the plain name, and another second is not '
        'affected', () {
      final later = shot.add(const Duration(seconds: 1));
      expect(copyFileNames([src(1, shot), photoSrc(2, later)], {}), {
        1: '2026-10-12_14-32-05.mp4',
        2: '2026-10-12_14-32-06.jpg',
      });
    });

    test('add-later: a photo in the same second as a copy already in the '
        'folder gets _2 (F18)', () {
      expect(copyFileNames([photoSrc(1, shot)], {'2026-10-12_14-32-05.mp4'}), {
        1: '2026-10-12_14-32-05_2.jpg',
      });
      expect(copyFileNames([photoSrc(1, shot)], {'2026-10-12_14-32-05.MP4'}), {
        1: '2026-10-12_14-32-05_2.jpg',
      });
    });

    test('add-later: a video in the same second as a photo already in the '
        'folder gets _2 (F18)', () {
      expect(copyFileNames([src(1, shot)], {'2026-10-12_14-32-05.jpg'}), {
        1: '2026-10-12_14-32-05_2.mp4',
      });
    });

    test('add-later: a photo skips every taken stem, _2 included, while a '
        'video of another extension passes a taken video-only stem', () {
      expect(
        copyFileNames(
          [photoSrc(1, shot)],
          {'2026-10-12_14-32-05.mp4', '2026-10-12_14-32-05_2.mov'},
        ),
        {1: '2026-10-12_14-32-05_3.jpg'},
      );
      expect(
        copyFileNames([src(1, shot, 'mov')], {'2026-10-12_14-32-05.mp4'}),
        {1: '2026-10-12_14-32-05.mov'},
      );
    });

    test('the repeated hour at a clock change never overwrites', () {
      // 01:30 happens twice on the day the clocks go back; both clips read
      // 01:30:00 on the wall clock.
      final first = DateTime.utc(2026, 10, 25, 1, 30);
      final second = DateTime.utc(2026, 10, 25, 1, 30);
      expect(copyFileNames([src(1, first), src(2, second)], {}), {
        1: '2026-10-25_01-30-00.mp4',
        2: '2026-10-25_01-30-00_2.mp4',
      });
    });

    test('a duplicate clip id is refused', () {
      expect(
        () => copyFileNames([src(1, shot), src(2, shot), src(1, shot)], {}),
        throwsArgumentError,
      );
      expect(
        () => copyFileNames([src(1, shot), src(1, shot)], {}),
        throwsArgumentError,
      );
    });

    test('distinct ids are accepted', () {
      expect(copyFileNames([src(1, shot), src(2, shot)], {}).length, 2);
    });

    test('the taken set is not changed', () {
      final taken = {'x.mp4'};
      copyFileNames([src(1, shot)], taken);
      expect(taken, {'x.mp4'});
    });
  });

  group('a burst of ten or more in one second (final review M-7)', () {
    /// [count] photos of one second, ids 1..count, in shooting order.
    List<CopyNameSource> burst(int count, {String ext = 'jpg'}) => [
      for (var i = 1; i <= count; i++) photoSrc(i, shot, ext),
    ];

    List<String> inNameOrder(Map<int, String> names) =>
        (names.entries.toList()
              ..sort((a, b) => a.value.toLowerCase().compareTo(b.value)))
            .map((e) => '${e.key}')
            .toList();

    test('ten photos in a second sort by name in shooting order: the '
        'numbers are two digits', () {
      final names = copyFileNames(burst(10), {});

      expect(names[1], '2026-10-12_14-32-05.jpg');
      expect(names[2], '2026-10-12_14-32-05_02.jpg');
      expect(names[9], '2026-10-12_14-32-05_09.jpg');
      expect(names[10], '2026-10-12_14-32-05_10.jpg');
      expect(inNameOrder(names), [for (var i = 1; i <= 10; i++) '$i']);
    });

    test('twelve mixed photos and videos in a second keep shooting order '
        'by name', () {
      final clips = [
        for (var i = 1; i <= 12; i++)
          if (i.isEven) src(i, shot) else photoSrc(i, shot),
      ];

      final names = copyFileNames(clips, {});

      expect(inNameOrder(names), [for (var i = 1; i <= 12; i++) '$i']);
      expect(names.values.toSet().length, 12);
    });

    test('nine in a second change no name: the numbers stay _2 to _9', () {
      final names = copyFileNames(burst(9), {});

      expect(names[2], '2026-10-12_14-32-05_2.jpg');
      expect(names[9], '2026-10-12_14-32-05_9.jpg');
    });

    test('the width is per second: a second of ten does not pad the next '
        'second of two', () {
      final next = DateTime.utc(2026, 10, 12, 14, 32, 6);
      final names = copyFileNames([
        ...burst(10),
        photoSrc(11, next),
        photoSrc(12, next),
      ], {});

      expect(names[10], '2026-10-12_14-32-05_10.jpg');
      expect(names[11], '2026-10-12_14-32-06.jpg');
      expect(names[12], '2026-10-12_14-32-06_2.jpg');
    });

    test('ten videos only, in a second, keep D-119 and are not padded', () {
      final names = copyFileNames([
        for (var i = 1; i <= 10; i++) src(i, shot),
      ], {});

      expect(names[2], '2026-10-12_14-32-05_2.mp4');
      expect(names[10], '2026-10-12_14-32-05_10.mp4');
    });
  });
}
