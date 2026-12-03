import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/domain/models/plan.dart';

/// Top-level locations of the three tabs.
abstract final class Routes {
  static const reels = '/reels';
  static const toTag = '/to-tag';
  static const settings = '/settings';

  /// The welcome, onboarding's first screen (Phase 10A, D-136): full screen,
  /// on the root navigator, outside the tab shell. While onboarding is not
  /// done every other location goes here (`onboardingRedirect`).
  static const welcome = '/welcome';

  /// Onboarding's video access step, pushed by the welcome's Get started.
  static const onboardingAccess = '/onboarding/access';

  /// Onboarding's notifications step, pushed after the access step.
  static const onboardingNotifications = '/onboarding/notifications';

  /// Onboarding's last step, the reels the user plans. Finishing it marks
  /// onboarding done and goes to [reels].
  static const onboardingReels = '/onboarding/reels';

  static const Set<String> _onboarding = {
    welcome,
    onboardingAccess,
    onboardingNotifications,
    onboardingReels,
  };

  /// Whether [location] is one of the four onboarding locations, with or
  /// without a query: exactly, so `/welcomex`, `/onboarding` and
  /// `/onboarding/reels/5` are not.
  static bool isOnboarding(String location) =>
      _onboarding.contains(location.split('?').first);

  /// The help screen "Notifications not arriving?" (D-107), a child of
  /// Settings, full screen above the tab shell like the tag player. Back
  /// returns to Settings.
  static const notificationsHelp = '/settings/notifications-help';

  /// The VN copies storage screen (Phase 8, D-130), a child of Settings, full
  /// screen above the tab shell like the help screen. Back returns to
  /// Settings.
  static const copiesStorage = '/settings/vn-copies';

  /// The Watched folders screen (Phase 10B, D-148), a child of Settings, full
  /// screen above the shell like the help screen. Back returns to Settings.
  static const watchedFolders = '/settings/watched-folders';

  /// The Export and import screen (Phase 10B, D-148), a child of Settings,
  /// full screen above the shell like the help screen. Back returns to
  /// Settings.
  static const backup = '/settings/backup';

  /// The Subscription page (Phase 15, D-236, hub 44), a child of Settings,
  /// full screen above the shell like the backup screen. Back returns to
  /// Settings.
  static const subscription = '/settings/subscription';

  /// The Skipped clips (D-98, D-99), inside the To tag tab
  /// so the nav pill stays; Back returns to To tag.
  static const skipped = '/to-tag/skipped';

  /// The tag player (D-97), above the tab shell. It is a child of To tag, so
  /// Back returns there.
  static const tagPlayer = '/to-tag/play';

  /// The name of the clip id in the tag player's location.
  static const tagFromParameter = 'from';

  /// The tag player's location, starting on clip [clipId] (`?from=<id>`), or
  /// on the first waiting clip when it is null.
  static String tagFrom(int? clipId) =>
      clipId == null ? tagPlayer : '$tagPlayer?$tagFromParameter=$clipId';

  /// The name of the reel id in a reel's location.
  static const reelIdParameter = 'id';

  /// The location of reel [id]'s page, under the Reels tab.
  static String reel(int id) => '$reels/$id';

  /// The name of the "ask Done editing" flag in a reel's location.
  static const reelDoneParameter = 'done';

  /// Reel [id]'s page, opened by the copies reminder (Phase 8, D-124). The
  /// page asks Done editing once when the reel still has an editing session.
  static String reelDoneEditing(int id) => '${reel(id)}?done=1';

  /// The name of the "show the References section" flag in a reel's
  /// location.
  static const reelReferencesParameter = 'refs';

  /// Reel [id]'s page at its References section (Phase 9A, D-158): the Home
  /// badge's tap. The page scrolls the section into view once and flashes it.
  static String reelReferences(int id) => '${reel(id)}?refs=1';

  /// The name of the clip id in a clip's location.
  static const clipIdParameter = 'clipId';

  /// The location of the viewer on clip [clipId] of reel [reelId], above the
  /// reel's page (`/reels/:reelId/clip/:clipId`).
  static String clip(int reelId, int clipId) => '${reel(reelId)}/clip/$clipId';

  /// Add videos' folder list (Phase 7, D-114): full screen above the tab
  /// shell, on the root navigator, so it can be opened from To tag and from a
  /// reel's page. Its target is To tag, or the reel in [addVideosReelParameter]
  /// (`?reel=<id>`). Back returns to where it was opened.
  static const addVideos = '/add-videos';

  /// Add videos' video grid, above the folder list: one folder of one volume
  /// ([addVideosVolumeParameter], [addVideosPathParameter]; no path is the
  /// volume's root), for the target in [addVideosReelParameter].
  static const addVideosFolder = '$addVideos/folder';

  /// The name of the target reel's id in an Add videos location; none means
  /// To tag.
  static const addVideosReelParameter = 'reel';

  /// The name of the folder's volume in the grid's location.
  static const addVideosVolumeParameter = 'volume';

  /// The name of the folder's relative path in the grid's location.
  static const addVideosPathParameter = 'path';

  /// The folder list's location for To tag, or for reel [reelId].
  static String addVideosTo({int? reelId}) => Uri(
    path: addVideos,
    queryParameters: reelId == null
        ? null
        : {addVideosReelParameter: '$reelId'},
  ).toString();

