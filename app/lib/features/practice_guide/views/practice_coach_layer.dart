import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taketray/features/practice_guide/practice_seams.dart';
import 'package:taketray/features/practice_guide/view_models/practice_beats.dart';
import 'package:taketray/features/practice_guide/view_models/practice_guide_controller.dart';
import 'package:taketray/features/practice_guide/view_models/practice_run.dart';
import 'package:taketray/features/practice_guide/views/practice_film_control.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray/router/app_router.dart';
import 'package:taketray_ui/taketray_ui.dart';

/// The practice guide's coach layer (Phase 14, D-221): the beat on screen.
///
/// It sits above the practice router, a sibling of it under the run's
/// `TtCoachScope` (R14-2), and shows `TtCoachOverlay` for the beat the
/// practice state is at (`practiceBeatProvider`):
/// - `litId` and `light` are the beat's (`litTargetOf`, `lightOf`);
/// - the dim is 38 % on the tag player's beats (`isVideoBeat`), else 62 %
///   in the light theme and 70 % in the dark;
/// - a new control on the same screen (the location's path unchanged since
///   the last one was lit) glides there; one on another screen pops in;
/// - it is hidden under the Leave dialog and on the guide's own pages
///   (`send`, `done`), which have their own text;
/// - a tap anywhere but the lit control nudges the note
///   (`PracticeGuideController.nudge`);
/// - the note: "Step n of 7", the beat's title and body (`noteOf`), Skip
///   guide (the run's `practiceEnderProvider`, so it ends once whoever asks)
///   and, on step 2, `PracticeFilmControl`.
///
/// Before a control is lit it is brought into view: when it is not wholly on
/// screen, clear of the status bar and the nav pill, the page it is on
/// scrolls it to the middle (D-216), and its ring lights only when it is
/// there (until then it is lit as `look`: no ring, no halo, nothing passes).
/// It is looked at again when the Leave dialog closes and when the window or
/// the text size changes (a rotation can push a lit control off screen). Not
/// on the tag player, whose controls never scroll.
class PracticeCoachLayer extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<PracticeCoachLayer> createState() => _PracticeCoachLayerState();
}

class _PracticeCoachLayerState extends ConsumerState<PracticeCoachLayer> {
  // The control lit last and the path it was lit on: a new one on the same
  // path glides, one on another path pops. Worked out when the facts change
  // (never in build).
  String? _litId;
  String? _litPath;
  TtCoachMove _move = TtCoachMove.pop;
  var _video = false;

  // The lit control that is in view, so its ring is on: set once it was
  // there when it was found, or once the scroll that brought it there ended.
  // It is cleared when another control is lit.
  String? _inView;

  // The control whose scroll into view is under way.
  String? _bringing;

  // The Leave dialog just closed, or the window or the text size changed (a
  // rotation, a font setting): the lit control may have been moved out of
  // view meanwhile, so it is checked once more.
  var _recheck = false;

  // The window and the text scale the control was last checked against.
  Size? _size;
  TextScaler? _scaler;

  var _watching = false;

