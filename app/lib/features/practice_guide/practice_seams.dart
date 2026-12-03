import 'package:logging/logging.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:taketray/domain/models/editor_app.dart';

part 'practice_seams.g.dart';

// Which way the guide ended and an error's type only (D-10).
final Logger _log = Logger('practiceEnd');

/// How a practice run ends (Phase 14, D-218): **Finish** on the done page, or
/// **Skip guide** anywhere else.
enum PracticeEnd { finish, skip }

/// Ends the practice run: clears the practice data and returns to the
/// person's own Home. The practice container overrides it; the real app never
/// reads it.
typedef PracticeExit = Future<void> Function(PracticeEnd how);

/// What the editor sheet does in a practice run instead of sending: goes to
/// the hand-off page for [pick] (R14-5).
typedef PracticeHandOff = void Function(EditorPick pick);

// The seams the real app and the practice run share (D-218). In the real app
// they keep these defaults, so a screen that asks them behaves as it always
// did; the practice container overrides them, which is the only place the
// practice differs. Practice code never touches the real container.

/// Whether this container is a practice run. False in the real app.
@Riverpod(keepAlive: true)
bool practiceMode(Ref ref) => false;

/// The practice reel's id ("My first reel"). Only a practice container has
/// one; asking in the real app is a mistake.
@Riverpod(keepAlive: true)
int practiceReelId(Ref ref) =>
    throw UnimplementedError('practice only: the practice container sets it');

/// Ends the practice run. Only a practice container has one.
@Riverpod(keepAlive: true)
PracticeExit practiceExit(Ref ref) =>
    throw UnimplementedError('practice only: the practice container sets it');

/// The editor sheet's seam: non-null only in a practice run, where a row goes
/// to the hand-off page instead of sending, sharing or copying (R14-5).
@Riverpod(keepAlive: true)
PracticeHandOff? practiceHandOff(Ref ref) => null;

/// Ends the practice run once, whichever page asks (D-218).
///
/// The guard lives here, with the seam, and not on a page: Skip guide on the
/// hand-off page, Finish on the done page and the Leave dialog (Task 7) are
/// all callers, and a page that is left while an exit runs must not let the
/// next one start another. While an exit is pending, and once it has
/// finished, [end] does nothing. An exit that fails (logged by its error type
/// only) is not ending, so it can be tried again from any page.
class PracticeEnder {
  PracticeEnder(this._exit);

  final PracticeExit _exit;
  bool _ending = false;

  /// Whether an exit is pending or has finished. A page whose button would
  /// move on (Next) does nothing then.
  bool get ending => _ending;

  Future<void> end(PracticeEnd how) async {
    if (_ending) return;
    _ending = true;
    try {
      await _exit(how);
    } on Object catch (error) {
      _ending = false;
      _log.warning(
        'Ending the guide (${how.name}) failed: ${error.runtimeType}',
      );
    }
  }
}

/// The one [PracticeEnder] of a practice container.
@Riverpod(keepAlive: true)
PracticeEnder practiceEnder(Ref ref) =>
    PracticeEnder(ref.watch(practiceExitProvider));
