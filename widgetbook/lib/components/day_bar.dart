import 'package:flutter/material.dart';
import 'package:taketray_ui/taketray_ui.dart';
import 'package:widgetbook/widgetbook.dart';

/// `TtDayBar`: the seven segments of the free week.
final WidgetbookComponent ttDayBarComponent = WidgetbookComponent(
  name: 'TtDayBar',
  useCases: [
    WidgetbookUseCase(
      name: 'Playground',
      builder: (context) {
        final day = context.knobs.int.slider(
          label: 'day',
          initialValue: 4,
          max: 7,
        );
        return Padding(
          padding: const EdgeInsets.all(16),
          child: TtDayBar(day: day, semanticsLabel: 'Day $day of 7'),
        );
      },
    ),
  ],
);
