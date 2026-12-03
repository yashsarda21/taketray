import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fails when the screen's scroll view has more to scroll than the view
/// shows: a whole-screen golden made in a view that is too short would cut
/// its bottom off without any test noticing (D-236: a new first group pushed
/// About out of the Settings goldens). The reason says how many logical
/// pixels the view is short by, so the height can be raised by that much.
void expectContentFitsView(WidgetTester tester) {
  final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
  final position = scrollable.position;
  final content = position.viewportDimension + position.maxScrollExtent;
  expect(
    position.maxScrollExtent,
    0,
    reason:
        'the content is $content '
        'dp high and the view ${position.viewportDimension} dp: raise the '
        "view's height to at least the content's",
  );
}
