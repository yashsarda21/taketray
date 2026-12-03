import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/domain/rules/free_week.dart';
import 'package:taketray/l10n/gen/app_localizations_en.dart';

import '../../support/billing_api_fields.dart';

/// Each claim the Terms and Privacy pages make that code makes true (D-233),
/// pinned to that code by reading the repository's own files, so the page
/// cannot stay while the code changes under it. `flutter test` runs in `app/`.
///
/// Phase 11 reuses the same text for the Play listing and the website, so a
/// claim that stops being true fails here before the words go anywhere.
final _l10n = AppLocalizationsEn();

String _read(String path) => File(path).readAsStringSync();

const _manifestPath = 'android/app/src/main/AndroidManifest.xml';
const _releaseCheckPath = '../tool/check_release_permissions';

/// The words of the bash array [name] in the release check, one per line.
List<String> _releaseCheckArray(String name) {
  final body = RegExp(
    '^$name=\\((.*?)^\\)',
    multiLine: true,
    dotAll: true,
  ).firstMatch(_read(_releaseCheckPath))?.group(1);
  expect(body, isNotNull, reason: '$name is not in the release check');
  return [
    for (final line in body!.split('\n'))
      if (line.trim().isNotEmpty && !line.trim().startsWith('#')) line.trim(),
  ];
}

/// The `<uses-permission>` tags of the main manifest: name and whether the
/// tag removes the permission (`tools:node="remove"`).
List<({String name, bool removed})> _manifestPermissions() => [
  for (final tag in RegExp(
    r'<uses-permission\b[^>]*>',
    dotAll: true,
  ).allMatches(_read(_manifestPath)).map((m) => m.group(0)!))
    (
      name: RegExp('android:name="([^"]+)"').firstMatch(tag)!.group(1)!,
      removed: tag.contains('tools:node="remove"'),
    ),
];

/// The top-level package names under `dependencies:` of [pubspec].
List<String> _dependencies(String pubspec) {
  final section = RegExp(
    r'^dependencies:\n((?:(?:  .*)?\n)*)',
    multiLine: true,
  ).firstMatch(pubspec)!.group(1)!;
  return [
    for (final m in RegExp(
      '^  ([a-z_0-9]+):',
      multiLine: true,
    ).allMatches(section))
      m.group(1)!,
  ];
}

