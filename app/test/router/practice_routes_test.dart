import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/router/routes.dart';

void main() {
  group('the practice routes (D-217, F4)', () {
    test('the hand-off and the done page have their own locations', () {
      expect(Routes.practiceSend, '/practice/send');
      expect(Routes.practiceDone, '/practice/done');
      expect(Routes.practiceEditorParameter, 'editor');
    });

    test('practiceSendOf(pick) carries the editor by name', () {
      expect(
        Routes.practiceSendOf(EditorPick.capcut),
        '/practice/send?editor=capcut',
      );
      expect(Routes.practiceSendOf(EditorPick.vn), '/practice/send?editor=vn');
      for (final pick in EditorPick.values) {
        final uri = Uri.parse(Routes.practiceSendOf(pick));
        expect(uri.path, Routes.practiceSend);
        expect(uri.queryParameters, {
          Routes.practiceEditorParameter: pick.name,
        });
      }
    });

    test('the practice locations are not the real ones', () {
      expect(Routes.practiceSend, isNot(startsWith(Routes.reels)));
      expect(Routes.practiceDone, isNot(Routes.practiceSend));
      expect(Routes.isOnboarding(Routes.practiceSend), isFalse);
    });
  });
}
