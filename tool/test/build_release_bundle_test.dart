import 'dart:io';

import 'package:test/test.dart';

// tool/build_release_bundle runs against a throwaway repo whose `flutter` and
// `keytool` are stubs (the script's FLUTTER and KEYTOOL variables), so the
// thing under test is the script's own checks, never a real build or a real
// key. The repo holds no real key.properties and no keystore: the file the
// tests write is a stub with made-up words.
const _placeholder = 'TAKETRAY_PLACEHOLDER_PLAY_LICENCE_KEY';

const _fakeFlutter = r'''
#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
{
  echo "flutter $* (in $(basename "$PWD"))"
  echo "release-check-only=${TAKETRAY_RELEASE_CHECK_ONLY-unset}"
} >> "$root/stub.log"
[ -f "$root/fail_flutter" ] && exit 5
if [ ! -f "$root/no_bundle" ]; then
  mkdir -p build/app/outputs/bundle/release
  printf 'the bundle\n' > build/app/outputs/bundle/release/app-release.aab
fi
''';

const _fakeKeytool = r'''
#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
echo "keytool $*" >> "$root/stub.log"
[ -f "$root/fail_keytool" ] && { echo "Not a signed jar file" >&2; exit 1; }
if [ -f "$root/debug_signed" ]; then
  echo "Owner: CN=Android Debug, O=Android, C=US"
else
  echo "Owner: CN=Some Upload Key, O=Some Owner, C=AU"
fi
''';

String _keySource(String value) =>
    '''
package app.taketray.billing

object PlayLicenceKey {
    const val BASE64 = "$value"

    val isPlaceholder: Boolean = BASE64.startsWith("TAKETRAY_PLACEHOLDER_")
}
''';

late Directory repo;

void _write(String path, String content) {
  final file = File('${repo.path}/$path');
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(content);
}

Future<ProcessResult> _run({
  List<String> args = const [],
  Map<String, String> environment = const {},
}) => Process.run(
  '${repo.path}/tool/build_release_bundle',
  args,
  workingDirectory: repo.path,
  environment: {
    'FLUTTER': '${repo.path}/stub/flutter',
    'KEYTOOL': '${repo.path}/stub/keytool',
    ...environment,
  },
);

String _log() {
  final file = File('${repo.path}/stub.log');
  return file.existsSync() ? file.readAsStringSync() : '';
}

const _keyFile = 'app/android/key.properties';
const _keySourceFile =
    'app/android/app/src/main/kotlin/app/taketray/billing/PlayLicenceKey.kt';

