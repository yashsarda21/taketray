import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Patrol refuses a test whose name holds a '/': on the S24 the first run of
/// `photos_test.dart` did not start at all because four titles said
/// `<root>/TakeTray/<reel>/`, `video/*` and `*/*`. A title cannot be tried
/// here (the flows need the phone), so this reads every title in
/// `patrol_test/` from the source and fails on any '/'. Write "any type", "video
/// type" or "Pictures › TakeTray › reel" instead.
void main() {
  /// The calls that give a Patrol or flutter_test title as their first
  /// argument. `_flowTest` is the per-file wrapper of the four numbered-flow
  /// files and `_guideTest` that of `practice_guide_test.dart`; their own
  /// definitions and its forward to `patrolTest` pass the
  /// variable `description`.
  final titleCall = RegExp(
    r'(?<![\w.$])(patrolTest|_flowTest|_guideTest|testWidgets|test|group)\(\s*',
  );

  final files =
      Directory('patrol_test')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  /// The first argument of the call whose text starts at [from] when it is
  /// one or more adjacent string literals: their text joined, with escapes
  /// left as written. Null when the argument is not a string literal.
  String? literalAt(String source, int from) {
    final text = StringBuffer();
    var i = from;
    var any = false;
    while (i < source.length) {
      var raw = false;
      if (source[i] == 'r' && i + 1 < source.length) {
        raw = source[i + 1] == "'" || source[i + 1] == '"';
        if (raw) i++;
      }
      final quote = source[i];
      if (quote != "'" && quote != '"') break;
      expect(
        source.startsWith(quote * 3, i),
        isFalse,
        reason: 'a triple-quoted title cannot be checked here',
      );
      i++;
      while (source[i] != quote) {
        if (!raw && source[i] == r'\') {
          text.write(source[i++]);
        }
        text.write(source[i++]);
      }
      i++;
      any = true;
      // Whitespace and comments between two adjacent literals.
      while (i < source.length) {
        if (source.startsWith(RegExp(r'\s'), i)) {
          i++;
        } else if (source.startsWith('//', i)) {
          i = source.indexOf('\n', i);
        } else {
          break;
        }
      }
    }
    return any ? text.toString() : null;
  }

  /// Every title in [source], with the line it starts on.
  List<({int line, String title})> titlesIn(String source) {
    final found = <({int line, String title})>[];
    for (final call in titleCall.allMatches(source)) {
      final line = '\n'.allMatches(source.substring(0, call.start)).length + 1;
      final title = literalAt(source, call.end);
      if (title != null) {
        found.add((line: line, title: title));
        continue;
      }
      // Not a literal: only the wrapper's own `description` is allowed, so a
      // title built another way cannot hide a '/'.
      final rest = source.substring(call.end);
      expect(
        rest.startsWith(RegExp(r'description\b|String description\b')),
        isTrue,
        reason:
            'line $line: a title that is not a string literal cannot be '
            'checked for a "/"',
      );
    }
    return found;
  }

  test('the scan reads the patrol_test files and their titles', () {
    expect(files, isNotEmpty);
    final photos = File('patrol_test/photos_test.dart').readAsStringSync();
    final titles = titlesIn(photos).map((t) => t.title).toList();
    expect(titles, hasLength(6), reason: 'the six photo flows');
    expect(
      titles.first,
      startsWith('A photo among videos: the photo symbol, read "Clip, '),
      reason: 'adjacent literals are joined',
    );
  });

  test('the practice guide flows are read too (D-224)', () {
    final guide = File('patrol_test/practice_guide_test.dart');
    final titles = titlesIn(guide.readAsStringSync()).map((t) => t.title);
    expect(titles, [
      'From setup to Finish',
      'Replay from Settings, Back, Keep going, then Skip guide',
      'Every installed editor opens its hand-off',
    ]);
  });

  test('every Patrol test file has titles, so the scan cannot go blind', () {
    for (final file in files) {
      final source = file.readAsStringSync();
      if (!source.contains(RegExp(r'patrolTest\(|_flowTest\('))) continue;
      expect(
        titlesIn(source),
        isNotEmpty,
        reason: '${file.path} has no title the scan could read',
      );
    }
  });

  test('no title or group name in patrol_test holds a "/"', () {
    final bad = <String>[];
    for (final file in files) {
      for (final t in titlesIn(file.readAsStringSync())) {
        if (t.title.contains('/')) {
          bad.add('${file.path}:${t.line}: "${t.title}"');
        }
      }
    }
    expect(
      bad,
      isEmpty,
      reason:
          'Patrol refuses a test name with a "/": the run does not start. '
          'Say "video type", "any type" or "Pictures › TakeTray › reel".',
    );
  });

  test('the scan finds a "/" in a title written any way the files use', () {
    for (final source in [
      "patrolTest('a/b', config: c, (t) async {});",
      'patrolTest("a/b", (t) async {});',
      "patrolTest(\n  'fine, '\n  'but */*',\n  (t) async {});",
      "_flowTest('1. a video/*', _flow);",
      "_guideTest('From a/b', _flow);",
      "group('x/y', () {});",
      "testWidgets('x/y', (t) async {});",
      "test('x/y', () {});",
    ]) {
      expect(
        titlesIn(source).where((t) => t.title.contains('/')),
        isNotEmpty,
        reason: source,
      );
    }
    expect(
      titlesIn("patrolTest('a › b', (t) async {});").single.title,
      'a › b',
    );
    expect(titlesIn('patrolTest(description, (t) async {});'), isEmpty);
  });
}
