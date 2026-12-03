import 'package:flutter/foundation.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

/// The practice guide's beats, worked out from the practice state (Phase 14,
/// D-217): a port of `beatOf` in `design/prototype/assets/guide.js`.
///
/// The beat is never stored. It is read from the practice router's location,
/// the clips and Shooting mode, so Back, a resumed app and a re-entered
/// screen always give the beat the state is at.

/// What the guide asks the person to do, in the order of the seven steps.
enum PracticeBeat {
  on,
  film,
  off,
  tab,
  startTagging,
  tag,
  skip,
  sorted,
  reel,
  edit,
  editor,
  send,
  done,
}

/// The guide's seven steps.
const int practiceStepCount = 7;

/// The sample clips a practice run adds (`guide.js` `N`).
const int practiceSampleCount = 5;

/// The tag player's clip showing, as the beat needs it. Null in
/// [PracticeFacts.tag] while the session loads.
@immutable
class PracticeTagView {
  const PracticeTagView({required this.done, required this.currentIsBad});

  /// Every clip of the session has been tagged or skipped.
  final bool done;

  /// The clip showing is the accidental take (the one to Skip).
  final bool currentIsBad;

  @override
  bool operator ==(Object other) =>
      other is PracticeTagView &&
      other.done == done &&
      other.currentIsBad == currentIsBad;

  @override
  int get hashCode => Object.hash(done, currentIsBad);
}

/// Everything [beatOf] and [noteOf] read.
@immutable
class PracticeFacts {
  const PracticeFacts({
    required this.path,
    required this.reelId,
    required this.sheetOpen,
    required this.recorded,
    required this.pending,
    required this.shootingOn,
    required this.filming,
    required this.tag,
    required this.kept,
    required this.skipped,
  });

  /// The practice router's location path.
  final String path;

  /// "My first reel".
  final int reelId;

  /// A popup is open (the editor sheet).
  final bool sheetOpen;

  /// Sample clips landed, 0 to 5.
  final int recorded;

  /// The practice To tag.
  final int pending;

  final bool shootingOn;

  /// Step 2's clips are landing, or the 1.6 s after.
  final bool filming;

  final PracticeTagView? tag;

  /// Clips in the practice reel.
  final int kept;

  /// The practice Skipped.
  final int skipped;

  /// A value: facts that say the same are equal, so a provider that holds
  /// them tells its listeners only when something changed (T5-M3).
  @override
  bool operator ==(Object other) =>
      other is PracticeFacts &&
      other.path == path &&
      other.reelId == reelId &&
      other.sheetOpen == sheetOpen &&
      other.recorded == recorded &&
      other.pending == pending &&
      other.shootingOn == shootingOn &&
      other.filming == filming &&
      other.tag == tag &&
      other.kept == kept &&
      other.skipped == skipped;

  @override
  int get hashCode => Object.hash(
    path,
    reelId,
    sheetOpen,
    recorded,
    pending,
    shootingOn,
    filming,
    tag,
    kept,
    skipped,
  );
}

/// The location without its query or fragment: a page's beat does not depend
/// on its flags (`?from=`, `?done=`, `?refs=`, `?editor=`) or a `#`.
String _pathOf(String location) => location.split(RegExp('[?#]')).first;

/// Which beat the practice state is at: `guide.js` `beatOf`, rule for rule.
PracticeBeat beatOf(PracticeFacts f) {
  final path = _pathOf(f.path);
  // 1. The two pages the guide owns.
  if (path == Routes.practiceDone) return PracticeBeat.done;
  if (path == Routes.practiceSend) return PracticeBeat.send;
  // 2. The tag player. While its session loads, the tag note shows (the
  // prototype's loading row reads `done`; here the player is simply not
  // ready, and the person has not tagged anything).
  if (path == Routes.tagPlayer) {
    final tag = f.tag;
    if (tag == null) return PracticeBeat.tag;
    if (tag.done) return PracticeBeat.sorted;
    return tag.currentIsBad ? PracticeBeat.skip : PracticeBeat.tag;
  }
  // 3. The practice reel's page.
  if (path == Routes.reel(f.reelId)) {
    return f.sheetOpen ? PracticeBeat.editor : PracticeBeat.edit;
  }
  // 4. To tag.
  if (path == Routes.toTag) return PracticeBeat.startTagging;
  // 5. Everything filmed is tagged. Not while the clips land (F9): the
  // clips map and the To tag stream are two sources, and the stream can lag.
  if (f.recorded > 0 && f.pending == 0 && !f.filming) return PracticeBeat.reel;
  // 6. While the sample clips land (and for a moment after), step 2 stays.
  if (f.shootingOn) {
    return f.recorded >= practiceSampleCount && !f.filming
        ? PracticeBeat.off
        : PracticeBeat.film;
  }
  // 7. Shooting mode off.
  return f.recorded >= practiceSampleCount ? PracticeBeat.tab : PracticeBeat.on;
}

