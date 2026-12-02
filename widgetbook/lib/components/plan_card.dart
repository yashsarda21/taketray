import 'package:flutter/material.dart';
import 'package:taketray_ui/taketray_ui.dart';
import 'package:widgetbook/widgetbook.dart';

// Fake product details, as the design's hub screen 41 shows them.

/// `TtPlanCard / TtPlanCardSkeleton / TtPlanGroup`: the two plans of the Plans
/// screen as radio cards, with the launch offer, without it, off and loading.
final WidgetbookComponent ttPlanCardComponent = WidgetbookComponent(
  name: 'TtPlanCard / TtPlanCardSkeleton / TtPlanGroup',
  useCases: [
    WidgetbookUseCase(
      name: 'Picked, offer, loading',
      builder: (context) {
        final yearlyPicked = context.knobs.boolean(
          label: 'yearly picked',
          initialValue: true,
        );
        final offer = context.knobs.boolean(
          label: 'launch offer',
          initialValue: true,
        );
        final busy = context.knobs.boolean(label: 'busy (loading, off)');
        final scale = context.knobs.double.slider(
          label: 'text scale',
          initialValue: 1,
          min: 1,
          max: 2,
        );
        final yearly = TtPlanCard(
          name: 'Yearly',
          badge: 'Best value',
          price: offer ? '₹899' : '₹1,199',
          regularPrice: offer ? '₹1,199' : null,
          per: offer ? 'first year' : 'a year',
          sub: offer
              ? 'About ₹75 a month in your first year. Then ₹1,199 a year.'
              : 'About ₹100 a month, billed once a year',
          selected: yearlyPicked,
          onTap: () {},
          semanticsLabel: 'Yearly',
        );
        final monthly = TtPlanCard(
          name: 'Monthly',
          price: offer ? '₹129' : '₹149',
          regularPrice: offer ? '₹149' : null,
          per: 'a month',
          sub: offer
              ? 'For your first 12 months. Then ₹149 a month.'
              : 'Billed every month',
          selected: !yearlyPicked,
          onTap: () {},
          semanticsLabel: 'Monthly',
        );
        return MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: TtPlanGroup(
              label: 'Choose a plan',
              busy: busy,
              children: busy
                  ? const [TtPlanCardSkeleton(), TtPlanCardSkeleton()]
                  : [yearly, monthly],
            ),
          ),
        );
      },
    ),
    WidgetbookUseCase(
      name: 'Off (Google Play is busy)',
      builder: (context) => const Padding(
        padding: EdgeInsets.all(16),
        child: TtPlanCard(
          name: 'Monthly',
          price: '₹149',
          per: 'a month',
          sub: 'Billed every month',
          selected: false,
          onTap: null,
          semanticsLabel: 'Monthly, ₹149 a month. Billed every month',
        ),
      ),
    ),
  ],
);
