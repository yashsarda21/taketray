import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';

/// The copy flow's words when photos are among the copies (D-205, F9).
void main() {
  testWidgets('copy strings with photos, verbatim', (tester) async {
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

    expect(
      l10n.copyStartWith('3 clips and 2 photos'),
      'Copy 3 clips and 2 photos',
    );
    expect(l10n.copyStartWith('1 photo'), 'Copy 1 photo');

    // The verb follows the number of items, not the words.
    expect(
      l10n.copySpaceNeedWith('3 clips and 2 photos', 5, '1.2 GB'),
      '3 clips and 2 photos need 1.2 GB',
    );
    expect(l10n.copySpaceNeedWith('1 photo', 1, '4 MB'), '1 photo needs 4 MB');
    expect(
      l10n.copySpaceNeedWith('1 clip and 1 photo', 2, '4 MB'),
      '1 clip and 1 photo need 4 MB',
    );
    expect(
      l10n.copyShortBodyWith('4 clips and 2 photos', 6, '1 GB', '1.2 GB'),
      '4 clips and 2 photos need 1 GB. You have 1.2 GB free.',
    );
    expect(
      l10n.copyShortBodyWith('1 photo', 1, '4 MB', '1 MB'),
      '1 photo needs 4 MB. You have 1 MB free.',
    );

    expect(
      l10n.copyAddedSnackWith('1 clip and 1 photo', 'VN'),
      '1 clip and 1 photo added to the VN folder',
    );

    // Today's strings keep today's words (characterization).
    expect(l10n.copyStart(3), 'Copy 3 clips');
    expect(l10n.copySpaceNeed(1, '4 MB'), 'This clip needs 4 MB');
    expect(
      l10n.copyShortBody(2, '4 MB', '1 MB'),
      'These 2 clips need 4 MB. You have 1 MB free.',
    );
    expect(l10n.copyAddedSnack(1, 'VN'), '1 clip added to the VN folder');
    expect(l10n.copyProgressCount(1, 2), '1 of 2 clips');
  });

  testWidgets('the photos-left-out note for an edit from before the update '
      '(R13-15)', (tester) async {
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

    expect(l10n.copyPhotosLeftOutTitle, "Photos can't join this edit");
    expect(
      l10n.copyPhotosLeftOutBody(1),
      "This edit was started before the update, so its folder can't take "
      'photos. The clips are copied without the photo. To include it, tap '
      'Done editing and start the edit again.',
    );
    expect(
      l10n.copyPhotosLeftOutBody(3),
      "This edit was started before the update, so its folder can't take "
      'photos. The clips are copied without the 3 photos. To include them, '
      'tap Done editing and start the edit again.',
    );
    expect(
      l10n.copyPhotosOnlyLeftOutBody(1),
      "This edit was started before the update, so its folder can't take "
      'photos. To include the photo, tap Done editing and start the edit '
      'again.',
    );
    expect(
      l10n.copyPhotosOnlyLeftOutBody(2),
      "This edit was started before the update, so its folder can't take "
      'photos. To include the photos, tap Done editing and start the edit '
      'again.',
    );
  });
}
