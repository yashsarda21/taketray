import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/domain/models/enums.dart';
import 'package:taketray/domain/rules/photo_clip.dart';

import '../../patrol_test/support/test_media.dart';

/// The clean-up of the on-device tests' helper (patrol_test/support): it must
/// try to delete every video it inserted, however many deletes fail.
void main() {
  const channel = MethodChannel('test/test_media_fake');
  late List<String> calls;
  late int nextId;
  late Set<int> failingDeletes;
  late int refusedLeftovers;
  late List<Object?> sentFlags;
  late List<Object?> photoTimes;
  late Set<int> failingPhotoDeletes;
  late Object? insertPhotoReply;

  setUp(() {
    photoTimes = [];
    failingPhotoDeletes = {};
    insertPhotoReply = null;
    calls = [];
    nextId = 1;
    failingDeletes = {};
    refusedLeftovers = 0;
    sentFlags = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case 'insertVideo':
              calls.add('insert');
              sentFlags.add((call.arguments as Map)['inWhatsAppSent']);
              return {
                'volumeName': 'external_primary',
                'mediaStoreId': nextId++,
              };
            case 'deleteVideo':
              final id = (call.arguments as Map)['mediaStoreId'] as int;
              calls.add('delete $id');
              if (failingDeletes.contains(id)) {
                throw PlatformException(code: 'native-error');
              }
              return true;
            case 'insertPhoto':
              calls.add('insert photo');
              photoTimes.add((call.arguments as Map)['takenAtMs']);
              if (insertPhotoReply != null) return insertPhotoReply;
              final id = nextId++;
              return {
                'volumeName': 'external_primary',
                'mediaStoreId': id,
                'contentUri':
                    'content://media/external_primary/images/media/$id',
              };
            case 'deletePhoto':
              final id = (call.arguments as Map)['mediaStoreId'] as int;
              calls.add('delete photo $id');
              if (failingPhotoDeletes.contains(id)) {
                throw PlatformException(code: 'native-error');
              }
              return true;
            case 'deleteLeftovers':
              calls.add('leftovers');
              return {'deleted': 0, 'refused': refusedLeftovers};
          }
          throw MissingPluginException();
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test(
    'cleanUp deletes every inserted video, then asks for leftovers',
    () async {
      final media = TestMedia.withChannel(channel);
      for (var i = 0; i < 3; i++) {
        await media.insert();
      }
      calls.clear();

      await media.cleanUp();

      expect(calls, ['delete 1', 'delete 2', 'delete 3', 'leftovers']);
      expect(media.inserted, isEmpty);
    },
  );

  test('the second of three deletes fails: all three are tried, the '
      'leftovers fallback runs and the first error is rethrown', () async {
    final media = TestMedia.withChannel(channel);
    for (var i = 0; i < 3; i++) {
      await media.insert();
    }
    calls.clear();
    failingDeletes = {2};

    await expectLater(media.cleanUp(), throwsA(isA<PlatformException>()));

    expect(calls, ['delete 1', 'delete 2', 'delete 3', 'leftovers']);
    // The failed one is still listed: a second cleanUp tries it again.
    expect(media.inserted.map((v) => v.mediaStoreId), [2]);
    failingDeletes = {};
    calls.clear();
    await media.cleanUp();
    expect(calls, ['delete 2', 'leftovers']);
  });

  test(
    'the first error is the one rethrown when several deletes fail',
    () async {
      final media = TestMedia.withChannel(channel);
      for (var i = 0; i < 3; i++) {
        await media.insert();
      }
      calls.clear();
      failingDeletes = {1, 3};

      Object? error;
      try {
        await media.cleanUp();
      } on Object catch (e) {
        error = e;
      }

      expect(error, isA<PlatformException>());
      expect(calls, ['delete 1', 'delete 2', 'delete 3', 'leftovers']);
      expect(media.inserted.map((v) => v.mediaStoreId), [1, 3]);
    },
  );

  test('insert says whether the video goes into WhatsApp/Sent, and only '
      'then', () async {
    final media = TestMedia.withChannel(channel);
    await media.insert();
    await media.insert(inWhatsAppSent: true);
    await media.insert();

    expect(sentFlags, [false, true, false]);
    // Both kinds are registered for the clean-up.
    expect(media.inserted, hasLength(3));
  });

  test(
    'start fails when the folder holds a file this app does not own',
    () async {
      refusedLeftovers = 2;
      await expectLater(
        TestMedia.start(channel: channel),
        throwsA(isA<TestFailure>()),
      );
    },
  );

  group('photos (D-209)', () {
    final takenAt = DateTime.utc(2026, 11, 30, 9, 15, 30, 250);

    test('insertPhoto sends the time in milliseconds and answers the row id '
        'and address', () async {
      final media = TestMedia.withChannel(channel);

      final photo = await media.insertPhoto(takenAt: takenAt);

      expect(photoTimes, [takenAt.millisecondsSinceEpoch]);
      expect(photo.mediaStoreId, 1);
      expect(
        photo.contentUri,
        'content://media/external_primary/images/media/1',
      );
      expect(photo.takenAt, takenAt);
      expect(media.insertedPhotos, [photo]);
      // Videos and photos are listed apart: `inserted` is the videos'.
      expect(media.inserted, isEmpty);
    });

    test('a local time is sent as the same instant', () async {
      final media = TestMedia.withChannel(channel);
      final local = DateTime(2026, 11, 30, 9, 15, 30, 250);

      await media.insertPhoto(takenAt: local);

      expect(photoTimes, [local.millisecondsSinceEpoch]);
    });

    test('insertPhoto fails clearly when the hook answers nothing', () async {
      final media = TestMedia.withChannel(channel);
      insertPhotoReply = const <String, Object?>{};

      await expectLater(
        media.insertPhoto(takenAt: takenAt),
        throwsA(isA<TestFailure>()),
      );
      expect(media.insertedPhotos, isEmpty, reason: 'nothing is registered');
    });

    test('cleanUp deletes every inserted photo and video, then asks for '
        'leftovers', () async {
      final media = TestMedia.withChannel(channel);
      await media.insert();
      await media.insertPhoto(takenAt: takenAt);
      await media.insertPhoto(takenAt: takenAt);
      calls.clear();

      await media.cleanUp();

      expect(calls, [
        'delete 1',
        'delete photo 2',
        'delete photo 3',
        'leftovers',
      ]);
      expect(media.inserted, isEmpty);
      expect(media.insertedPhotos, isEmpty);
    });

    test('the first of two photo deletes fails: the other, the video and '
        'the leftovers are still tried, and the error is rethrown', () async {
      final media = TestMedia.withChannel(channel);
      await media.insert();
      await media.insertPhoto(takenAt: takenAt);
      await media.insertPhoto(takenAt: takenAt);
      calls.clear();
      failingPhotoDeletes = {2};

      await expectLater(media.cleanUp(), throwsA(isA<PlatformException>()));

      expect(calls, [
        'delete 1',
        'delete photo 2',
        'delete photo 3',
        'leftovers',
      ]);
      expect(media.insertedPhotos.map((p) => p.mediaStoreId), [2]);
    });

    test('deletePhoto removes it from the list, and a photo is deleted '
        'through deletePhoto, never deleteVideo', () async {
      final media = TestMedia.withChannel(channel);
      final photo = await media.insertPhoto(takenAt: takenAt);
      calls.clear();

      expect(await media.deletePhoto(photo), isTrue);

      expect(calls, ['delete photo 1']);
      expect(media.insertedPhotos, isEmpty);
    });

    test('the test photo folder is Pictures/TakeTray Test, beside the video '
        'folder Movies/TakeTray Test', () {
      expect(testPhotoFolder, 'Pictures/TakeTray Test');
      expect(testFolder, 'Movies/TakeTray Test');
    });

    test('photoClipOf: a picker clip at the own address of the photo, an '
        'image type, no length, shot at its time', () async {
      final media = TestMedia.withChannel(channel);
      final photo = await media.insertPhoto(takenAt: takenAt);

      final clip = photoClipOf(photo, now: DateTime.utc(2026, 11, 30, 10));

      expect(clip.source, ClipSource.picker);
      expect(clip.pickerUri, photo.contentUri);
      expect(clip.mediaStoreId, isNull, reason: 'never a Video address');
      expect(isPhotoMimeType(clip.mimeType), isTrue);
      expect(clip.fingerprint.durationMs, 0);
      expect(clip.fingerprint.dateTakenUtc, takenAt);
      expect(clip.fingerprint.dateTakenUtc.isUtc, isTrue);
      expect(clip.width, testPhotoWidth);
      expect(clip.height, testPhotoHeight);
      expect(clip.height, greaterThan(clip.width), reason: 'portrait');
      expect(clip.fingerprint.displayName, endsWith('.jpg'));
    });

    test('photoClipOf is given the phone clock: a time more than a day '
        'after it is not used (R13-3), the clock is', () async {
      final media = TestMedia.withChannel(channel);
      final photo = await media.insertPhoto(takenAt: takenAt);

      // The phone's clock is two days before the photo: the shooting date
      // rule treats it as not plausible and uses the clock (R13-3). The flow
      // never does this; it pins that `now` is what the rule is given.
      final clip = photoClipOf(
        photo,
        now: takenAt.subtract(const Duration(days: 2)),
      );

      expect(
        clip.fingerprint.dateTakenUtc,
        takenAt.subtract(const Duration(days: 2)),
      );
    });
  });
}
