import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:taketray/features/subscription/views/privacy_screen.dart';
import 'package:taketray/features/subscription/views/terms_screen.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray/router/app_router.dart' show subscriptionRoutes;
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../support/accessibility.dart';
import '../../support/pump_screen.dart';

/// Every section of Terms, in order: its heading and its paragraph, verbatim
/// from the brief (D-233).
const termsSections = <(String, String)>[
  (
    'Your free week',
    "TakeTray is free for 7 days from the first time you open it. You don't "
        "need a card and there's nothing to sign up for.",
  ),
  (
    'Plans and prices',
    'After the free week, a monthly or yearly plan keeps tagging, sending to '
        'your editor, adding videos and new reels working. Prices are set in '
        'Google Play and shown in your currency before you pay.',
  ),
  (
    'Renewal',
    'Plans renew automatically through Google Play until you cancel. A launch '
        "offer's lower price lasts for the time it states; after that the "
        'regular price applies.',
  ),
  (
    'Cancel anytime',
    'Cancel in Google Play, under Payments & subscriptions. You keep '
        'everything until the end of the time you paid for.',
  ),
  (
    'Without a plan',
    'TakeTray becomes read-only. You can still watch your clips, open your '
        'reels, keep Shooting mode on, finish editing, delete what you want, '
        'and export or import a backup.',
  ),
  (
    'Nothing is deleted',
    'TakeTray never deletes or hides your reels or clips because a free week '
        'or a plan has ended.',
  ),
  (
    'Payments',
    'Google Play takes the payments and handles refunds and payment problems '
        'under its own terms.',
  ),
];

/// Every section of Privacy, in order (D-233).
const privacySections = <(String, String)>[
  (
    'Everything stays on your phone',
    'Your reels, clips, shot ideas and references are kept only on this '
        'phone. TakeTray has no cloud and no servers. Something leaves the '
        'phone only when you send it: clips you send to an editor or share '
        'with another app, a backup file, an error log, or a reference link '
        'you open in your browser, which then loads that page.',
  ),
  (
    'No account',
    "You don't sign up or sign in. TakeTray doesn't know who you are.",
  ),
  (
    'TakeTray uses no internet',
    "TakeTray itself has no internet permission, so it can't connect to the "
        'internet. There are no ads and no analytics.',
  ),
  (
    'Payments',
    "Payments are handled by Google Play under Google's privacy policy; "
        'TakeTray never sees your payment details. Google Play tells TakeTray '
        'on this phone whether you have a plan or a payment waiting, which '
        'plan, when it began, whether it renews and what the plans cost. '
        "TakeTray reads Google Play's purchase record on this phone only to "
        'check the purchase and confirm it with Google Play, and never keeps '
        'or shares it.',
  ),
  (
    'What TakeTray asks for',
    'Video access, to find the clips you shoot. Notifications, for your '
        'reminders. Starting after a restart, so reminders still come. Google '
        'Play billing, to buy a plan.',
  ),
];

/// The section headings: the header nodes inside the scroll view (the app
/// bar's title is not one of them).
final Finder _headings = find.descendant(
  of: find.byType(Scrollable),
  matching: find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.header == true,
  ),
);

/// The vertical position of the text [text] on screen.
double _top(WidgetTester tester, String text) =>
    tester.getTopLeft(find.text(text)).dy;

