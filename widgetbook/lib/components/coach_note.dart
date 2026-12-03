import 'package:flutter/material.dart';
import 'package:taketray_ui/taketray_ui.dart';
import 'package:widgetbook/widgetbook.dart';

/// A note in the 16 dp margins the overlay gives it, with room for the arrow.
Widget _frame(Widget note) =>
    Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 16), child: note);

/// The Add 5 sample clips button of step 2, lit.
Widget _film() => TtCoachGlow(
  radius: 28,
  haloSpread: TtMetrics.coachButtonHaloSpread,
  child: TtButton(
    label: 'Add 5 sample clips',
    icon: Symbols.movie_rounded,
    onPressed: () {},
  ),
);

/// `TtCoachNote`: the practice guide's note, with its arrow, its step dots
/// and Skip guide. Text scale and theme come from the toolbar.
final WidgetbookComponent ttCoachNoteComponent = WidgetbookComponent(
  name: 'TtCoachNote',
  useCases: [
    WidgetbookUseCase(
      // Not 'Playground': the use case tap test finds a use case by its
      // name, and the Overlays folder above ends with another Playground.
      name: 'Any step (knobs)',
      builder: (context) {
        final step = context.knobs.int.slider(
          label: 'step',
          initialValue: 6,
          min: 1,
          max: 7,
          divisions: 6,
        );
        final side = context.knobs.objectOrNull.dropdown<TtCoachSide>(
          label: 'arrow side (none for no arrow)',
          options: TtCoachSide.values,
          labelBuilder: (v) => v.name,
          initialOption: TtCoachSide.below,
        );
        final arrowX = context.knobs.double.slider(
          label: 'arrow left',
          initialValue: 40,
          min: 18,
          max: 296,
        );
        final title = context.knobs.string(
          label: 'title',
          initialValue: 'Open your reel.',
        );
        final body = context.knobs.string(
          label: 'body',
          initialValue: 'Every reel you plan lives here, on Reels.',
        );
        final outlined = context.knobs.boolean(label: 'outlined (the nudge)');
        final withControl = context.knobs.boolean(label: 'control');
        return _frame(
          TtCoachNote(
            stepLabel: 'Step $step of 7',
            step: step,
            title: title,
            body: body,
            skipLabel: 'Skip guide',
            onSkip: () {},
            control: withControl ? _film() : null,
            side: side,
            arrowX: arrowX,
            outlined: outlined,
            semanticsLabel: 'Practice guide, step $step of 7',
          ),
        );
      },
    ),
    WidgetbookUseCase(
      name: 'With the glowing button (step 2)',
      builder: (context) => _frame(
        TtCoachNote(
          stepLabel: 'Step 2 of 7',
          step: 2,
          title: 'Film five clips.',
          body:
              'Tap the button and five sample clips arrive, as if you had '
              'just filmed them.',
          skipLabel: 'Skip guide',
          onSkip: () {},
          control: _film(),
          side: TtCoachSide.below,
          arrowX: 60,
          semanticsLabel: 'Practice guide, step 2 of 7',
        ),
      ),
    ),
    WidgetbookUseCase(
      name: 'Above the control (arrow at the bottom)',
      builder: (context) => _frame(
        TtCoachNote(
          stepLabel: 'Step 7 of 7',
          step: 7,
          title: 'Tap Done editing.',
          body:
              'When you have edited, tell TakeTray. A practice run sends '
              'nothing.',
          skipLabel: 'Skip guide',
          onSkip: () {},
          side: TtCoachSide.above,
          arrowX: 230,
          semanticsLabel: 'Practice guide, step 7 of 7',
        ),
      ),
    ),
    WidgetbookUseCase(
      name: 'Capped to a short room (it scrolls)',
      builder: (context) => _frame(
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 260),
          child: TtCoachNote(
            stepLabel: 'Step 6 of 7',
            step: 6,
            title: 'Tap Edit video.',
            body:
                'When you are ready to edit, tap Edit video. The editor '
                'sheet opens with all four clips in the order you filmed '
                'them, and you can send them on from there. A practice run '
                'sends nothing.',
            skipLabel: 'Skip guide',
            onSkip: () {},
            side: TtCoachSide.below,
            arrowX: 120,
            semanticsLabel: 'Practice guide, step 6 of 7',
          ),
        ),
      ),
    ),
  ],
);

/// `TtCoachStepRow`: the top row alone, for the guide's full pages.
final WidgetbookComponent ttCoachStepRowComponent = WidgetbookComponent(
  name: 'TtCoachStepRow',
  useCases: [
    WidgetbookUseCase(
      name: 'Playground',
      builder: (context) {
        final step = context.knobs.int.slider(
          label: 'step',
          initialValue: 4,
          min: 1,
          max: 7,
          divisions: 6,
        );
        final skip = context.knobs.boolean(
          label: 'Skip guide',
          initialValue: true,
        );
        final onPage = context.knobs.boolean(
          label: 'on a page (page colours, 48 dp)',
          initialValue: true,
        );
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: TtCoachStepRow(
            stepLabel: 'Step $step of 7',
            step: step,
            skipLabel: 'Skip guide',
            onSkip: skip ? () {} : null,
            onPage: onPage,
          ),
        );
      },
    ),
  ],
);

/// `TtCoachGlow`: the marigold ring and breathing halo of a lit control.
/// Still ring when animations are removed.
final WidgetbookComponent ttCoachGlowComponent = WidgetbookComponent(
  name: 'TtCoachGlow',
  useCases: [
    WidgetbookUseCase(
      name: 'Playground',
      builder: (context) {
        final reduced = context.knobs.boolean(label: 'animations removed');
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Align(alignment: Alignment.topLeft, child: _film()),
          ),
        );
      },
    ),
  ],
);
