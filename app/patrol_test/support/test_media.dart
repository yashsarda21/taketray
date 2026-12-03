import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/data/repositories/settings_repository.dart';
import 'package:taketray/domain/models/app_settings.dart';
import 'package:taketray/domain/models/clip.dart';
import 'package:taketray/domain/models/media.dart';
import 'package:taketray/domain/rules/media_clip.dart';
import 'package:taketray/platform/media_bridge.dart';

import '../fixtures/test_video.dart';

/// The folder the test videos live in. Nothing else is ever put there, and
/// nothing outside it is ever deleted (D-77).
const String testFolder = 'Movies/TakeTray Test';

/// The folder the test photos live in (D-209), in the Images collection. Like
/// [testFolder], nothing else is ever put there, and nothing outside it is
/// ever deleted. It is not TakeTray Dev's copy folder, `Pictures/TakeTray/`.
const String testPhotoFolder = 'Pictures/TakeTray Test';

/// The size of a test photo (`TestMedia.PHOTO_WIDTH` and `PHOTO_HEIGHT` in
/// `TestMedia.kt`): a small portrait JPEG of one plain colour.
const int testPhotoWidth = 96;
const int testPhotoHeight = 128;

/// The name the clip of a test photo carries (the copy keeps its `.jpg`).
const String _testPhotoDisplayName = 'taketray-test-photo.jpg';

/// The one sub-folder of [testFolder] the hook accepts, where WhatsApp keeps
/// the videos it sent. Add videos hides it (D-111).
const String testSentFolder = 'Movies/TakeTray Test/WhatsApp/Sent';

/// Makes the app watch only [testFolder], so no query it makes ever names a
/// folder with the owner's videos. Returns a function that puts the settings
/// back as they were; call it at the end of the test body.
///
/// It is not a tear-down: by the time tear-downs run, the app has closed its
/// database (seen on the S24, 2026-10-31). Without the restore, TakeTray Dev
/// kept watching only the test folder after a Patrol run, because its data
/// survives the reinstall of the normal debug build, and "Add earlier videos"
/// then found nothing in the camera folder (owner report, 2026-10-31). A run
/// that fails half way skips the restore, so after any Patrol run TakeTray
/// Dev's data is also cleared (`docs/dev-setup.md`, "After a Patrol run").
Future<Future<void> Function()> watchOnlyTestFolder(
  SettingsRepository settings,
) async {
  final before = await settings.load();
  await settings.save(const AppSettings(watchedFolders: [testFolder]));
  return () => settings.save(before);
}

/// Test videos and photos in the phone's media library, through the
/// debug-only channel `app.taketray/test_media` (`DebugHooks.kt`, D-77, D-209).
///
/// Use [TestMedia.start] at the top of a test: it removes what a crashed run
/// left behind, and registers a tear-down that removes every video and photo
/// this test inserted, even when the test fails.
///
/// The files belong to TakeTray Dev, so the phone asks nothing when they are
/// deleted. A name or path is never printed: failures name the method only.
class TestMedia {
  TestMedia._(this._channel);

  /// For the unit test of the clean-up loop: a [TestMedia] on another channel.
  @visibleForTesting
  TestMedia.withChannel(MethodChannel channel) : this._(channel);

  /// The name of the debug-only channel (`DebugHooks.kt`).
  static const String channelName = 'app.taketray/test_media';

  final MethodChannel _channel;

  final List<InsertedVideo> _inserted = [];
  final List<InsertedPhoto> _insertedPhotos = [];
  var _count = 0;

  /// The videos this test inserted and has not deleted.
  List<InsertedVideo> get inserted => List.unmodifiable(_inserted);

  /// The photos this test inserted and has not deleted.
  List<InsertedPhoto> get insertedPhotos => List.unmodifiable(_insertedPhotos);