void main() {
  group('Terms', () {
    testWidgets('shows its title and seven sections in order', (tester) async {
      await pumpScreen(
        tester,
        const TermsScreen(),
        size: const Size(360, 4000),
      );
      expect(find.text('Terms'), findsOneWidget);
      var last = -1.0;
      for (final (heading, body) in termsSections) {
        expect(find.text(heading), findsOneWidget, reason: heading);
        expect(find.text(body), findsOneWidget, reason: heading);
        final top = _top(tester, heading);
        expect(top, greaterThan(last), reason: '$heading is out of order');
        // The paragraph is under its own heading.
        expect(_top(tester, body), greaterThan(top), reason: heading);
        last = _top(tester, body);
      }
      // Exactly seven headings: a section nobody listed would show here.
      expect(_headings, findsNWidgets(termsSections.length));
    });

    testWidgets('is read-only: nothing in the text can be tapped', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        const TermsScreen(),
        size: const Size(360, 4000),
      );
      // The one control on the screen is the top bar's Back.
      expect(find.bySemanticsLabel('Back'), findsOneWidget);
      final inScroll = find.descendant(
        of: find.byType(Scrollable),
        matching: find.byWidgetPredicate(
          (w) =>
              w is InkWell ||
              w is GestureDetector ||
              w is ButtonStyleButton ||
              w is Switch ||
              w is SelectableText,
        ),
      );
      expect(inScroll, findsNothing);
    });
  });

  group('Privacy', () {
    testWidgets('shows its title and five sections in order', (tester) async {
      await pumpScreen(
        tester,
        const PrivacyScreen(),
        size: const Size(360, 4000),
      );
      expect(find.text('Privacy'), findsOneWidget);
      var last = -1.0;
      for (final (heading, body) in privacySections) {
        expect(find.text(heading), findsOneWidget, reason: heading);
        expect(find.text(body), findsOneWidget, reason: heading);
        final top = _top(tester, heading);
        expect(top, greaterThan(last), reason: '$heading is out of order');
        expect(_top(tester, body), greaterThan(top), reason: heading);
        last = _top(tester, body);
      }
      expect(_headings, findsNWidgets(privacySections.length));
    });

    testWidgets('the payments sentence is verbatim, in one piece', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        const PrivacyScreen(),
        size: const Size(360, 4000),
      );
      expect(
        find.textContaining(
          "Payments are handled by Google Play under Google's privacy "
          'policy; TakeTray never sees your payment details.',
        ),
        findsOneWidget,
      );
    });
  });

  for (final (name, screen, sections, title) in [
    ('Terms', const TermsScreen(), termsSections, 'Terms'),
    ('Privacy', const PrivacyScreen(), privacySections, 'Privacy'),
  ]) {
    group('$name at large text and on a narrow phone', () {
      testWidgets(
        'at 2x every section is reachable by scrolling and nothing clips at '
        '360 dp',
        (tester) async {
          await pumpScreen(tester, screen, textScale: 2);
          // The first section is on screen; the last is not yet.
          expect(find.text(sections.first.$1), findsOneWidget);
          final list = find.byType(Scrollable).first;
          for (final (heading, body) in sections) {
            await tester.scrollUntilVisible(
              find.text(body),
              300,
              scrollable: list,
            );
            for (final text in [heading, body]) {
              final rect = tester.getRect(find.text(text));
              expect(rect.left, greaterThanOrEqualTo(0), reason: text);
              expect(rect.right, lessThanOrEqualTo(360), reason: text);
            }
          }
          // A render overflow is a thrown exception in a test.
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets('the text keeps the 16 dp gutters', (tester) async {
        await pumpScreen(tester, screen, size: const Size(360, 4000));
        for (final (heading, body) in sections) {
          for (final text in [heading, body]) {
            final rect = tester.getRect(find.text(text));
            expect(rect.left, 16, reason: text);
            expect(rect.right, lessThanOrEqualTo(360 - 16), reason: text);
          }
        }
      });

      testWidgets('meets the accessibility guidelines, light and dark', (
        tester,
      ) async {
        for (final brightness in Brightness.values) {
          await pumpScreen(
            tester,
            screen,
            brightness: brightness,
            size: const Size(360, 4000),
          );
          await expectTtAccessible(tester);
        }
      });

      testWidgets('the headings are headings for a screen reader', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await pumpScreen(tester, screen, size: const Size(360, 4000));
        for (final (heading, _) in sections) {
          expect(
            tester.getSemantics(find.text(heading)).flagsCollection.isHeader,
            isTrue,
            reason: heading,
          );
        }
        expect(find.text(title), findsOneWidget);
        handle.dispose();
      });
    });
  }

  group('The routes', () {
    Future<GoRouter> pumpRoutes(WidgetTester tester) async {
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) =>
                const Scaffold(body: Text('the opener')),
          ),
          ...subscriptionRoutes(),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: TakeTrayTheme.light(),
            debugShowCheckedModeBanner: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return router;
    }

    test('the locations are /terms and /privacy', () {
      expect(Routes.terms, '/terms');
      expect(Routes.privacy, '/privacy');
    });

    for (final (location, title) in [
      (Routes.terms, 'Terms'),
      (Routes.privacy, 'Privacy'),
    ]) {
      testWidgets('$location opens its page and Back returns to the opener', (
        tester,
      ) async {
        final router = await pumpRoutes(tester);
        unawaited(router.push<void>(location));
        await tester.pumpAndSettle();
        expect(find.text('the opener'), findsNothing);
        expect(find.text(title), findsOneWidget);

        await tester.tap(find.bySemanticsLabel('Back'));
        await tester.pumpAndSettle();
        expect(find.text('the opener'), findsOneWidget);
        expect(find.text(title), findsNothing);
      });

      testWidgets('$location opened as the only page: Back goes to Reels', (
        tester,
      ) async {
        final router = await pumpRoutes(tester);
        router.go(location);
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        expect(router.canPop(), isFalse);
        await tester.tap(find.bySemanticsLabel('Back'));
        await tester.pumpAndSettle();
        // This router has no Reels route: go_router shows its error page,
        // which is how the test sees that the screen went to `/reels`.
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          Routes.reels,
        );
      });
    }
  });
}