/// The step (1 to 7) a beat belongs to.
int stepOf(PracticeBeat beat) => switch (beat) {
  PracticeBeat.on => 1,
  PracticeBeat.film => 2,
  PracticeBeat.off => 3,
  PracticeBeat.tab || PracticeBeat.startTagging => 4,
  PracticeBeat.tag || PracticeBeat.skip || PracticeBeat.sorted => 5,
  PracticeBeat.reel ||
  PracticeBeat.edit ||
  PracticeBeat.editor ||
  PracticeBeat.send => 6,
  PracticeBeat.done => 7,
};

/// A beat's note: what to do, and what it does in real life. The two pages
/// (`send`, `done`) have their own text, so theirs are empty.
({String title, String body}) noteOf(
  PracticeBeat beat,
  PracticeFacts f,
  AppLocalizations l10n,
) => switch (beat) {
  PracticeBeat.on => (title: l10n.guideOnTitle, body: l10n.guideOnBody),
  PracticeBeat.film =>
    f.recorded >= practiceSampleCount
        ? (title: l10n.guideFilmedTitle, body: l10n.guideFilmedBody)
        : (
            title: l10n.guideFilmTitle,
            body: f.filming ? l10n.guideAdding(f.recorded) : l10n.guideFilmBody,
          ),
  PracticeBeat.off => (title: l10n.guideOffTitle, body: l10n.guideOffBody),
  PracticeBeat.tab => (title: l10n.guideTabTitle, body: l10n.guideTabBody),
  PracticeBeat.startTagging => (
    title: l10n.guideStartTaggingTitle,
    body: l10n.guideStartTaggingBody,
  ),
  PracticeBeat.tag =>
    f.kept == 0
        ? (title: l10n.guideTagTitle, body: l10n.guideTagBody)
        : (
            title: f.skipped > 0 && f.kept == 2
                ? l10n.guideBackToTagging
                : l10n.guideTagNextTitle,
            body: l10n.guideTagNextBody,
          ),
  PracticeBeat.skip => (title: l10n.guideSkipTitle, body: l10n.guideSkipBody),
  PracticeBeat.sorted => (
    title: l10n.guideSortedTitle,
    body: l10n.guideSortedBody(f.kept, f.skipped),
  ),
  PracticeBeat.reel => (title: l10n.guideReelTitle, body: l10n.guideReelBody),
  PracticeBeat.edit => (title: l10n.guideEditTitle, body: l10n.guideEditBody),
  PracticeBeat.editor => (
    title: l10n.guideEditorTitle,
    body: l10n.guideEditorBody,
  ),
  PracticeBeat.send || PracticeBeat.done => (title: '', body: ''),
};

/// The finder keys on the lit controls (R14-13). A key on a repeated control
/// carries the reel's id: two sibling chips with one key would throw.
abstract final class PracticeTargets {
  static const shootingSwitch = 'guide.shootingSwitch';
  static const shootingCard = 'guide.shootingCard';
  static const addSamples = 'guide.addSamples';
  static const toTagTab = 'guide.toTagTab';
  static const startTagging = 'guide.startTagging';
  static const skip = 'guide.skip';
  static const seeReels = 'guide.seeReels';
  static const editVideo = 'guide.editVideo';
  static const editorList = 'guide.editorList';

  static String reelChip(int reelId) => 'guide.reelChip.$reelId';

  static String reelCard(int reelId) => 'guide.reelCard.$reelId';
}

/// The control a beat lights; null on the two pages, which light nothing.
String? litTargetOf(PracticeBeat beat, {required int reelId}) => switch (beat) {
  PracticeBeat.on || PracticeBeat.off => PracticeTargets.shootingSwitch,
  PracticeBeat.film => PracticeTargets.shootingCard,
  PracticeBeat.tab => PracticeTargets.toTagTab,
  PracticeBeat.startTagging => PracticeTargets.startTagging,
  PracticeBeat.tag => PracticeTargets.reelChip(reelId),
  PracticeBeat.skip => PracticeTargets.skip,
  PracticeBeat.sorted => PracticeTargets.seeReels,
  PracticeBeat.reel => PracticeTargets.reelCard(reelId),
  PracticeBeat.edit => PracticeTargets.editVideo,
  PracticeBeat.editor => PracticeTargets.editorList,
  PracticeBeat.send || PracticeBeat.done => null,
};

/// How a beat lights its control: step 2 only looks (the note's own button
/// adds the clips), step 6's sheet lights its whole list, every other beat
/// lights one control to tap.
TtCoachLight lightOf(PracticeBeat beat) => switch (beat) {
  PracticeBeat.film => TtCoachLight.look,
  PracticeBeat.editor => TtCoachLight.group,
  _ => TtCoachLight.tap,
};

/// The beats on the full-screen tag player: the dim is 38 % and the note
/// stays 40 dp from the top.
bool isVideoBeat(PracticeBeat beat) =>
    beat == PracticeBeat.tag ||
    beat == PracticeBeat.skip ||
    beat == PracticeBeat.sorted;
