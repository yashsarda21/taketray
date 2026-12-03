import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:taketray/app.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/features/practice_guide/view_models/practice_beats.dart';
import 'package:taketray/features/practice_guide/view_models/practice_guide_controller.dart';
import 'package:taketray/features/practice_guide/view_models/practice_run.dart';
import 'package:taketray/features/tagging/view_models/tag_session_controller.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray/router/routes.dart';

import 'reel_finders.dart' show tapWhenStill;
import 'waiting.dart';

/// Finders for the practice guide's lit controls (Phase 14, D-224) that a
/// Patrol tap or wait can rely on, and the wait for a beat.
///
/// Each lit control is a `TtCoachTarget`, which builds its child in a
/// `KeyedSubtree(key: ValueKey(id))` (R14-13). The ids are the
/// [PracticeTargets] ones, so a flow finds a control by the same name the
/// guide lights it by. A control on a repeated row carries the reel's id.
///
/// **Taps while the halo runs are raw.** The ring's halo never stops, so
/// Patrol's own `tap`, which settles the screen after it, would wait its
/// whole settle time on every beat. [tapLit] waits for the control to be hit
/// and to stop moving (`tapWhenStill`), taps it once and pumps one frame.

/// The app's own words, in English (the flows run with the phone in English).
final AppLocalizations _l10n = lookupAppLocalizations(const Locale('en'));

/// The lit control registered as [id] (a [PracticeTargets] id).
Finder litTarget(String id) => find.byKey(ValueKey<String>(id));

/// Step 1 and 3's lit control: the Shooting mode switch.
Finder shootingSwitchTarget() => litTarget(PracticeTargets.shootingSwitch);

/// Step 2's card (lit to look at, not to tap).
Finder shootingCardTarget() => litTarget(PracticeTargets.shootingCard);

/// Step 2's own button on the note, **Add 5 sample clips**.
Finder addSamplesButton() => litTarget(PracticeTargets.addSamples);

/// The To tag tab of the nav pill.
Finder toTagTabTarget() => litTarget(PracticeTargets.toTagTab);

/// To tag's **Start tagging**.
Finder startTaggingTarget() => litTarget(PracticeTargets.startTagging);

/// The tag player's reel chip of the practice reel [reelId].
Finder reelChipTarget(int reelId) =>
    litTarget(PracticeTargets.reelChip(reelId));

/// The tag player's **Skip** rail button.
Finder skipTarget() => litTarget(PracticeTargets.skip);

/// The tag done page's **See your reels**.
Finder seeReelsTarget() => litTarget(PracticeTargets.seeReels);

/// The practice reel's card on Reels.
Finder reelCardTarget(int reelId) =>
    litTarget(PracticeTargets.reelCard(reelId));

/// The practice reel page's **Edit video**.
Finder editVideoTarget() => litTarget(PracticeTargets.editVideo);

/// The editor sheet's list of rows, lit as one group.
Finder editorListTarget() => litTarget(PracticeTargets.editorList);

/// The editor sheet's row of [pick] (its key, as the real sheet gives it).
Finder editorRowOf(EditorPick pick) =>
    find.byKey(ValueKey<String>('editor-row-${pick.name}'));

/// The app's own container (the person's, never the practice run's).
ProviderContainer realContainerOf(PatrolIntegrationTester $) =>
    ProviderScope.containerOf($.tester.element(find.byType(TakeTrayApp)));

/// The practice run on now, or null when none is.
PracticeRun? practiceRunOf(PatrolIntegrationTester $) =>
    realContainerOf($).read(practiceRunnerProvider);

/// The beat the guide is on, or null when no run is on.
PracticeBeat? beatNow(PatrolIntegrationTester $) =>
    practiceRunOf($)?.container.read(practiceBeatProvider);

/// What the guide reads of the practice state now, or null with no run.
PracticeFacts? factsNow(PatrolIntegrationTester $) =>
    practiceRunOf($)?.container.read(practiceFactsProvider);

/// Waits for the guide to be on [beat], with what the person sees for it on
/// the screen: its step ("Step n of 7") and its title in the note, and the
/// control it lights, which is there. The two pages the guide owns (`send`
/// and `done`) light nothing and show no note, so they are known by the
/// beat alone.
///
/// A positive wait only: it never reads "not on a beat" as a result.
Future<void> waitForBeat(
  PatrolIntegrationTester $,
  PracticeBeat beat, {
  Duration timeout = const Duration(seconds: 45),
}) => waitFor(
  $,
  () {
    if (beatNow($) != beat) return false;
    final facts = factsNow($)!;
    final lit = litTargetOf(beat, reelId: facts.reelId);
    if (lit != null && litTarget(lit).evaluate().isEmpty) return false;
    final note = noteOf(beat, facts, _l10n);
    if (note.title.isEmpty) return true;
    return find.text(_l10n.guideStep(stepOf(beat))).evaluate().isNotEmpty &&
        find.text(note.title).evaluate().isNotEmpty;
  },
  what: 'the guide to be on the $beat beat, its control lit and its note up',
  timeout: timeout,
);

/// Taps [target] once it can be hit and has stopped moving, with one frame
/// after the tap and no settling (the halo never stops).
Future<void> tapLit(PatrolIntegrationTester $, Finder target) =>
    tapWhenStill($, target);

/// Waits until the practice reel holds [kept] clips and [skipped] are in the
/// practice Skipped: a tag or a skip has gone through.
Future<void> waitForTagged(
  PatrolIntegrationTester $, {
  required int kept,
  required int skipped,
}) => waitFor($, () {
  final facts = factsNow($);
  return facts != null && facts.kept == kept && facts.skipped == skipped;
}, what: '$kept clip(s) tagged into the practice reel and $skipped skipped');

/// The clip the practice tag player shows now, or null when the player is not
/// open, its session has not loaded, or every clip is sorted.
int? tagClipNow(PatrolIntegrationTester $) {
  final run = practiceRunOf($);
  if (run == null) return null;
  final uri = run.router.state.uri;
  if (uri.path != Routes.tagPlayer) return null;
  final from = int.tryParse(uri.queryParameters[Routes.tagFromParameter] ?? '');
  return run.container
      .read(tagSessionControllerProvider(from))
      .value
      ?.currentClipId;
}

/// Waits until the tag player shows a clip other than [shown] (the next one,
/// or none once all are sorted): the tap that tagged [shown] has gone through
/// and the player moved on, so the next tap cannot land on the same clip.
Future<void> waitForNextClip(PatrolIntegrationTester $, int? shown) => waitFor(
  $,
  () => tagClipNow($) != shown,
  what: 'the tag player to move on from the clip it showed',
);
