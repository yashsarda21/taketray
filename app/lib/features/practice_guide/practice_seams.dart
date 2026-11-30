import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:taketray/domain/models/editor_app.dart';

part 'practice_seams.g.dart';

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
