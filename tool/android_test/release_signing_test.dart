import 'dart:io';

import 'package:test/test.dart';

// The release signing rule of app/android/app/build.gradle.kts (D-239), run
// through real Gradle against throwaway key.properties files with made-up
// values. No keystore exists: preReleaseBuild only reads the file's fields, and
// the signing report only names the config. The Gradle property
// taketrayKeyProperties points at the throwaway file, so a real
// app/android/key.properties is never read or touched. Started by
// tool/test_android (it needs the Gradle wrapper Flutter writes), not by
// `dart test` in tool/.
const _storeFile = '/nonexistent/zz-store-path.jks';
const _storePassword = 'zz-store-pass-1';
const _keyAlias = 'zz-alias-9a';
const _keyPassword = 'zz-key-pass-2';
const Map<String, String> _all = {
  'storeFile': _storeFile,
  'storePassword': _storePassword,
  'keyAlias': _keyAlias,
  'keyPassword': _keyPassword,
};

late Directory temp;
late String androidDir;

String _properties(Map<String, String> fields) =>
    fields.entries.map((e) => '${e.key}=${e.value}\n').join();

/// Runs Gradle in app/android with [keyProperties] as the key.properties file
/// (a path that does not exist means "no file") and, when [checkOnly], with
/// TAKETRAY_RELEASE_CHECK_ONLY=1; otherwise the variable is removed.
Future<ProcessResult> _gradle(
  List<String> tasks, {
  String? keyProperties,
  bool checkOnly = false,
}) {
  final file = keyProperties ?? '${temp.path}/none.properties';
  return Process.run('/usr/bin/env', [
    if (!checkOnly) ...['-u', 'TAKETRAY_RELEASE_CHECK_ONLY'],
    if (checkOnly) 'TAKETRAY_RELEASE_CHECK_ONLY=1',
    './gradlew',
    ...tasks,
    '--console=plain',
    '-PtaketrayKeyProperties=$file',
  ], workingDirectory: androidDir);
}

String _out(ProcessResult r) => '${r.stdout}${r.stderr}';

String _withFile(Map<String, String> fields) {
  final file = File('${temp.path}/key.properties')
    ..writeAsStringSync(_properties(fields));
  return file.path;
}

void main() {
  setUpAll(() {
    androidDir = '${Directory.current.parent.path}/app/android';
    expect(
      File('$androidDir/gradlew').existsSync(),
      isTrue,
      reason: 'run it through tool/test_android, which writes the wrapper',
    );
  });
  setUp(() => temp = Directory.systemTemp.createTempSync('release_signing'));
  tearDown(() => temp.deleteSync(recursive: true));

  void expectNoValues(String output) {
    for (final value in [_storeFile, _storePassword, _keyAlias, _keyPassword]) {
      expect(output, isNot(contains(value)), reason: 'a value was printed');
    }
  }

  test('a complete key.properties passes preReleaseBuild', () async {
    final result = await _gradle([
      ':app:preReleaseBuild',
    ], keyProperties: _withFile(_all));
    expect(result.exitCode, 0, reason: _out(result));
    expect(_out(result), isNot(contains('is missing')));
    expect(_out(result), isNot(contains('signed with the debug key')));
    expectNoValues(_out(result));
  });

  test('the release variant is signed with the upload config', () async {
    final result = await _gradle([
      ':app:signingReport',
    ], keyProperties: _withFile(_all));
    expect(result.exitCode, 0, reason: _out(result));
    final blocks = _out(result).split('Variant: ');
    final release = blocks.firstWhere(
      (b) => b.startsWith('release\n'),
      orElse: () => '',
    );
    expect(release, contains('Config: upload'));
    expect(release, isNot(contains('Config: debug')));
    final debug = blocks.firstWhere((b) => b.startsWith('debug\n'));
    expect(debug, contains('Config: debug'));
    expect(_out(result), isNot(contains(_storePassword)));
    expect(_out(result), isNot(contains(_keyPassword)));
  });

  for (final field in _all.keys) {
    test(
      'without $field the build fails naming it, and prints no value',
      () async {
        final fields = {..._all}..remove(field);
        final result = await _gradle([
          ':app:preReleaseBuild',
        ], keyProperties: _withFile(fields));
        expect(result.exitCode, isNot(0));
        expect(_out(result), contains('is missing: $field.'));
        expectNoValues(_out(result));
      },
    );
  }

  test('a blank value counts as missing', () async {
    final result = await _gradle([
      ':app:preReleaseBuild',
    ], keyProperties: _withFile({..._all, 'keyAlias': ''}));
    expect(result.exitCode, isNot(0));
    expect(_out(result), contains('is missing: keyAlias.'));
  });

  test('two missing fields are both named', () async {
    final fields = {..._all}
      ..remove('storePassword')
      ..remove('keyAlias');
    final result = await _gradle([
      ':app:preReleaseBuild',
    ], keyProperties: _withFile(fields));
    expect(result.exitCode, isNot(0));
    expect(_out(result), contains('is missing: storePassword, keyAlias.'));
    expectNoValues(_out(result));
  });

  test('no key.properties: a release fails with the D-239 message', () async {
    final result = await _gradle([':app:preReleaseBuild']);
    expect(result.exitCode, isNot(0));
    expect(
      _out(result),
      contains('Release signing needs app/android/key.properties'),
    );
    expect(
      _out(result),
      contains('never signs a release with the debug key (D-239)'),
    );
  });

  test(
    'check-only: no key.properties, the APK path signs with debug',
    () async {
      final result = await _gradle([':app:preReleaseBuild'], checkOnly: true);
      expect(result.exitCode, 0, reason: _out(result));
      expect(
        _out(result),
        contains(
          'Release signed with the debug key for tool/check_release_permissions only (D-239)',
        ),
      );
    },
  );

  test('check-only never signs a bundle with the debug key', () async {
    final result = await _gradle([
      ':app:preReleaseBuild',
      ':app:bundleRelease',
    ], checkOnly: true);
    expect(result.exitCode, isNot(0));
    expect(_out(result), contains('never signs a bundle with the debug key'));
    expect(_out(result), isNot(contains('Release signed with the debug key')));
  });

  test(
    'check-only with an upload key still signs with the upload key',
    () async {
      final result = await _gradle(
        [':app:signingReport'],
        keyProperties: _withFile(_all),
        checkOnly: true,
      );
      expect(result.exitCode, 0, reason: _out(result));
      final release = _out(result)
          .split('Variant: ')
          .firstWhere((b) => b.startsWith('release\n'));
      expect(release, contains('Config: upload'));
    },
  );
}