void main() {
  test('"No internet": the main manifest removes INTERNET and the release '
      'check forbids it', () {
    final internet = _manifestPermissions().where(
      (p) => p.name == 'android.permission.INTERNET',
    );
    // Declared (so a plugin's merge is overridden), and only to remove it.
    expect(internet, isNotEmpty);
    expect(internet.every((p) => p.removed), isTrue);
    expect(
      _releaseCheckArray('FORBIDDEN_PERMISSIONS'),
      contains('android.permission.INTERNET'),
    );
    // The page says so in these words.
    expect(_l10n.privacyInternetBody, contains('no internet permission'));
  });

  test('"Everything stays on your phone": allowBackup is false and no backup '
      'domain is included', () {
    expect(_read(_manifestPath), contains('android:allowBackup="false"'));
    // The release check fails a build whose merged manifest says otherwise.
    expect(
      _read(_releaseCheckPath),
      contains(r'"$(app_attr allowBackup)" != "false"'),
    );
    const domains = ['root', 'file', 'database', 'sharedpref', 'external'];
    for (final path in [
      'android/app/src/main/res/xml/backup_rules.xml',
      'android/app/src/main/res/xml/data_extraction_rules.xml',
    ]) {
      // Comments say words like "include"; the tags are what count.
      final xml = _read(path)
          .replaceAll(RegExp('<!--.*?-->', dotAll: true), '');
      expect(xml, isNot(contains('<include')), reason: path);
      final excluded = RegExp(r'<exclude domain="(\w+)" path="\." />')
          .allMatches(xml)
          .map((m) => m.group(1)!)
          .toSet();
      expect(excluded, domains.toSet(), reason: path);
      // Once for the full backup, or twice (cloud and transfer).
      expect(
        RegExp('<exclude ').allMatches(xml).length % domains.length,
        0,
        reason: '$path has an exclusion for a domain the page does not know',
      );
    }
  });

  test('"What TakeTray asks for": the four named permissions are the release '
      'allow-list, minus the AndroidX receiver one', () {
    // What the page names, and the permissions each phrase stands for.
    final named = <String, Set<String>>{
      'Video access': {
        'android.permission.READ_MEDIA_VIDEO',
        'android.permission.READ_MEDIA_VISUAL_USER_SELECTED',
        'android.permission.READ_EXTERNAL_STORAGE',
      },
      'Notifications': {'android.permission.POST_NOTIFICATIONS'},
      'Starting after a restart': {'android.permission.RECEIVE_BOOT_COMPLETED'},
      'Google Play billing': {'com.android.vending.BILLING'},
    };
    for (final phrase in named.keys) {
      expect(_l10n.privacyPermissionsBody, contains(phrase));
    }
    // Four things named, four sentences: nothing else is asked for.
    expect(
      RegExp(r'\.(?= |$)').allMatches(_l10n.privacyPermissionsBody).length,
      named.length,
    );

    final allowed = _releaseCheckArray('ALLOWED_PERMISSIONS').toSet()
      ..remove('app.taketray.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION');
    expect(allowed, {for (final set in named.values) ...set});

    // The manifest asks for nothing the allow-list lacks.
    final asked = {
      for (final p in _manifestPermissions())
        if (!p.removed) p.name,
    };
    expect(asked, isNotEmpty);
    expect(allowed.containsAll(asked), isTrue, reason: '$asked');
  });

  test('"No account", "no analytics": pubspec dependencies are exactly the '
      'allowed list (no auth, analytics or ads package)', () {
    const allowed = [
      'characters',
      'drift',
      'drift_flutter',
      'flutter',
      'flutter_localizations',
      'flutter_riverpod',
      'freezed_annotation',
      'go_router',
      'intl',
      'json_annotation',
      'logging',
      'meta',
      'path_provider',
      'riverpod_annotation',
      'taketray_ui',
      'video_player',
    ];
    expect(_dependencies(_read('pubspec.yaml')), allowed);
    // The design package the app draws with is part of the app.
    expect(_dependencies(_read('../packages/taketray_ui/pubspec.yaml')), [
      'flutter',
      'intl',
      'material_symbols_icons',
    ]);
    // The allowed list itself holds no package of those kinds.
    final kinds = RegExp(
      'firebase|analytics|crashlytics|sentry|admob|ads|auth|sign_in|login|'
      'http|dio|socket|purchase|billing',
    );
    expect(allowed.where(kinds.hasMatch), isEmpty);
  });

  test('"Something leaves the phone only when you send it": every outward '
      'Android intent is a path the Privacy page names', () {
    // R15-26: TakeTray hands things to other apps through these intents, and
    // only when the person asks. A new one must be listed here and in the
    // page, so the page cannot go on saying less than the app does.
    //
    // Each outward intent, by file, and the words of the page that name it.
    const outward = <String, List<String>>{
      // Clips sent to an editor, or shared from the dock and the viewer.
      'editors/ShareIntents.kt:ACTION_SEND': ['clips you send to an editor'],
      'editors/ShareIntents.kt:ACTION_SEND_MULTIPLE': [
        'clips you send to an editor',
      ],
      // A backup file and an error log, through the share sheet.
      'files/FilesHostApiImpl.kt:ACTION_SEND': [
        'a backup file',
        'an error log',
      ],
      // A reference link, in the person's browser.
      'links/LinksHostApiImpl.kt:ACTION_VIEW': [
        'reference link you open in your browser',
      ],
      // `market://details?id=<editor>`: opens that editor's Google Play
      // page. Nothing of the person's goes with it (no words to name).
      'editors/ShareIntents.kt:ACTION_VIEW': [],
    };
    // Intents that bring something in, open a settings page, or write to a
    // place the person picked (the backup file is named above).
    const notOutward = {
      'ACTION_BOOT_COMPLETED',
      'ACTION_MY_PACKAGE_REPLACED',
      'ACTION_TIME_CHANGED',
      'ACTION_TIMEZONE_CHANGED',
      'ACTION_POWER_USAGE_SUMMARY',
      'ACTION_CREATE_DOCUMENT',
      'ACTION_OPEN_DOCUMENT',
      'ACTION_OPEN_DOCUMENT_TREE',
      'ACTION_PICK_IMAGES',
    };
    // A share sent TO TakeTray (its share screen reads the incoming intent).
    const incoming = {'share/ShareHostApiImpl.kt:ACTION_SEND'};
    const root = 'android/app/src/main/kotlin/app/taketray/';
    final found = <String>{};
    for (final f in Directory(root).listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.kt')) continue;
      final relative = f.path.substring(root.length);
      // Comments say these words too; only code counts.
      final code = f
          .readAsLinesSync()
          .where((l) => !RegExp(r'^\s*(//|/\*|\*)').hasMatch(l))
          .join('\n');
      for (final m in RegExp(r'\bIntent\.(ACTION_\w+)').allMatches(code)) {
        final intent = '$relative:${m.group(1)}';
        if (!notOutward.contains(m.group(1)) && !incoming.contains(intent)) {
          found.add(intent);
        }
      }
    }
    // The scan has to be reading the code.
    expect(found, isNotEmpty);
    expect(
      found,
      outward.keys.toSet(),
      reason:
          'an intent that sends something out is not in the list above '
          '(and the Privacy page); or one in the list is gone',
    );
    for (final MapEntry(:key, :value) in outward.entries) {
      for (final words in value) {
        expect(
          _l10n.privacyPhoneBody,
          contains(words),
          reason: '$key is not named by the page',
        );
      }
    }
    // And the internet claim is about TakeTray itself.
    expect(_l10n.privacyInternetBody, contains('TakeTray itself'));
    expect(_l10n.privacyInternetBody, isNot(contains('anywhere')));
  });

  test('"7 days": freeWeekLength is 7 days', () {
    expect(freeWeekLength, const Duration(days: 7));
    expect(_l10n.termsFreeWeekBody, contains('7 days'));
  });

  test('"never sees your payment details": no Pigeon billing message carries '
      'a token, order, signature, JSON or account', () {
    // The scan reads the generated classes; one that found no field at all
    // would pass for the wrong reason.
    expect(billingMessageFields(), isNotEmpty);
    expect(
      billingMessageFieldsWith([
        'token',
        'order',
        'signature',
        'json',
        'account',
        'card',
      ]),
      isEmpty,
    );
    expect(
      _l10n.privacyPaymentsBody,
      contains('TakeTray never sees your payment details'),
    );
  });

  test('the Payments sentence says everything that crosses to Dart, and '
      'what Kotlin reads stays in Kotlin (I2, D-233)', () {
    final text = _l10n.privacyPaymentsBody;
    final fields = billingMessageFields();

    // What reaches Dart about a purchase: which plan, whether a payment is
    // waiting, whether it renews and when it began; nothing else.
    expect(
      [
        for (final f in fields)
          if (f.startsWith('PurchaseMsg.')) f,
      ],
      [
        'PurchaseMsg.productId',
        'PurchaseMsg.pending',
        'PurchaseMsg.autoRenewing',
        'PurchaseMsg.purchaseTimeMs',
      ],
    );
    // And of the plans themselves: the offers and their prices.
    expect(fields, contains('PricePhaseMsg.priceMicros'));
    for (final (field, words) in [
      ('PurchaseMsg.productId', 'which plan'),
      ('PurchaseMsg.pending', 'a payment waiting'),
      ('PurchaseMsg.autoRenewing', 'whether it renews'),
      ('PurchaseMsg.purchaseTimeMs', 'when it began'),
      ('PricePhaseMsg.priceMicros', 'what the plans cost'),
    ]) {
      expect(fields, contains(field));
      expect(text, contains(words), reason: '$field is told to Dart');
    }
    // The list is not "only": nothing is claimed to be all there is.
    final tells = text.split('. ').firstWhere((s) => s.contains('tells'));
    expect(tells, isNot(contains('only')));

    // Kotlin reads Play's purchase record (token, JSON, signature) to check
    // and confirm the purchase and keeps none of it: it is a field of the
    // port's own class, nowhere written, and no storage API is in the
    // billing package.
    expect(text, contains('check the purchase and confirm it'));
    expect(text, contains('never keeps or shares it'));
    const billing = 'android/app/src/main/kotlin/app/taketray/billing';
    final kotlin = {
      for (final f in Directory(billing).listSync())
        if (f is File && f.path.endsWith('.kt') && !f.path.endsWith('.g.kt'))
          f.path: f.readAsStringSync(),
    };
    expect(kotlin.keys.any((k) => k.endsWith('/PlayPort.kt')), isTrue);
    expect(kotlin.keys.any((k) => k.endsWith('BillingHostApiImpl.kt')), isTrue);
    for (final MapEntry(:key, :value) in kotlin.entries) {
      expect(
        value,
        isNot(
          matches(
            RegExp(
              'SharedPreferences|openFileOutput|FileOutputStream|FileWriter'
              '|SQLite|androidx.room|DataStore|writeText|writeBytes',
            ),
          ),
        ),
        reason: '$key stores something',
      );
    }
    expect(
      kotlin.entries.firstWhere((e) => e.key.endsWith('/PlayPort.kt')).value,
      contains('never leave Kotlin and are never logged'),
    );
  });

  test('"Prices are set in Google Play": no currency symbol or price literal '
      'in lib/ or app_en.arb', () {
    final price = RegExp(
      // A currency symbol; a dollar sign before a digit that is not a
      // record field (`.$2`); a currency word or code before a number.
      r'[₹€£¥]|(?<![.\w])\$\d|\b(?:Rs\.?|INR|USD|EUR|GBP)\s?\d',
    );
    final files = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File && (f.path.endsWith('.dart') || f.path.endsWith('.arb')))
          f,
    ];
    // The scan has to be looking at the code.
    expect(files.any((f) => f.path.endsWith('app_en.arb')), isTrue);
    expect(files.length, greaterThan(100));
    final found = [
      for (final f in files)
        for (final line in f.readAsLinesSync())
          if (price.hasMatch(line)) '${f.path}: ${line.trim()}',
    ];
    expect(found, isEmpty);
    expect(_l10n.termsPlansBody, contains('Prices are set in Google Play'));
  });

  test('the price rule catches what it is meant to', () {
    // Characterization of the pattern itself (not of the code): each of
    // these is a price written into a string; `.$2` is not one.
    final price = RegExp(
      r'[₹€£¥]|(?<![.\w])\$\d|\b(?:Rs\.?|INR|USD|EUR|GBP)\s?\d',
    );
    for (final bad in ['₹129', r'"$5 a month"', 'Rs. 99', 'INR 899', 'USD5']) {
      expect(price.hasMatch(bad), isTrue, reason: bad);
    }
    for (final fine in [
      r'item.$2',
      r'a$1',
      r'$name',
      'Price from Google Play',
    ]) {
      expect(price.hasMatch(fine), isFalse, reason: fine);
    }
  });
}
