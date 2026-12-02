import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/features/subscription/views/privacy_screen.dart';
import 'package:taketray/features/subscription/views/terms_screen.dart';

import '../../support/pump_screen.dart';

/// The screenshots of the Terms and Privacy pages (Task 8, D-233), light and
/// dark at text 1x, and Terms at 2x.
///
/// **macOS only, and not on CI** (D-61): the images are made with real text on
/// the owner's Mac (`goldens/macos/`). Make or update them with
/// `tool/flutter test --update-goldens
/// test/features/subscription/legal_golden_test.dart` from `app/`.
final bool _goldens =
    Platform.isMacOS && !Platform.environment.containsKey('CI');

void main() {
  for (final (name, screen, scale, brightness, file) in [
    ('Terms, light', const TermsScreen(), 1.0, Brightness.light, 'terms_light'),
    ('Terms, dark', const TermsScreen(), 1.0, Brightness.dark, 'terms_dark'),
    (
      'Privacy, light',
      const PrivacyScreen(),
      1.0,
      Brightness.light,
      'privacy_light',
    ),
    (
      'Privacy, dark',
      const PrivacyScreen(),
      1.0,
      Brightness.dark,
      'privacy_dark',
    ),
    (
      'Terms at 2x text, light',
      const TermsScreen(),
      2.0,
      Brightness.light,
      'terms_2x_light',
    ),
  ]) {
    testWidgets(name, (tester) async {
      await pumpScreen(
        tester,
        screen,
        brightness: brightness,
        textScale: scale,
        // 1x pages show whole; 2x shows the top of the page, as a phone does.
        size: scale == 1 ? const Size(360, 900) : const Size(360, 800),
      );
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/macos/legal_$file.png'),
      );
    }, skip: !_goldens);
  }
}