  /// Deletes what an earlier crashed run left in the test folders (only rows
  /// TakeTray Dev owns), fails if the folder holds a file it does not own, and
  /// registers the tear-down that deletes everything this test inserts.
  static Future<TestMedia> start({
    MethodChannel channel = const MethodChannel(channelName),
  }) async {
    final media = TestMedia._(channel);
    addTearDown(media.cleanUp);
    final left = await channel.invokeMapMethod<String, int>('deleteLeftovers');
    // A count only (D-10): how many a crashed run left, 0 on a clean phone.
    final refused = left?['refused'] ?? -1;
    debugPrint(
      'test media leftovers removed: ${left?['deleted'] ?? -1}, '
      'rows of other packages: $refused',
    );
    if (refused != 0) {
      throw TestFailure(
        'The test folder holds $refused file(s) that TakeTray Dev does not '
        'own, so the tests cannot start from an empty folder. They may be '
        'left over from before TakeTray Dev was reinstalled: delete the '
        'folder in a file manager.',
      );
    }
    return media;
  }

  /// Puts the test video into the test folder, published (not pending), as
  /// `taketray-test-N.mp4`. With [inWhatsAppSent] it goes into the test
  /// folder's `WhatsApp/Sent/` sub-folder instead (the one sub-folder the hook
  /// accepts), for the test that checks Add videos hides a Sent folder.
  Future<InsertedVideo> insert({bool inWhatsAppSent = false}) async {
    final reply = await _channel.invokeMapMethod<String, Object?>(
      'insertVideo',
      {
        'bytes': testVideoBytes,
        'displayName': 'taketray-test-${++_count}.mp4',
        'inWhatsAppSent': inWhatsAppSent,
      },
    );
    final video = InsertedVideo(
      volumeName: reply!['volumeName']! as String,
      mediaStoreId: (reply['mediaStoreId']! as num).toInt(),
    );
    _inserted.add(video);
    return video;
  }

  /// Puts [count] test videos into the test folder, one after the other (each
  /// one a separate row, named `taketray-test-N.mp4`), and returns them in
  /// the order they were made. Every one is registered for the tear-down, as
  /// [insert] does.
  Future<List<InsertedVideo>> insertMany(int count) async {
    final made = <InsertedVideo>[];
    for (var i = 0; i < count; i++) {
      made.add(await insert());
    }
    return made;
  }

  /// Puts [count] test videos into the test folder like [insertMany], but
  /// waits [gap] before each one after the first. MediaStore gives a test
  /// video no date taken on some phones (the S24), and DATE_ADDED has whole
  /// seconds, so only videos made more than a second apart carry different
  /// times. For a flow that needs the videos in a known order by time.
  Future<List<InsertedVideo>> insertSpaced(
    int count, {
    Duration gap = const Duration(milliseconds: 1100),
  }) async {
    final made = <InsertedVideo>[];
    for (var i = 0; i < count; i++) {
      if (i > 0) {
        await Future<void>.delayed(gap);
      }
      made.add(await insert());
    }
    return made;
  }

  /// Puts a small JPEG (a plain colour, [testPhotoWidth] x [testPhotoHeight])
  /// into `Pictures/TakeTray Test/`, published, with the date taken
  /// [takenAt] (D-209). Registered for the tear-down.
  ///
  /// The reply names the row and its content address. The address is what a
  /// picker clip holds, so the flows add the photo to a reel without driving
  /// Android's picker. A reply with no row is a [TestFailure] that names no
  /// address (D-10).
  Future<InsertedPhoto> insertPhoto({required DateTime takenAt}) async {
    final reply = await _channel.invokeMapMethod<String, Object?>(
      'insertPhoto',
      {'takenAtMs': takenAt.millisecondsSinceEpoch},
    );
    final id = reply?['mediaStoreId'];
    final uri = reply?['contentUri'];
    if (id is! num || uri is! String || uri.isEmpty) {
      throw TestFailure('The test photo hook made no photo row');
    }
    final photo = InsertedPhoto(
      mediaStoreId: id.toInt(),
      contentUri: uri,
      takenAt: takenAt.toUtc(),
    );
    _insertedPhotos.add(photo);
    return photo;
  }

