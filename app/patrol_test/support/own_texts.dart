/// The only texts the on-device tests look for in the notification shade:
/// TakeTray's own notification copy, word for word as `strings.xml` writes
/// it (the phone rule: only TakeTray's own notifications, by their own text).
///
/// The shade helpers (`shade.dart`) take an [OwnText], never a free string,
/// and match it exactly ([matches]), never as a part of a longer text: a
/// loose "new clip" could match another app's notification. `shade_test.dart`
/// checks every value against `strings.xml`.
final class OwnText {
  const OwnText._(this.value);

  /// The new-clips title, "{n} new clips to tag" (one: "1 new clip to tag").
  factory OwnText.newClips(int n) {
    _checkCount(n);
    return OwnText._(n == 1 ? '1 new clip to tag' : '$n new clips to tag');
  }

  /// The evening reminder's title, "You shot {n} clips today. Tag them?"
  /// (one: "You shot 1 clip today. Tag it?").
  factory OwnText.evening(int n) {
    _checkCount(n);
    return OwnText._(
      n == 1
          ? 'You shot 1 clip today. Tag it?'
          : 'You shot $n clips today. Tag them?',
    );
  }

  /// The copies reminder's text, "Done editing? Tap to clean up." (Phase 8,
  /// D-124). Its title holds the reel's name and the copies' size, so a test
  /// taps it by this line, which only TakeTray writes.
  factory OwnText.copiesBody() =>
      const OwnText._('Done editing? Tap to clean up.');

  /// The free week's day-before reminder, "Your free week ends tomorrow"
  /// (Phase 15, D-238): the title in `strings.xml` (`free_week_title`). Its
  /// **See plans** button is not matched: those words are not only
  /// TakeTray's, so the flow taps the notification by this title, whose
  /// tap opens the same Plans.
  factory OwnText.freeWeek() => const OwnText._('Your free week ends tomorrow');

  /// The exact text.
  final String value;

  /// Whether a view's [text] is exactly this text.
  bool matches(String? text) => text == value;

  static void _checkCount(int n) {
    if (n < 1) {
      throw ArgumentError.value(n, 'n', 'a notification counts 1 or more');
    }
  }
}