  @override
  void initState() {
    super.initState();
    ref
      ..listenManual(practiceFactsProvider, (_, facts) => _lit(facts))
      ..listenManual(practiceLeavingProvider, (was, now) {
        if (was ?? false) _recheck = true;
      });
    _lit(ref.read(practiceFactsProvider));
    SchedulerBinding.instance.addPostFrameCallback(_frame);
    _watching = true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context);
    final scaler = MediaQuery.textScalerOf(context);
    if (_size != null && (size != _size || scaler != _scaler)) {
      _recheck = true;
    }
    _size = size;
    _scaler = scaler;
  }

  @override
  void dispose() {
    _watching = false;
    super.dispose();
  }

  /// The facts changed: which control is lit, and how the hole gets there.
  void _lit(PracticeFacts facts) {
    final beat = beatOf(facts);
    final litId = litTargetOf(beat, reelId: facts.reelId);
    _video = isVideoBeat(beat);
    if (litId == _litId) return;
    _move = facts.path == _litPath ? TtCoachMove.glide : TtCoachMove.pop;
    _litId = litId;
    _litPath = facts.path;
    _inView = null;
    _bringing = null;
    _recheck = false;
  }

  @override
  Widget build(BuildContext context) {
    final targets = TtCoachScope.maybeOf(context);
    if (targets == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final facts = ref.watch(practiceFactsProvider);
    final beat = beatOf(facts);
    final leaving = ref.watch(practiceLeavingProvider);
    final nudges = ref.watch(
      practiceGuideControllerProvider.select((g) => g.nudges),
    );
    final litId = litTargetOf(beat, reelId: facts.reelId);
    final light = context.scheme.brightness == Brightness.light;
    final step = stepOf(beat);
    final note = noteOf(beat, facts, l10n);
    return TtCoachOverlay(
      targets: targets,
      litId: litId,
      // No ring while the control is still being brought into view: it is
      // lit where it ends up, not where it was found.
      light: litId == null || litId == _inView
          ? lightOf(beat)
          : TtCoachLight.look,
      move: _move,
      scrimOpacity: _video
          ? TtMetrics.coachScrimVideo
          : light
          ? TtMetrics.coachScrimLight
          : TtMetrics.coachScrimDark,
      onBlockedTap: ref.read(practiceGuideControllerProvider.notifier).nudge,
      nudge: nudges,
      video: _video,
      visible:
          !leaving && beat != PracticeBeat.send && beat != PracticeBeat.done,
      note: (side, arrowX) => TtCoachNote(
        stepLabel: l10n.guideStep(step),
        semanticsLabel: l10n.guideNoteSemantics(step),
        step: step,
        title: note.title,
        body: note.body,
        skipLabel: l10n.guideSkipGuide,
        onSkip: () =>
            unawaited(ref.read(practiceEnderProvider).end(PracticeEnd.skip)),
        control: beat == PracticeBeat.film ? const PracticeFilmControl() : null,
        side: side,
        arrowX: arrowX,
      ),
    );
  }

  /// After every frame: brings the lit control into view, once, when it is
  /// there, and lights its ring. It never asks for a frame itself.
  void _frame(Duration _) {
    if (!_watching || !mounted) return;
    _bringIntoView();
    SchedulerBinding.instance.addPostFrameCallback(_frame);
  }

  void _lightRing(String id) {
    if (_inView != id && mounted && _litId == id) {
      setState(() => _inView = id);
    }
  }

  void _bringIntoView() {
    final id = _litId;
    if (id == null) return;
    final inView = id == _inView;
    if (inView && !_recheck) return;
    final targets = TtCoachScope.maybeOf(context);
    final box = context.findRenderObject();
    if (targets == null || box is! RenderBox || !box.hasSize) return;
    final found = targets.find(id, box);
    if (found == null) return;
    if (_video) {
      _lightRing(id);
      return;
    }
    final padding = MediaQuery.viewPaddingOf(context);
    final clear = Rect.fromLTRB(
      0,
      padding.top,
      box.size.width,
      box.size.height - TtNavPill.reservedHeight(context),
    );
    final rect = found.rect;
    if (rect.top >= clear.top && rect.bottom <= clear.bottom) {
      _recheck = false;
      _lightRing(id);
      return;
    }
    // Out of view: it scrolls to the middle of its page before it is lit.
    if (_bringing == id) return;
    final target = _targetElement(id);
    // Not built yet: looked for again after the next frame.
    if (target == null) return;
    _recheck = false;
    _bringing = id;
    if (inView) setState(() => _inView = null);
    unawaited(
      Scrollable.ensureVisible(
        target,
        alignment: 0.5,
        duration: context.tt.motion.isReduced
            ? Duration.zero
            : context.tt.motion.medium2,
        curve: context.tt.motion.standard,
      ).whenComplete(() {
        if (_litId != id) return;
        _bringing = null;
        _lightRing(id);
      }),
    );
  }

  /// The lit control's element under the practice router's navigator (the
  /// pages, sheets and dialogs): the `TtCoachTarget` registered as [id] that
  /// comes last, as `TtCoachTargets.find` takes the newest.
  Element? _targetElement(String id) {
    final root = ref
        .read(appRouterProvider)
        .routerDelegate
        .navigatorKey
        .currentContext;
    if (root is! Element) return null;
    Element? found;
    void visit(Element element) {
      final widget = element.widget;
      if (widget is TtCoachTarget && widget.id == id) found = element;
      element.visitChildElements(visit);
    }

    root.visitChildElements(visit);
    return found;
  }
}
