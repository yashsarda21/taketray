import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray_ui/taketray_ui.dart';

/// What a lit control reports to the coach overlay: its bounds, its corner
/// radius and its TalkBack proxy.
typedef LitTarget = ({Rect rect, double radius, TtCoachProxy? proxy});

/// [child] under a [TtCoachScope] of [targets], as the practice run puts the
/// real screens (D-220's tests).
Widget coachScope(TtCoachTargets targets, Widget child) =>
    TtCoachScope(targets: targets, child: child);

/// The control registered as [id], with its bounds in the app's space (the
/// first overlay, which fills the screen), or null when there is none.
LitTarget? litTarget(WidgetTester tester, TtCoachTargets targets, String id) =>
    targets.find(
      id,
      tester.renderObject<RenderBox>(find.byType(Overlay).first),
    );

/// The target registered as [id], which the test expects to exist.
LitTarget litOf(WidgetTester tester, TtCoachTargets targets, String id) {
  final found = litTarget(tester, targets, id);
  expect(found, isNotNull, reason: 'a target registered as $id');
  return found!;
}

/// What TalkBack finds inside [finder]'s bounds: every node with a label there,
/// in reading order, as "label|value|flags|actions|bounds" (the bounds in the
/// app's space). Used to show that a screen outside the practice run reads and
/// sits exactly as before the lit controls were added.
List<String> semanticsOf(WidgetTester tester, Finder finder) {
  final inside = tester.getRect(finder.first).inflate(0.5);
  final lines = <String>[];
  void walk(SemanticsNode node, Matrix4 parent) {
    final to = parent.clone();
    if (node.transform != null) to.multiply(node.transform!);
    final rect = MatrixUtils.transformRect(to, node.rect);
    final data = node.getSemanticsData();
    final named =
        data.label.isNotEmpty ||
        data.value.isNotEmpty ||
        data.scrollChildCount != null;
    if (named &&
        inside.overlaps(rect) &&
        inside.expandToInclude(rect) == inside) {
      lines.add(
        '${data.label}|${data.value}|${_flagsOf(data.flagsCollection)}'
        '|children=${data.scrollChildCount}|${data.actions}'
        '|${rect.left.toStringAsFixed(1)},'
        '${rect.top.toStringAsFixed(1)},${rect.width.toStringAsFixed(1)},'
        '${rect.height.toStringAsFixed(1)}',
      );
    }
    node.visitChildren((child) {
      walk(child, to);
      return true;
    });
  }

  // The root of the semantics tree, from any node on it.
  var root = tester.getSemantics(finder.first);
  while (root.parent != null) {
    root = root.parent!;
  }
  walk(
    root,
    // The root node scales logical pixels to the display's.
    Matrix4.diagonal3Values(
      1 / tester.view.devicePixelRatio,
      1 / tester.view.devicePixelRatio,
      1,
    ),
  );
  return lines;
}

String _flagsOf(SemanticsFlags f) =>
    'button=${f.isButton} enabled=${f.isEnabled.name} '
    'toggled=${f.isToggled.name} selected=${f.isSelected.name} '
    'header=${f.isHeader} hidden=${f.isHidden} live=${f.isLiveRegion}';

/// How [finder] sits and what TalkBack finds in it: its bounds, then
/// [semanticsOf].
List<String> characterOf(WidgetTester tester, Finder finder) => [
  'bounds ${tester.getRect(finder.first)}',
  ...semanticsOf(tester, finder),
];

/// Whether `--dart-define=CAPTURE=true` asks the characterization tests to
/// print what they see instead of comparing (to record it on the code as it
/// was, before a change).
const bool _capture = bool.fromEnvironment('CAPTURE');

/// How far a pinned bound may differ from the one seen, in logical pixels.
/// Hosts measure text a tenth of a pixel apart (macOS and Linux), which moves
/// the edge of anything sized by its text; a real move or resize is a pixel or
/// more.
const double characterTolerance = 0.5;

/// A characterization line split into what must match exactly (the text, the
/// flags, the child count) and the bounds, which match within
/// [characterTolerance].
typedef _CharacterLine = ({String exact, List<double> bounds});

final RegExp _rectOfLine = RegExp(r'^(bounds Rect\.fromLTRB\()(.*)(\))$');

_CharacterLine _splitCharacter(String line) {
  List<double>? numbers(String text) {
    final parts = text.split(',').map((part) => double.tryParse(part.trim()));
    return parts.contains(null) ? null : parts.cast<double>().toList();
  }

  // 'bounds Rect.fromLTRB(left, top, right, bottom)'
  final rect = _rectOfLine.firstMatch(line);
  if (rect != null) {
    final found = numbers(rect.group(2)!);
    if (found != null) return (exact: 'bounds Rect', bounds: found);
  }
  // 'label|value|flags|children=n|actions|left,top,width,height'
  final cut = line.lastIndexOf('|');
  if (cut >= 0) {
    final found = numbers(line.substring(cut + 1));
    if (found != null) {
      return (exact: line.substring(0, cut), bounds: found);
    }
  }
  return (exact: line, bounds: const []);
}

/// Why [actual] is not [expected], or null when it is: the same lines, each
/// the same apart from bounds that are within [characterTolerance].
String? _characterMismatch(List<String> actual, List<String> expected) {
  if (actual.length != expected.length) {
    return 'saw ${actual.length} lines, pinned ${expected.length}\n'
        'saw:\n${actual.join('\n')}\npinned:\n${expected.join('\n')}';
  }
  for (var i = 0; i < actual.length; i++) {
    final saw = _splitCharacter(actual[i]);
    final pinned = _splitCharacter(expected[i]);
    var same =
        saw.exact == pinned.exact && saw.bounds.length == pinned.bounds.length;
    for (var b = 0; same && b < saw.bounds.length; b++) {
      same = (saw.bounds[b] - pinned.bounds[b]).abs() <= characterTolerance;
    }
    if (!same) {
      return 'line $i\n  saw:    ${actual[i]}\n  pinned: ${expected[i]}\n'
          '(bounds may differ by up to $characterTolerance px, nothing else)';
    }
  }
  return null;
}

/// Expects [actual] to equal [expected], which was recorded on the screen as
/// it was before the lit controls were added. The text, flags and child counts
/// match exactly; the bounds match within [characterTolerance], so a host that
/// measures text a tenth of a pixel differently does not fail it while a
/// pixel's move does. With `CAPTURE=true` it prints [actual], one line each,
/// under [label] and passes.
void expectCharacter(String label, List<String> actual, List<String> expected) {
  if (_capture) {
    // ignore: avoid_print, the recording of a characterization test
    print('CAPTURE $label');
    for (final line in actual) {
      // ignore: avoid_print, the recording of a characterization test
      print("CAPTURE   '$line',");
    }
    return;
  }
  final mismatch = _characterMismatch(actual, expected);
  if (mismatch != null) fail('$label: $mismatch');
}