  /// Deletes [photo] from the phone; false if it was gone already.
  Future<bool> deletePhoto(InsertedPhoto photo) async {
    final deleted = await _channel.invokeMethod<bool>('deletePhoto', {
      'mediaStoreId': photo.mediaStoreId,
    });
    _insertedPhotos.remove(photo);
    return deleted ?? false;
  }

  /// Deletes [video] from the phone; false if it was gone already.
  Future<bool> delete(InsertedVideo video) async {
    final deleted = await _channel.invokeMethod<bool>('deleteVideo', {
      'mediaStoreId': video.mediaStoreId,
    });
    _inserted.remove(video);
    return deleted ?? false;
  }

  /// Deletes every video and photo this test inserted that is still there.
  /// Registered as a tear-down by [start]; safe to call twice.
  ///
  /// One failing delete does not stop the others: each is tried, then
  /// `deleteLeftovers` is called as a fallback (it removes this app's own rows
  /// in the test folders only), and the first error is rethrown at the end.
  Future<void> cleanUp() async {
    Object? firstError;
    StackTrace? firstStack;
    void remember(Object error, StackTrace stack) {
      firstError ??= error;
      firstStack ??= stack;
    }

    for (final video in List.of(_inserted)) {
      try {
        await delete(video);
      } on Object catch (error, stack) {
        remember(error, stack);
      }
    }
    for (final photo in List.of(_insertedPhotos)) {
      try {
        await deletePhoto(photo);
      } on Object catch (error, stack) {
        remember(error, stack);
      }
    }
    try {
      await _channel.invokeMapMethod<String, int>('deleteLeftovers');
    } on Object catch (error, stack) {
      remember(error, stack);
    }
    final error = firstError;
    if (error != null) Error.throwWithStackTrace(error, firstStack!);
  }
}

/// A video [TestMedia.insert] made.
class InsertedVideo {
  InsertedVideo({required this.volumeName, required this.mediaStoreId});

  final String volumeName;
  final int mediaStoreId;
}

/// A photo [TestMedia.insertPhoto] made: its row, its content [contentUri] (an
/// Images-collection address, the one a picker clip would hold) and the date
/// taken it was made with (UTC).
class InsertedPhoto {
  InsertedPhoto({
    required this.mediaStoreId,
    required this.contentUri,
    required this.takenAt,
  });

  final int mediaStoreId;

  /// Never printed: an address is not logged (D-10).
  final String contentUri;

  final DateTime takenAt;
}

/// The clip to save for [photo] in a reel: a picker clip whose address is the
/// photo's own, built by the app's own rule for a picked photo
/// (`newClipFromPickedPhoto`, D-198), so it is shot at [InsertedPhoto.takenAt]
/// (while that is not after [now] plus a day), has no length and an image
/// type. No picker is driven: it lists the owner's photos (D-115).
///
/// The size is 0, "the provider gave none" (the app reads no size of a picker
/// clip but for its thumbnail's name).
NewClip photoClipOf(InsertedPhoto photo, {required DateTime now}) =>
    newClipFromPickedPhoto(
      PickedVideo(
        uri: photo.contentUri,
        sizeBytes: 0,
        displayName: _testPhotoDisplayName,
        persisted: true,
        dateTakenMs: photo.takenAt.millisecondsSinceEpoch,
        width: testPhotoWidth,
        height: testPhotoHeight,
        mimeType: 'image/jpeg',
      ),
      now: now,
      zoneId: null,
    );

/// What the bridge says about [video] right now: its row, or null if the
/// phone has no such video.
Future<MediaVideo?> rowOf(MediaBridge bridge, InsertedVideo video) async {
  final rows = await bridge.videosByIds(video.volumeName, [video.mediaStoreId]);
  return rows.isEmpty ? null : rows.single;
}