  /// The grid's location for the folder [relativePath] of volume
  /// [volumeName], for To tag or reel [reelId]. The path travels encoded, so
  /// any folder name works. Never log it (D-10).
  static String addVideosFolderOf(
    String volumeName,
    String relativePath, {
    int? reelId,
  }) => Uri(
    path: addVideosFolder,
    queryParameters: {
      addVideosVolumeParameter: volumeName,
      addVideosPathParameter: relativePath,
      if (reelId != null) addVideosReelParameter: '$reelId',
    },
  ).toString();

  /// Picking clips to add to a reel's editing folder (Phase 8, D-126, D-128;
  /// add mode only since D-192): full screen above the tab shell, on the root
  /// navigator, opened from a reel's page. The reel is in [editReelParameter]
  /// (`?reel=ID`) and [editAddParameter] (`&add=1`) must be there. Back
  /// returns to the reel's page.
  static const editSelect = '/edit';

  /// The name of the reel id in the picking screen's location, and in the
  /// copy screens' locations.
  static const editReelParameter = 'reel';

  /// The name of the clip ids (comma separated, in shooting order) in the
  /// space screen's and the ready screen's locations (the picking screen's
  /// location had it until D-192; one that still does shows the reel).
  static const editClipsParameter = 'clips';

  /// The name of the add-mode flag (`1`) in the picking screen's location.
  static const editAddParameter = 'add';

  /// The name of the editor (an [EditorApp] name) in the space screen's
  /// location.
  static const copyEditorParameter = 'editor';

  /// The name of the copy job's id in the progress screen's location.
  static const copyJobParameter = 'job';

  /// The picking screen for reel [reelId], in add mode (D-128, D-129): the
  /// only mode it has since D-192.
  static String editAddOf(int reelId) => Uri(
    path: editSelect,
    queryParameters: {editReelParameter: '$reelId', editAddParameter: '1'},
  ).toString();

  static final RegExp _plainDigits = RegExp(r'^[0-9]+$');

  /// The clip ids in [text] (`3,5,9`): the positive whole numbers, in the
  /// order given, each once. Anything else in it is left out; none gives an
  /// empty list.
  static List<int> clipIdsIn(String? text) {
    final ids = <int>[];
    for (final part in (text ?? '').split(',')) {
      // Plain digits only: `int.tryParse` also takes `0x10` and `+5`.
      if (!_plainDigits.hasMatch(part)) continue;
      final id = int.tryParse(part);
      if (id != null && id > 0 && !ids.contains(id)) ids.add(id);
    }
    return ids;
  }

  /// The Terms page (Phase 15, D-233): plain, read-only, full screen above the
  /// tab shell on the root navigator. Opened from Plans and from Settings ›
  /// Subscription; Back returns to where it was opened.
  static const terms = '/terms';

  /// The Privacy page (Phase 15, D-233): like [terms].
  static const privacy = '/privacy';

  /// Plans (Phase 15, D-234, hub 41): full screen above the tab shell on the
  /// root navigator. Close and Back return to whatever opened it, or go to
  /// Reels when nothing is under it (the reminder's tap, Plans once).
  static const plans = '/plans';

  /// The name of where Plans was opened from (a [PlansFrom] name) in its
  /// location. An unknown or missing value reads as [PlansFrom.settings].
  static const plansFromParameter = 'from';

  /// Plans opened [from] (`/plans?from=ended`).
  static String plansFrom(PlansFrom from) => Uri(
    path: plans,
    queryParameters: {plansFromParameter: from.name},
  ).toString();

  /// The practice guide's hand-off page (Phase 14, D-218): what happens next
  /// in real use, after the person picks an editor in the practice. Nothing
  /// is sent from it. It lives in the practice router only.
  static const practiceSend = '/practice/send';

  /// The name of the editor (an [EditorPick] name) in the hand-off page's
  /// location.
  static const practiceEditorParameter = 'editor';

  /// The hand-off page for [pick] (`/practice/send?editor=capcut`).
  static String practiceSendOf(EditorPick pick) => Uri(
    path: practiceSend,
    queryParameters: {practiceEditorParameter: pick.name},
  ).toString();

  /// The practice guide's last page (step 7), where Finish ends the run.
  static const practiceDone = '/practice/done';

  /// The VN space check (Task 10 registers the screen), above the picking
  /// screen.
  static const copySpace = '/edit/space';

  /// The space check of reel [reelId] for [editor], for [clipIds] in shooting
  /// order.
  static String copySpaceOf(
    int reelId,
    EditorApp editor,
    Iterable<int> clipIds,
  ) => Uri(
    path: copySpace,
    queryParameters: {
      editReelParameter: '$reelId',
      copyEditorParameter: editor.name,
      editClipsParameter: clipIds.join(','),
    },
  ).toString();

  /// The copy progress screen (Task 10).
  static const copyProgress = '/edit/copying';

  /// The progress of copy job [jobId].
  static String copyProgressOf(String jobId) => Uri(
    path: copyProgress,
    queryParameters: {copyJobParameter: jobId},
  ).toString();

  /// The "ready for the editor" screen (Task 10).
  static const copyReady = '/edit/ready';

  /// The ready screen of reel [reelId]. [clipIds] are the clips the copy job
  /// copied: the pictures of step 3 are those (an empty list: none). Null
  /// leaves them out of the location, and the pictures are then any clips
  /// that have a copy.
  static String copyReadyOf(int reelId, {Iterable<int>? clipIds}) => Uri(
    path: copyReady,
    queryParameters: {
      editReelParameter: '$reelId',
      if (clipIds != null) editClipsParameter: clipIds.join(','),
    },
  ).toString();
}
