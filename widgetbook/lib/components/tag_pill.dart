import 'package:flutter/material.dart';
import 'package:taketray_ui/taketray_ui.dart';
import 'package:widgetbook/widgetbook.dart';

/// `TtTagPill`: the "Launch offer" tag and a plan's "Best value" badge.
final WidgetbookComponent ttTagPillComponent = WidgetbookComponent(
  name: 'TtTagPill',
  useCases: [
    WidgetbookUseCase(
      name: 'Playground',
      builder: (context) {
        final label = context.knobs.string(
          label: 'label',
          initialValue: 'Launch offer',
        );
        final withIcon = context.knobs.boolean(
          label: 'icon',
          initialValue: true,
        );
        final scale = context.knobs.double.slider(
          label: 'text scale',
          initialValue: 1,
          min: 1,
          max: 2,
        );
        return MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Align(
              alignment: Alignment.topLeft,
              child: TtTagPill(
                label,
                icon: withIcon ? Symbols.sell_rounded : null,
              ),
            ),
          ),
        );
      },
    ),
  ],
);
