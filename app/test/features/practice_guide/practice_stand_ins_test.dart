import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:taketray/domain/models/clip_ref.dart';
import 'package:taketray/domain/models/copy_root.dart';
import 'package:taketray/domain/models/media.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/features/practice_guide/practice_samples.dart';
import 'package:taketray/features/practice_guide/practice_stand_ins.dart';
import 'package:taketray/platform/background_bridge.dart';
import 'package:taketray/platform/billing_bridge.dart';
import 'package:taketray/platform/copy_bridge.dart';
import 'package:taketray/platform/editors_bridge.dart';
import 'package:taketray/platform/files_bridge.dart';

import '../../support/fake_editors_bridge.dart';
import '../../support/fake_media_bridge.dart';

/// The practice run's bridge stand-ins (Phase 14, D-219): what each answers,
/// and that nothing they refuse reaches the phone.
void main() {
  late Directory cache;
  late PracticeSampleFiles files;

  setUp(() async {
    cache = Directory.systemTemp.createTempSync('practice_stand_ins_test');
    files = await PracticeSampleFiles.copy(cacheDir: cache);
  });

  tearDown(() {
    if (cache.existsSync()) cache.deleteSync(recursive: true);
  });

  String uriOf(PracticeSample sample) => files.uriOf(sample).toString();

  test(
    'media: access full without asking; camera, pickers and settings refused '
    'and recorded',
    () async {
      final real = FakeMediaBridge();
      final media = PracticeMediaBridge(real, files);

      final report = await media.accessReport();
      final asked = await media.requestAccess();
      expect(report.level, MediaAccessLevel.full);
      expect(asked.level, MediaAccessLevel.full);
      expect(await media.openVideoCamera(), isFalse);
      expect(await media.pickVideos(), isEmpty);
      expect(await media.pickPhotos(), isEmpty);
      await media.openAppSettings();

      expect(media.refused, [
        'openVideoCamera',
        'pickVideos',
        'pickPhotos',
        'openAppSettings',
      ]);
      // Not one of them, not even the access read, reached the phone.
      expect(real.calls, isEmpty);

      // The media library is empty in practice.
      expect(await media.volumes(), isEmpty);
      expect(await media.videoFolders(), isEmpty);
      expect(
        await media.videosAddedAfter('external_primary', 0, [], 9),
        isEmpty,
      );
      expect(await media.videosByIds('external_primary', [1]), isEmpty);
      expect(await media.allVideos('external_primary'), isEmpty);
      expect(await media.videosShotSince('external_primary', [], 0), isEmpty);
      expect(
        await media.videosInFolder('external_primary', 'DCIM', 9, 0),
        isEmpty,
      );
      expect(await media.thumbnail('external_primary', 1, 9, 9), isNull);
      expect(await media.photoStill(uriOf(practiceSamples.first), 9), isNull);
      expect(await media.pendingZoneChanges(), isEmpty);
      await media.clearZoneChangesUpTo(1);
      await media.releaseUris([uriOf(practiceSamples.first)]);
      expect(real.calls, isEmpty);

      // The zone reads are the phone's own, read only.
      real.currentZone = 'Asia/Kolkata';
      expect(await media.currentZoneId(), 'Asia/Kolkata');
      await media.zoneOffsetsMs(['Asia/Kolkata'], [0]);
      expect(real.calls, ['currentZoneId', 'zoneOffsetsMs']);
    },
  );

  test(
    'media: thumbnailOfUri of a sample is its poster; readableUris keeps only '
    'existing sample copies',
    () async {
      final media = PracticeMediaBridge(FakeMediaBridge(), files);
      final street = practiceSamples.first;
      final poster = await files.posterOf(uriOf(street));

      expect(await media.thumbnailOfUri(uriOf(street), 96, 96), poster);
      expect(poster, isNotNull);
      expect(
        await media.thumbnailOfUri('content://media/external/video/1', 9, 9),
        isNull,
      );

      final all = [for (final s in practiceSamples) uriOf(s)];
      expect(await media.persistedUris(), unorderedEquals(all));
      // A copy that is gone is not readable; nor is anything not a sample.
      File.fromUri(files.uriOf(practiceSamples[1])).deleteSync();
      expect(
        await media.readableUris([...all, 'content://media/external/video/7']),
        [all[0], all[2], all[3], all[4]],
      );
      expect(media.refused, isEmpty);
    },
  );

  test("editors: apps is the real bridge's answer; sendTo and shareWithChooser "
      'refused, nothing reaches the real bridge', () async {
    final real = FakeEditorsBridge()
      ..installed = {'com.lemon.lvoverseas': true};
    final editors = PracticeEditorsBridge(real);
    const clips = [ClipRef(pickerUri: 'file:///x.mp4', mimeType: 'video/mp4')];

    final apps = await editors.apps([
      'com.lemon.lvoverseas',
      'com.vn',
    ], iconPx: 48);
    expect([for (final a in apps) a.installed], [true, false]);
    expect(real.calls, ['apps']);

    expect(
      await editors.sendTo('com.lemon.lvoverseas', clips),
      SendResult.failed,
    );
    expect(await editors.shareWithChooser(clips, 'Share'), isFalse);
    expect(await editors.openApp('com.lemon.lvoverseas'), isFalse);
    expect(await editors.openStoreListing('com.vn'), isFalse);
    expect(await editors.freeBytes(), 0);
    expect(await editors.copyFolderNames(), isEmpty);
    expect(await editors.existingCopies(const []), isEmpty);
    expect(await editors.deleteCopies(const []), const DeleteReport());
    expect(await editors.filesInCopyFolders(), isEmpty);
    expect(await editors.requestDelete(const []), isFalse);

    expect(editors.refused, [
      'sendTo',
      'shareWithChooser',
      'openApp',
      'openStoreListing',
      'freeBytes',
      'copyFolderNames',
      'existingCopies',
      'deleteCopies',
      'filesInCopyFolders',
      'requestDelete',
    ]);
    expect(real.calls, ['apps']);
    expect(real.sent, isEmpty);
    expect(real.chooserShares, isEmpty);
  });

  test('background: writeState and clearNewClipsNotification reach nothing; '
      'requestNotificationAccess refused', () async {
    final background = PracticeBackgroundBridge();

    await background.writeState(
      const BackgroundState(
        shootingOn: true,
        since: null,
        baselines: {},
        watchedFolders: [],
        waitingShots: [],
        eveningEnabled: true,
        eveningMinutes: 1200,
        stillReminderEnabled: true,
        stillAnswered: false,
      ),
    );
    await background.clearNewClipsNotification();
    await background.clearShadeAction(DateTime.utc(2026));
    expect(await background.pendingShadeAction(), isNull);
    expect(background.refused, isEmpty);

    expect((await background.notificationAccess()).granted, isTrue);
    expect((await background.requestNotificationAccess()).granted, isTrue);
    await background.openNotificationSettings();
    expect(await background.openBatterySettings(), isFalse);
    expect(await background.phoneMaker(), '');
    expect(await background.launchActions.isEmpty, isTrue);

    expect(background.refused, [
      'requestNotificationAccess',
      'openNotificationSettings',
      'openBatterySettings',
      'phoneMaker',
    ]);
  });

  test('a refusal logs the method name only and never throws', () async {
    final records = <LogRecord>[];
    final sub = Logger.root.onRecord.listen(records.add);
    addTearDown(sub.cancel);
    const secret = 'file:///data/user/0/app.taketray/cache/practice/street.mp4';

    final media = PracticeMediaBridge(FakeMediaBridge(), files);
    final copy = PracticeCopyBridge();
    final filesBridge = PracticeFilesBridge();
    final links = PracticeLinksBridge();
    final share = PracticeShareBridge();

    await media.openVideoCamera();
    expect(await copy.current(), isNull);
    expect(await copy.changes.isEmpty, isTrue);
    await copy.start(
      const CopyRequest(jobId: '1-1', reelId: 1, folderName: secret, items: []),
    );
    expect(await copy.cancel(secret), isNull);
    await copy.resume(secret);
    await copy.clear(secret);
    expect(await copy.ownRowsIn(CopyRoot.movies, secret), isEmpty);
    expect(await copy.deletePendingIn(CopyRoot.movies, secret), 0);
    await copy.keepScreenOn(true);
    await filesBridge.shareFile(secret, 'text/plain', secret, secret);
    expect(
      await filesBridge.saveDocument(secret, 'text/plain', secret),
      isNull,
    );
    expect(await filesBridge.openDocument(['text/plain'], 9), isNull);
    expect(await filesBridge.pickFolder(), isNull);
    expect(
      await filesBridge.appInfo(),
      const AppInfo(versionName: '', androidRelease: ''),
    );
    expect(await links.openLink(secret), isFalse);
    expect(await share.sharedText(), isNull);
    expect(await share.finish(), isFalse);
    expect(await share.openReel(3), isFalse);

    expect(copy.refused, [
      'start',
      'cancel',
      'resume',
      'clear',
      'ownRowsIn',
      'deletePendingIn',
      'keepScreenOn',
    ]);
    expect(filesBridge.refused, [
      'shareFile',
      'saveDocument',
      'openDocument',
      'pickFolder',
      'appInfo',
    ]);
    expect(links.refused, ['openLink']);
    expect(share.refused, ['sharedText', 'finish', 'openReel']);

    final lines = [for (final r in records) r.message];
    expect(lines, [
      'Practice refused openVideoCamera',
      for (final m in copy.refused) 'Practice refused $m',
      for (final m in filesBridge.refused) 'Practice refused $m',
      'Practice refused openLink',
      for (final m in share.refused) 'Practice refused $m',
    ]);
    for (final record in records) {
      expect(record.message, isNot(contains('/')));
      expect(record.error, isNull);
    }
  });

  test('the billing stand-in answers unavailable to everything and records '
      'each call; Play never changes anything (R15-14)', () async {
    final billing = PracticeBillingBridge();

    final products = await billing.products();
    final purchases = await billing.purchases();
    final bought = await billing.buy(PlanProduct.yearly, offerId: 'launch');

    expect(products.status, BillingStatus.unavailable);
    expect(products.products, isEmpty);
    for (final answer in [purchases, bought]) {
      expect(answer.status, BillingStatus.unavailable);
      expect(answer.purchases, isEmpty);
    }
    expect(await billing.changes.isEmpty, isTrue);
    expect(billing.refused, ['products', 'purchases', 'buy']);
  });
}
