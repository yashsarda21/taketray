import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/domain/models/copy_root.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';

/// The copy strings name the session's root, never a fixed one (D-204).
void main() {
  // F8: only the messages, the keys that do not start with `@`. A
  // description may name both roots for the translator.
  test('no string in app_en.arb names Movies', () {
    final arb = jsonDecode(
      File('lib/l10n/app_en.arb').readAsStringSync(),
    ) as Map<String, dynamic>;
    final naming = [
      for (final MapEntry(:key, :value) in arb.entries)
        if (!key.startsWith('@') && (value as String).contains('Movies')) key,
    ];

    expect(naming, isEmpty);
  });

  testWidgets('each copy-path string renders with Pictures and with Movies', (
    tester,
  ) async {
    late AppLocalizations l10n;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) {
            l10n = AppLocalizations.of(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    for (final root in CopyRoot.values) {
      final dir = root.dir;
      expect(
        l10n.copyProgressBytes('600 MB', '900 MB', dir, 'Goa'),
        '600 MB of 900 MB · into $dir/TakeTray/Goa',
      );
      expect(l10n.vnStep2Body(dir), 'Inside $dir › TakeTray.');
      expect(l10n.projectStep2Body(dir), "It's in $dir › TakeTray.");
      expect(
        l10n.reelEditingCopies(12, dir, 'Goa'),
        '12 copies in $dir/TakeTray/Goa',
      );
      expect(
        l10n.reelEditingCopies(1, dir, 'Goa'),
        '1 copy in $dir/TakeTray/Goa',
      );
      expect(
        l10n.reelEditingSentOnCopies('Nov 12', 3, dir, 'Goa'),
        'Sent on Nov 12 · 3 copies in $dir/TakeTray/Goa',
      );
      expect(
        l10n.reelEditingSentOnCopies('Nov 12', 1, dir, 'Goa'),
        'Sent on Nov 12 · 1 copy in $dir/TakeTray/Goa',
      );
      expect(
        l10n.editAddFolderBarDetail('300 MB', dir, 'Goa'),
        '300 MB · into $dir/TakeTray/Goa',
      );
      expect(
        l10n.deleteReelFolderCopies(3, dir, 'Goa', '900 MB'),
        'The 3 copies in $dir/TakeTray/Goa (900 MB) will also be deleted.',
      );
      expect(
        l10n.deleteReelFolderCopies(1, dir, 'Goa', '300 MB'),
        'The 1 copy in $dir/TakeTray/Goa (300 MB) will also be deleted.',
      );
      expect(l10n.copiesStorageOrphanWhere(dir), 'In $dir › TakeTray');
      final path = copyFolderPath(root, 'Goa');
      expect(
        l10n.vnCopyWhyBody(path),
        'VN needs all the clips in one folder. TakeTray copies them to '
        '$dir/TakeTray/Goa. Your original clips stay where they are.',
      );
      expect(
        l10n.projectCopyWhyBody('CapCut', path),
        'CapCut adds clips to a project from an album. TakeTray copies the '
        'clips you picked to $dir/TakeTray/Goa. Your original clips stay '
        'where they are.',
      );
    }
  });
}