void main() {
  group('tool/build_release_bundle', () {
    setUp(() async {
      repo = Directory.systemTemp.createTempSync('build_release_bundle_test');
      Directory('${repo.path}/tool').createSync();
      File('build_release_bundle')
          .copySync('${repo.path}/tool/build_release_bundle');
      _write('stub/flutter', _fakeFlutter.trimLeft());
      _write('stub/keytool', _fakeKeytool.trimLeft());
      await Process.run('chmod', [
        '+x',
        '${repo.path}/tool/build_release_bundle',
        '${repo.path}/stub/flutter',
        '${repo.path}/stub/keytool',
      ]);
      _write('app/pubspec.yaml', 'name: app\nversion: 1.0.0+7\n');
      _write(_keyFile, 'storeFile=/nowhere.jks\n# a stub, not a key\n');
      _write(_keySourceFile, _keySource('MIIBIjANBgkqhkiG9w0B-a-real-key-ok'));
    });

    tearDown(() => repo.deleteSync(recursive: true));

    test('no key.properties: exit 1 naming the file and dev-setup', () async {
      File('${repo.path}/$_keyFile').deleteSync();
      final result = await _run();
      expect(result.exitCode, 1);
      expect(result.stderr, contains('app/android/key.properties'));
      expect(result.stderr, contains('docs/dev-setup.md'));
      expect(_log(), isNot(contains('flutter')), reason: 'never builds');
    });

    test(
      'the placeholder key: exit 1; with --placeholder-key-ok: builds',
      () async {
        _write(_keySourceFile, _keySource(_placeholder));
        final refused = await _run();
        expect(refused.exitCode, 1);
        expect(refused.stderr, contains('PlayLicenceKey.kt'));
        expect(refused.stderr, contains('placeholder'));
        expect(_log(), isNot(contains('flutter')), reason: 'never builds');

        final allowed = await _run(args: ['--placeholder-key-ok']);
        expect(
          allowed.exitCode,
          0,
          reason: '${allowed.stdout}${allowed.stderr}',
        );
        expect(_log(), contains('flutter build appbundle --release'));
        expect(allowed.stdout, contains('.aab'));
      },
    );

    test(
      'only the placeholder prefix (isPlaceholder) is not the placeholder',
      () async {
        // After the real key is in, the source still has `startsWith("TAKETRAY_
        // PLACEHOLDER_")`: that must not refuse the build (pre-flight F14).
        final result = await _run();
        expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
        expect(
          File('${repo.path}/$_keySourceFile').readAsStringSync(),
          contains('TAKETRAY_PLACEHOLDER_"'),
        );
      },
    );

    test('a missing PlayLicenceKey.kt fails, never passes', () async {
      File('${repo.path}/$_keySourceFile').deleteSync();
      final result = await _run();
      expect(result.exitCode, 1);
      expect(result.stderr, contains('PlayLicenceKey.kt'));
      expect(_log(), isNot(contains('flutter')));
    });

    test('a debug-signed bundle (CN=Android Debug): exit 1', () async {
      _write('debug_signed', '');
      final result = await _run();
      expect(result.exitCode, 1);
      expect(result.stderr, contains('debug key'));
      expect(result.stdout, isNot(contains('SHA-256')));
      expect(_log(), contains('keytool -printcert -jarfile'));
    });

    test('keytool failing (an unsigned bundle) fails, never passes', () async {
      _write('fail_keytool', '');
      final result = await _run();
      expect(result.exitCode, 1);
      expect(result.stdout, isNot(contains('SHA-256')));
    });

    test('the Flutter build failing: exit 1', () async {
      _write('fail_flutter', '');
      final result = await _run();
      expect(result.exitCode, isNot(0));
      expect(result.stdout, isNot(contains('SHA-256')));
    });

    test('a build that leaves no bundle: exit 1', () async {
      _write('no_bundle', '');
      // A bundle from an earlier build must not be mistaken for this one.
      _write('app/build/app/outputs/bundle/release/app-release.aab', 'stale\n');
      final result = await _run();
      expect(result.exitCode, 1);
      expect(result.stderr, contains('.aab'));
    });

    test(
      'a good run prints version 1.0.0 (code 7), the path and a SHA-256',
      () async {
        final result = await _run();
        expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
        final out = result.stdout as String;
        expect(out, contains('1.0.0'));
        expect(out, contains('code 7'));
        expect(
          out,
          contains('app/build/app/outputs/bundle/release/app-release.aab'),
        );
        final sha = await Process.run('shasum', [
          '-a',
          '256',
          '${repo.path}/app/build/app/outputs/bundle/release/app-release.aab',
        ]);
        expect(out, contains((sha.stdout as String).split(' ').first));
        expect(_log(), contains('flutter build appbundle --release (in app)'));
      },
    );

    test(
      'a TAKETRAY_RELEASE_CHECK_ONLY left in the shell never reaches Flutter',
      () async {
        final result = await _run(
          environment: {'TAKETRAY_RELEASE_CHECK_ONLY': '1'},
        );
        expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
        expect(_log(), contains('release-check-only=unset'));
      },
    );
  });

  group('the key files', () {
    // The real repository, not the throwaway one: a key.properties or a
    // keystore must be git-ignored, and none may be tracked.
    late String top;

    setUp(() async {
      final result = await Process.run('git', ['rev-parse', '--show-toplevel']);
      top = (result.stdout as String).trim();
    });

    for (final path in [
      'app/android/key.properties',
      'app/android/app/upload.jks',
      'keys/taketray-upload.jks',
      'upload.keystore',
    ]) {
      test('$path is git-ignored', () async {
        final result = await Process.run('git', [
          'check-ignore',
          '-q',
          '--no-index',
          path,
        ], workingDirectory: top);
        expect(result.exitCode, 0, reason: '$path would be committed');
      });
    }

    test('no key.properties, .jks or .keystore is tracked', () async {
      final result = await Process.run('git', [
        'ls-files',
      ], workingDirectory: top);
      final tracked = (result.stdout as String)
          .split('\n')
          .where(
            (f) =>
                f.endsWith('key.properties') ||
                f.endsWith('.jks') ||
                f.endsWith('.keystore'),
          )
          .toList();
      expect(tracked, isEmpty);
    });
  });
}
