import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../support/tt_golden.dart';

const _title = 'Open your reel.';
const _body = 'Every reel you plan lives here, on Reels.';
const _long =
    'When you are ready to edit, tap Edit video. The editor sheet opens with '
    'all four clips in the order you filmed them, and you can send them on '
    'from there. A practice run sends nothing.';

/// A note the way the overlay shows it: 16 dp in from each side, with the
/// arrow's room above or below.
Widget _note({
  int step = 6,
  String title = _title,
  String body = _body,
  TtCoachSide? side = TtCoachSide.below,
  double arrowX = 40,
  Widget? control,
  bool outlined = false,
  double? maxHeight,
}) {
  Widget note = TtCoachNote(
    stepLabel: 'Step $step of 7',
    step: step,
    title: title,
    body: body,
    skipLabel: 'Skip guide',
    onSkip: () {},
    control: control,
    side: side,
    arrowX: arrowX,
    outlined: outlined,
    semanticsLabel: 'Practice guide, step $step of 7',
  );
  if (maxHeight != null) {
    note = ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: note,
    );
  }
  // Room for the arrow, 6 dp over the edge.
  return Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
    child: note,
  );
}

/// The Add 5 sample clips button, lit.
Widget _film() => TtCoachGlow(
  radius: 28,
  child: TtButton(
    label: 'Add 5 sample clips',
    icon: Symbols.movie_rounded,
    onPressed: () {},
  ),
);

/// The glow never settles: show it 0.4 s into a breath.
Future<void> _pumpGlow(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  ttGoldenTest(
    'Coach note',
    fileName: 'coach_note',
    scenarios: [
      TtScenario('arrow up (note below the control)', _note()),
      TtScenario(
        'no arrow, outlined (the nudge)',
        _note(side: null, outlined: true),
      ),
      TtScenario(
        'step 1, a short note',
        _note(
          step: 1,
          title: 'Welcome.',
          body: 'This is a short practice run.',
          arrowX: 150,
        ),
      ),
      TtScenario('step 7, a long note', _note(step: 7, body: _long)),
    ],
  );

  ttGoldenTest(
    'Coach note above the control',
    fileName: 'coach_note_above',
    brightnesses: const [Brightness.light],
    scenarios: [
      TtScenario(
        'arrow down (note above the control)',
        _note(side: TtCoachSide.above, arrowX: 230),
      ),
    ],
  );

  ttGoldenTest(
    'Coach note with the glowing button',
    fileName: 'coach_note_control',
    pumpBeforeTest: _pumpGlow,
    scenarios: [
      TtScenario(
        'step 2, the button breathing (0.4 s in)',
        _note(
          step: 2,
          title: 'Film five clips.',
          body:
              'Tap the button and five sample clips arrive, as if you had '
              'just filmed them.',
          control: _film(),
        ),
      ),
      TtScenario(
        'animations removed: a still ring',
        _Reduced(
          child: _note(
            step: 2,
            title: 'Film five clips.',
            body: 'Tap the button and five sample clips arrive.',
            control: _film(),
          ),
        ),
      ),
    ],
  );

  ttGoldenTest(
    'Coach note capped to a short room (it scrolls)',
    fileName: 'coach_note_2x',
    scenarios: [
      TtScenario(
        'a long body in 300 dp',
        _note(body: _long, maxHeight: 300),
        // The 2x column is the same width: the note wraps, it never grows
        // sideways.
      ),
      TtScenario(
        'the control stays under the text',
        _note(
          step: 2,
          title: 'Film five clips.',
          body: _long,
          control: _film(),
          maxHeight: 340,
        ),
      ),
    ],
    pumpBeforeTest: _pumpGlow,
  );

  ttGoldenTest(
    'Coach step row on a page',
    fileName: 'coach_step_row',
    scenarios: const [
      TtScenario('with Skip guide', _Row(skip: true)),
      TtScenario('without', _Row(skip: false)),
      TtScenario('step 1', _Row(skip: true, step: 1)),
    ],
  );
}

class _Row extends StatelessWidget {
  const new({required this.skip, this.step = 4});

  final bool skip;
  final int step;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24),
    child: TtCoachStepRow(
      stepLabel: 'Step $step of 7',
      step: step,
      skipLabel: 'Skip guide',
      onSkip: skip ? () {} : null,
      onPage: true,
    ),
  );
}

class _Reduced extends StatelessWidget {
  const new({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: true),
    child: child,
  );
}
