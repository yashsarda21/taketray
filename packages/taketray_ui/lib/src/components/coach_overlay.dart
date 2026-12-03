import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:taketray_ui/src/components/coach_note.dart';
import 'package:taketray_ui/src/theme/tt_metrics.dart';
import 'package:taketray_ui/src/theme/tt_motion.dart';
import 'package:taketray_ui/src/theme/tt_theme_data.dart';

/// How a lit control is lit.
enum TtCoachLight {
  /// The ring and halo; pointers on the control reach it.
  tap,

  /// No ring and no halo; a tap on the control nudges the note (step 2's
  /// Shooting mode card: look, don't tap).
  look,

  /// The ring round a group; pointers reach whichever row is tapped (step 6's
  /// editor list).
  group,
}

/// How the hole reaches a new control.
enum TtCoachMove {
  /// The hole glides from the old control to the new one (same screen).
  glide,

  /// The hole goes, and pops onto the new control when it appears (another
  /// screen).
  pop,
}

/// Builds the note for the overlay: once with `side` null (to measure it),
/// then with the placement's side and arrow (F8, D-215).
typedef TtCoachNoteBuilder = TtCoachNote Function(
  TtCoachSide? side,
  double arrowX,
);

/// What TalkBack hears and does for the lit control, re-exposed over the
/// hole: the overlay hides the screen under it from TalkBack.
///
/// Two proxies are equal when they read the same; [onActivate] counts only by
/// whether there is one.
@immutable
class TtCoachProxy {
  /// A proxy read as [label]: a switch when [toggled] is given, otherwise a
  /// button; a double-tap runs [onActivate]. A group gives its rows as
  /// [items], top to bottom.
  const new({
    required this.label,
    this.toggled,
    this.enabled = true,
    this.onActivate,
    this.items = const [],
  });

  /// What TalkBack says, the control's own label.
  final String label;

  /// Whether a switch is on; null for a button.
  final bool? toggled;

  /// Whether the control can be used.
  final bool enabled;

  /// What a double-tap does: the control's own action.
  final VoidCallback? onActivate;

  /// A group's rows, top to bottom; empty for one control.
  final List<TtCoachProxy> items;

  @override
  bool operator ==(Object other) =>
      other is TtCoachProxy &&
      other.label == label &&
      other.toggled == toggled &&
      other.enabled == enabled &&
      (other.onActivate == null) == (onActivate == null) &&
      listEquals(other.items, items);

  @override
  int get hashCode => Object.hash(
    label,
    toggled,
    enabled,
    onActivate == null,
    Object.hashAll(items),
  );
}

/// The lit-able controls on screen, by id. It notifies its listeners when one
/// comes or goes.
class TtCoachTargets extends ChangeNotifier {
  final Map<String, List<_TtCoachTargetState>> _byId = {};
  var _disposed = false;

  void _add(String id, _TtCoachTargetState target) {
    (_byId[id] ??= []).add(target);
    notifyListeners();
  }

  void _remove(String id, _TtCoachTargetState target) {
    final list = _byId[id];
    if (list == null || !list.remove(target)) return;
    if (list.isEmpty) _byId.remove(id);
    if (!_disposed) notifyListeners();
  }

  /// The control registered as [id]: its bounds in [ancestor]'s space (any
  /// render box in the same tree), its corner radius and its proxy; null when
  /// there is none, or it has not been laid out. With two under one id (a
  /// route on its way out), the one registered last.
  ({Rect rect, double radius, TtCoachProxy? proxy})? find(
    String id,
    RenderBox ancestor,
  ) {
    final list = _byId[id];
    if (list == null || !ancestor.attached) return null;
    for (final target in list.reversed) {
      final box = target.context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final transform = box.getTransformTo(ancestor);
      if (transform.determinant() == 0) continue;
      return (
        rect: MatrixUtils.transformRect(transform, Offset.zero & box.size),
        radius: target.widget.radius,
        proxy: target.widget.proxy,
      );
    }
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Gives the [TtCoachTarget]s under it the [targets] to register with.
class TtCoachScope extends InheritedWidget {
  /// A scope for [targets].
  const new({required this.targets, required super.child, super.key});

  /// Where the targets under this scope register.
  final TtCoachTargets targets;

  /// The nearest scope's targets, or null outside any scope.
  static TtCoachTargets? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TtCoachScope>()?.targets;

  @override
  bool updateShouldNotify(TtCoachScope oldWidget) =>
      oldWidget.targets != targets;
}

/// Registers [child] as [id] with the nearest [TtCoachScope], so the coach
/// overlay can light it.
///
/// It builds [child] in a `KeyedSubtree(key: ValueKey(id))` and nothing else,
/// with a scope or without one: in the real app, with no scope, nothing
/// changes. [radius] is [child]'s corner radius (the hole adds 6 dp to it)
/// and [proxy] is what TalkBack hears and does for it while it is lit.
class TtCoachTarget extends StatefulWidget {
  /// A target called [id] around [child].
  const new({
    required this.id,
    required this.child,
    this.radius = 0,
    this.proxy,
    super.key,
  });

  /// The name the overlay lights it by.
  final String id;

  /// The control.
  final Widget child;

  /// The control's corner radius.
  final double radius;

  /// What TalkBack hears and does for the control while it is lit.
  final TtCoachProxy? proxy;

  @override
  State<TtCoachTarget> createState() => _TtCoachTargetState();
}

class _TtCoachTargetState extends State<TtCoachTarget> {
  TtCoachTargets? _targets;
  String? _id;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final targets = TtCoachScope.maybeOf(context);
    if (targets == _targets) return;
    _unregister();
    _targets = targets;
    _register();
  }

  @override
  void didUpdateWidget(TtCoachTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id == widget.id) return;
    _unregister();
    _register();
  }

  @override
  void dispose() {
    _unregister();
    super.dispose();
  }

  void _register() {
    final targets = _targets;
    if (targets == null) return;
    _id = widget.id;
    targets._add(widget.id, this);
  }

  void _unregister() {
    final id = _id;
    if (id != null) _targets?._remove(id, this);
    _id = null;
  }

  @override
  Widget build(BuildContext context) =>
      KeyedSubtree(key: ValueKey(widget.id), child: widget.child);
}

/// The practice guide's overlay: the screen dimmed but for a hole round the
/// lit control, a ring and halo on it, and the note beside it.
///
/// Put it **above** the navigator, as a sibling of the route stack, never
/// around it: it is never an `Opacity` over the app (the Phase 12 glass rule).
/// It uses no `BackdropFilter`.
///
/// - **Dim:** black (`TtColors.coachScrim`) at [scrimOpacity] everywhere but
///   the hole. **Hole:** `coachHoleOf` the control registered as [litId],
///   with `coachHoleRadius`. The control's bounds are read again after every
///   frame the app draws, so scrolling, the keyboard, 2x text and route
///   transitions move the hole; the read never asks for a frame itself. With
///   [litId] null, or no such control yet, it is the dim alone.
/// - **Ring and halo:** [TtCoachGlow] round the hole for [TtCoachLight.tap]
///   and [TtCoachLight.group], none for [TtCoachLight.look]; a still ring at
///   reduced motion.
/// - **Hit testing:** a tap on the lit control's own bounds reaches it (tap
///   and group), once the hole is on it; a drag or fling that starts there is
///   held by the dim, so the page under it never scrolls (R14-21). Anywhere
///   else, the hole's margin included, every pointer is absorbed and a tap
///   calls [onBlockedTap] (F6). The note takes its own taps, and is placed
///   against the hole clamped to the screen, so it never leaves it.
/// - **The note** comes from [note], measured with no side, then placed by
///   `placeCoachNote` 16 dp in, `coachNoteWidthOf` wide, never over the hole.
/// - **Motion:** the dim fades in over `medium2`; the note comes in over
///   `short4`, moving 8 dp toward the hole. A [TtCoachMove.glide] moves the
///   hole over `medium2` (emphasized) and crossfades the note; a
///   [TtCoachMove.pop] drops the hole until the new control appears, then
///   brings the ring in from 10 dp over `medium1`, then the note. A change of
///   [nudge] plays the nudge: the note scales to 1.03 and back in 240 ms,
///   with a 3 dp outline for 600 ms, and the halo flashes once. At reduced
///   motion the hole jumps, notes only fade (150 ms) and a nudge is the
///   outline alone.
/// - **TalkBack:** everything under the overlay is hidden
///   (`BlockSemantics`). The note reads first, then a proxy over the hole
///   that says and does what the control does ([TtCoachProxy], sorted 1),
///   then Skip guide. The note's text is a live region, so each new note is
///   announced once; the overlay sends no announcement of its own.
/// - [visible] false (under the Leave dialog) draws nothing and absorbs
///   nothing.
class TtCoachOverlay extends StatefulWidget {
  /// An overlay lighting [litId] among [targets].
  const new({
    required this.targets,
    required this.litId,
    required this.light,
    required this.move,
    required this.scrimOpacity,
    required this.note,
    required this.onBlockedTap,
    this.nudge = 0,
    this.video = false,
    this.visible = true,
    super.key,
  });

  /// The controls that can be lit.
  final TtCoachTargets targets;

  /// The control to light; null for the dim alone (a route is settling).
  final String? litId;

  /// How it is lit.
  final TtCoachLight light;

  /// How the hole reaches a new [litId].
  final TtCoachMove move;

  /// The dim's opacity: `TtMetrics.coachScrimLight`, `coachScrimDark` or
  /// `coachScrimVideo`.
  final double scrimOpacity;

  /// Builds the note for a side and an arrow position.
  final TtCoachNoteBuilder note;

  /// Called for a tap outside the lit control, or on a [TtCoachLight.look]
  /// control.
  final VoidCallback onBlockedTap;

  /// Bump it to play the nudge.
  final int nudge;

  /// Whether the screen is a video one (the note keeps 40 dp from the top).
  final bool video;

  /// Whether the overlay is shown; false draws and absorbs nothing.
  final bool visible;

  @override
  State<TtCoachOverlay> createState() => _TtCoachOverlayState();
}

class _TtCoachOverlayState extends State<TtCoachOverlay>
    with TickerProviderStateMixin {
  // The first show's dim, the glide, the pop, the note coming in and the
  // note going (a crossfade), and the nudge.
  late final AnimationController _dim = AnimationController(vsync: this);
  late final AnimationController _glide = AnimationController(
    vsync: this,
    value: 1,
  );
  late final AnimationController _pop = AnimationController(vsync: this);
  late final AnimationController _noteIn = AnimationController(vsync: this);
  late final AnimationController _noteOut = AnimationController(vsync: this);
  late final AnimationController _nudge = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: TtMetrics.coachNudgeOutlineMillis.round()),
  );
  late final Listenable _ticks = Listenable.merge([
    _dim,
    _glide,
    _pop,
    _noteIn,
    _noteOut,
    _nudge,
  ]);

  var _started = false;

  // The lit control, as last read: its id, bounds in the overlay, radius and
  // proxy. Null bounds: no hole.
  String? _shownId;
  Rect? _rect;
  double _radius = 0;
  TtCoachProxy? _proxy;
  // Where the glide started.
  RRect? _glideFrom;
  // A hole has been shown once, so the next one pops in.
  var _shownBefore = false;

  // The note on screen: which control and title it is for, and the side and
  // arrow its placement gave.
  (String, String)? _noteKey;
  TtCoachSide? _side;
  double _arrowX = 0;
  // The last note built and its hole, for the crossfade; the one going.
  TtCoachNote? _lastNote;
  Rect? _lastHole;
  TtCoachNote? _outgoing;
  Rect? _outgoingHole;

  TtMotion get _motion => context.tt.motion;

  Duration get _noteFade => _motion.isReduced
      ? Duration(milliseconds: TtMetrics.coachReducedFadeMillis.round())
      : _motion.short4;

  @override
  void initState() {
    super.initState();
    widget.targets.addListener(_onTargets);
    _pop.addStatusListener((status) {
      if (status == AnimationStatus.completed) setState(_syncNote);
    });
    _noteOut.addStatusListener((status) {
      if (status != AnimationStatus.completed) return;
      setState(() {
        _outgoing = null;
        _outgoingHole = null;
      });
    });
    SchedulerBinding.instance.addPostFrameCallback(_frame);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // The first show: the dim fades in (fades stay at reduced motion).
    _dim
      ..duration = _motion.isReduced
          ? Duration(milliseconds: TtMetrics.coachReducedFadeMillis.round())
          : _motion.medium2
      ..forward();
  }

  @override
  void didUpdateWidget(TtCoachOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.targets != widget.targets) {
      oldWidget.targets.removeListener(_onTargets);
      widget.targets.addListener(_onTargets);
    }
    if (oldWidget.litId != widget.litId) {
      // A glide keeps the hole until the read finds the new control; a pop,
      // or no control, drops it now.
      if (widget.move == TtCoachMove.pop || widget.litId == null) {
        _clearHole();
      }
    } else {
      // A new note on the same control.
      _syncNote();
    }
    if (oldWidget.nudge != widget.nudge) _nudge.forward(from: 0);
  }

  @override
  void dispose() {
    widget.targets.removeListener(_onTargets);
    _dim.dispose();
    _glide.dispose();
    _pop.dispose();
    _noteIn.dispose();
    _noteOut.dispose();
    _nudge.dispose();
    super.dispose();
  }

  /// After every frame the app draws: read the lit control again. It adds
  /// itself for the next frame and never schedules one.
  void _frame(Duration _) {
    if (!mounted) return;
    _read();
    SchedulerBinding.instance.addPostFrameCallback(_frame);
  }

  /// A control came or went. During a build, layout or paint the frame's own
  /// read follows; otherwise read now.
  void _onTargets() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      return;
    }
    _read();
  }

  void _read() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final id = widget.litId;
    final found = id == null ? null : widget.targets.find(id, box);
    if (found == null || id == null) {
      if (_rect != null) setState(_clearHole);
      return;
    }
    if (id != _shownId || _rect == null) {
      setState(() => _show(id, found, box.size));
      return;
    }
    if (found.rect != _rect ||
        found.radius != _radius ||
        found.proxy != _proxy) {
      setState(() {
        _rect = found.rect;
        _radius = found.radius;
        _proxy = found.proxy;
      });
    } else {
      // The same, but keep its latest action.
      _proxy = found.proxy;
    }
  }

  /// Lights the control [id], found at [found], in an area of [area].
  void _show(
    String id,
    ({Rect rect, double radius, TtCoachProxy? proxy}) found,
    Size area,
  ) {
    final from = _holeIn(area);
    if (from != null && widget.move == TtCoachMove.glide) {
      _glideFrom = from;
      _glide
        ..duration = _motion.medium2
        ..forward(from: 0);
    } else {
      _glideFrom = null;
      _glide.value = 1;
      if (_shownBefore) {
        _pop
          ..duration = _motion.medium1
          ..forward(from: 0);
      }
    }
    _shownBefore = true;
    _shownId = id;
    _rect = found.rect;
    _radius = found.radius;
    _proxy = found.proxy;
    _syncNote();
  }

  void _clearHole() {
    _shownId = null;
    _rect = null;
    _proxy = null;
    _glideFrom = null;
    _glide.value = 1;
    _pop.stop();
    _noteKey = null;
    _lastNote = null;
    _lastHole = null;
    _outgoing = null;
    _outgoingHole = null;
    _noteIn.value = 0;
    _noteOut.stop();
  }

  /// Brings in the note for the lit control, crossfading from the one on
  /// screen, unless it is the same note or the pop has not finished.
  void _syncNote() {
    final id = _shownId;
    if (id == null || _rect == null || _pop.isAnimating) return;
    final key = (id, widget.note(null, 0).title);
    if (key == _noteKey) return;
    final going = _noteKey == null ? null : _lastNote;
    if (going != null) {
      _outgoing = going;
      _outgoingHole = _lastHole;
      _noteOut
        ..duration = _noteFade
        ..forward(from: 0);
    }
    _noteKey = key;
    _side = null;
    _arrowX = 0;
    _noteIn
      ..duration = _noteFade
      ..forward(from: 0);
  }

  void _placed(TtCoachPlacement placement) {
    if (!mounted) return;
    if (placement.side == _side && placement.arrowX == _arrowX) return;
    setState(() {
      _side = placement.side;
      _arrowX = placement.arrowX;
    });
  }

  /// The hole round the lit control now: where the control is, or on its way
  /// there in a glide.
  RRect? _holeIn(Size area) {
    final live = _liveHole(area);
    final from = _glideFrom;
    if (live == null || from == null) return live;
    final t = Curves.easeInOutCubicEmphasized.transform(_glide.value);
    return RRect.lerp(from, live, t);
  }

  RRect? _liveHole(Size area) {
    final rect = _rect;
    if (rect == null) return null;
    final hole = coachHoleOf(rect, area);
    return RRect.fromRectAndRadius(
      hole,
      Radius.circular(coachHoleRadius(_radius, hole.size)),
    );
  }

  @override
  Widget build(BuildContext context) => SizedBox.expand(
    child: Offstage(
      offstage: !widget.visible,
      child: BlockSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) => AnimatedBuilder(
            animation: _ticks,
            builder: (context, _) => _layers(context, constraints.biggest),
          ),
        ),
      ),
    ),
  );

  Widget _layers(BuildContext context, Size area) {
    final tt = context.tt;
    final reduced = tt.motion.isReduced;
    final hole = _holeIn(area);
    final rect = _rect;
    final rings = widget.light != TtCoachLight.look;
    final popping = _pop.isAnimating;
    final dimIn = tt.motion.standard.transform(_dim.value);

    ({double spread, double alpha})? pop;
    if (hole != null && rings && popping) {
      final t = tt.motion.emphasizedDecelerate.transform(_pop.value);
      pop = (
        spread: lerpDouble(
          TtMetrics.coachPopSpread,
          TtMetrics.coachRingWidth,
          t,
        )!,
        alpha: t,
      );
    }
    final flash = hole != null && rings && !reduced && _nudge.isAnimating
        ? _flashAt(_nudge.value, tt.motion.standard)
        : null;

    final proxy = _proxy;
    final live = _liveHole(area)?.outerRect;
    final noteShown = rect != null && live != null && _noteKey != null;

    return Stack(
      fit: StackFit.expand,
      children: [
        _CoachDim(
          key: const ValueKey('tt-coach-dim'),
          color: tt.colors.coachScrim.withValues(
            alpha: widget.scrimOpacity * dimIn,
          ),
          hole: hole,
          // Only once the hole is on the control: not before the read finds
          // a new one, nor while the hole glides to it.
          pass:
              rings &&
                  hole != null &&
                  _shownId == widget.litId &&
                  !_glide.isAnimating
              ? rect
              : null,
          glow: tt.colors.coachGlow,
          pop: pop,
          flash: flash,
          onBlockedTap: widget.onBlockedTap,
        ),
        if (hole != null && rings && !popping)
          Positioned.fromRect(
            key: const ValueKey('tt-coach-glow'),
            rect: hole.outerRect,
            child: FadeTransition(
              opacity: _dim,
              child: TtCoachGlow(
                radius: hole.tlRadiusX,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        if (rect != null && proxy != null)
          Positioned.fromRect(
            key: const ValueKey('tt-coach-proxy'),
            rect: rect,
            child: _proxyNode(proxy),
          ),
        if (_outgoing case final going?)
          Positioned.fill(
            key: const ValueKey('tt-coach-outgoing'),
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: FadeTransition(
                  opacity: ReverseAnimation(_noteOut),
                  child: _NotePlacer(
                    hole: _outgoingHole ?? Rect.zero,
                    insets: MediaQuery.viewPaddingOf(context),
                    video: widget.video,
                    side: going.side,
                    arrowX: going.arrowX,
                    child: going,
                  ),
                ),
              ),
            ),
          ),
        if (noteShown)
          Positioned.fill(
            key: const ValueKey('tt-coach-note'),
            child: _NotePlacer(
              hole: live,
              insets: MediaQuery.viewPaddingOf(context),
              video: widget.video,
              side: _side,
              arrowX: _arrowX,
              onPlaced: _placed,
              child: _note(context, live),
            ),
          ),
      ],
    );
  }

  /// The note, coming in and nudged.
  Widget _note(BuildContext context, Rect hole) {
    final tt = context.tt;
    final reduced = tt.motion.isReduced;
    // Until the read finds the next control, the note on screen stays as it
    // was (its builder may already speak of the next one).
    final held = _shownId != widget.litId ? _lastNote : null;
    var note = held ?? widget.note(_side, _arrowX);
    _lastNote = note;
    if (held == null) _lastHole = hole;
    final nudging = _nudge.isAnimating;
    if (nudging) note = _outlined(note);

    final enter = reduced
        ? tt.motion.standard.transform(_noteIn.value)
        : tt.motion.emphasizedDecelerate.transform(_noteIn.value);
    // It moves toward the hole: up when it is below, down when above.
    final away = _side == TtCoachSide.above ? -1.0 : 1.0;
    final offset = reduced
        ? 0.0
        : (1 - enter) * TtMetrics.coachNoteEnterOffset * away;
    final scale = reduced || !nudging
        ? 1.0
        : _nudgeScaleAt(_nudge.value, tt.motion.standard);

    return FadeTransition(
      key: const ValueKey('tt-coach-note-fade'),
      opacity: AlwaysStoppedAnimation(enter),
      child: Transform.translate(
        offset: Offset(0, offset),
        child: Transform.scale(
          key: const ValueKey('tt-coach-note-scale'),
          scale: scale,
          child: note,
        ),
      ),
    );
  }

  /// The proxy over the hole: the control's label, role and action.
  Widget _proxyNode(TtCoachProxy proxy) {
    if (proxy.items.isEmpty) {
      return Semantics(
        container: true,
        sortKey: const OrdinalSortKey(1),
        label: proxy.label,
        button: proxy.toggled == null,
        toggled: proxy.toggled,
        enabled: proxy.enabled,
        onTap: proxy.enabled && proxy.onActivate != null
            ? () => _proxy?.onActivate?.call()
            : null,
        child: const SizedBox.expand(),
      );
    }
    return Semantics(
      container: true,
      sortKey: const OrdinalSortKey(1),
      explicitChildNodes: true,
      label: proxy.label,
      child: Column(
        children: [
          for (var k = 0; k < proxy.items.length; k++)
            Expanded(
              child: Semantics(
                container: true,
                sortKey: OrdinalSortKey(k.toDouble()),
                label: proxy.items[k].label,
                button: proxy.items[k].toggled == null,
                toggled: proxy.items[k].toggled,
                enabled: proxy.items[k].enabled,
                onTap:
                    proxy.items[k].enabled && proxy.items[k].onActivate != null
                    ? () => _itemOf(k)?.onActivate?.call()
                    : null,
                child: const SizedBox.expand(),
              ),
            ),
        ],
      ),
    );
  }

  /// Row [k] of the lit group as last read, so a double-tap runs its latest
  /// action.
  TtCoachProxy? _itemOf(int k) {
    final items = _proxy?.items;
    return items == null || k >= items.length ? null : items[k];
  }
}

/// [note] with the nudge's 3 dp outline.
TtCoachNote _outlined(TtCoachNote note) => TtCoachNote(
  key: note.key,
  stepLabel: note.stepLabel,
  step: note.step,
  stepCount: note.stepCount,
  title: note.title,
  body: note.body,
  skipLabel: note.skipLabel,
  onSkip: note.onSkip,
  control: note.control,
  side: note.side,
  arrowX: note.arrowX,
  outlined: true,
  semanticsLabel: note.semanticsLabel,
);

/// The note's scale at [t] (0 to 1 through the 600 ms nudge): 1 to 1.03 by
/// 40 % of its 240 ms and back to 1 (`guide.css` `@keyframes gdNudge`), each
/// leg shaped by [curve].
double _nudgeScaleAt(double t, Curve curve) {
  final own =
      (t * TtMetrics.coachNudgeOutlineMillis / TtMetrics.coachNudgeMillis)
          .clamp(0.0, 1.0);
  const grow = TtMetrics.coachNudgeScale - 1;
  const peak = TtMetrics.coachNudgeScalePeakAt;
  if (own <= peak) return 1 + grow * curve.transform(own / peak);
  return 1 + grow * (1 - curve.transform((own - peak) / (1 - peak)));
}

/// The halo's flash at [t] (0 to 1 through the nudge): out to 8 dp at 70 % by
/// 35 %, then back to nothing (`guide.css` `@keyframes gdFlash`), each leg
/// shaped by [curve].
({double spread, double alpha}) _flashAt(double t, Curve curve) {
  const peak = TtMetrics.coachFlashPeakAt;
  final k = t <= peak
      ? curve.transform(t / peak)
      : 1 - curve.transform((t - peak) / (1 - peak));
  return (
    spread: TtMetrics.coachFlashSpread * k,
    alpha: TtMetrics.coachFlashOpacity * k,
  );
}

/// The dim as it is painted now, for tests: the hole, the dim's colour, the
/// bounds that let pointers through, and the pop's ring and the flash when
/// they run.
typedef CoachDimState = ({
  RRect? hole,
  Color color,
  Rect? pass,
  ({double spread, double alpha})? pop,
  ({double spread, double alpha})? flash,
});

/// The state of the overlay's dim, whose render object is [dim] (the widget
/// keyed `ValueKey('tt-coach-dim')`).
@visibleForTesting
CoachDimState coachDimOf(RenderObject dim) {
  final d = dim as _RenderCoachDim;
  return (
    hole: d.hole,
    color: d.color,
    pass: d.pass,
    pop: d.pop,
    flash: d.flash,
  );
}

/// The dim, with its hole, the pop's ring and the nudge's flash, and the
/// pointer rules.
class _CoachDim extends LeafRenderObjectWidget {
  const new({
    required this.color,
    required this.hole,
    required this.pass,
    required this.glow,
    required this.pop,
    required this.flash,
    required this.onBlockedTap,
    super.key,
  });

  final Color color;
  final RRect? hole;
  final Rect? pass;
  final Color glow;
  final ({double spread, double alpha})? pop;
  final ({double spread, double alpha})? flash;
  final VoidCallback onBlockedTap;

  @override
  _RenderCoachDim createRenderObject(BuildContext context) => _RenderCoachDim(
    color: color,
    hole: hole,
    pass: pass,
    glow: glow,
    pop: pop,
    flash: flash,
    onBlockedTap: onBlockedTap,
  );

  @override
  void updateRenderObject(BuildContext context, _RenderCoachDim renderObject) {
    renderObject
      ..color = color
      ..hole = hole
      ..pass = pass
      ..glow = glow
      ..pop = pop
      ..flash = flash
      ..onBlockedTap = onBlockedTap;
  }
}

class _RenderCoachDim extends RenderBox {
  new({
    required this._color,
    required this._hole,
    required this.pass,
    required this._glow,
    required this._pop,
    required this._flash,
    required this.onBlockedTap,
  }) {
    _tap = TapGestureRecognizer(debugOwner: this)..onTap = () => onBlockedTap();
    _holdV = VerticalDragGestureRecognizer(debugOwner: this)..onStart = _hold;
    _holdH = HorizontalDragGestureRecognizer(debugOwner: this)..onStart = _hold;
  }

  late final TapGestureRecognizer _tap;

  // R14-21: a drag or fling that starts on the lit control is the dim's, so
  // the page under the guide never scrolls during a beat. These two join the
  // arena before anything under the overlay and take any drag; a tap leaves
  // them out and goes to the control.
  late final VerticalDragGestureRecognizer _holdV;
  late final HorizontalDragGestureRecognizer _holdH;

  static void _hold(DragStartDetails _) {}

  /// Pointers on these bounds go through to the control under them.
  Rect? pass;

  VoidCallback onBlockedTap;

  Color get color => _color;
  Color _color;
  set color(Color value) {
    if (value == _color) return;
    _color = value;
    markNeedsPaint();
  }

  RRect? get hole => _hole;
  RRect? _hole;
  set hole(RRect? value) {
    if (value == _hole) return;
    _hole = value;
    markNeedsPaint();
  }

  Color get glow => _glow;
  Color _glow;
  set glow(Color value) {
    if (value == _glow) return;
    _glow = value;
    markNeedsPaint();
  }

  ({double spread, double alpha})? get pop => _pop;
  ({double spread, double alpha})? _pop;
  set pop(({double spread, double alpha})? value) {
    if (value == _pop) return;
    _pop = value;
    markNeedsPaint();
  }

  ({double spread, double alpha})? get flash => _flash;
  ({double spread, double alpha})? _flash;
  set flash(({double spread, double alpha})? value) {
    if (value == _flash) return;
    _flash = value;
    markNeedsPaint();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position)) return false;
    // F6: only the lit control's own bounds let a pointer through, never the
    // hole's margin over a neighbour.
    final through = pass;
    result.add(BoxHitTestEntry(this, position));
    // On the control the dim sees the pointer (to hold a drag) but does not
    // claim it, so the hit test goes on to the control under the overlay.
    return through == null || !through.contains(position);
  }

  @override
  void handleEvent(PointerEvent event, BoxHitTestEntry entry) {
    if (event is! PointerDownEvent) return;
    final through = pass;
    if (through != null && through.contains(entry.localPosition)) {
      _holdV.addPointer(event);
      _holdH.addPointer(event);
    } else {
      _tap.addPointer(event);
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    final area = offset & size;
    final paint = Paint()..color = _color;
    final hole = _hole?.shift(offset);
    if (hole == null) {
      canvas.drawRect(area, paint);
      return;
    }
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(area)
        ..addRRect(hole),
      paint,
    );
    if (_pop case final pop?) {
      canvas.drawDRRect(
        hole.inflate(pop.spread),
        hole,
        Paint()..color = _glow.withValues(alpha: pop.alpha),
      );
    }
    if (_flash case final flash? when flash.alpha > 0) {
      // From the ring's outer edge (`.gd-hole::after { inset: -3px }`).
      final ring = hole.inflate(TtMetrics.coachRingWidth);
      canvas.drawDRRect(
        ring.inflate(flash.spread),
        ring,
        Paint()..color = _glow.withValues(alpha: flash.alpha),
      );
    }
  }

  @override
  void dispose() {
    _tap.dispose();
    _holdV.dispose();
    _holdH.dispose();
    super.dispose();
  }
}

/// Lays the note out 16 dp in and `coachNoteWidthOf` wide, as tall as it is
/// but no taller than the larger room beside the [hole], and puts it where
/// `placeCoachNote` says. When the placement's side or arrow differs from the
/// ones the note was built with, it tells [onPlaced] after the frame.
class _NotePlacer extends SingleChildRenderObjectWidget {
  const new({
    required this.hole,
    required this.insets,
    required this.video,
    required this.side,
    required this.arrowX,
    required super.child,
    this.onPlaced,
  });

  final Rect hole;
  final EdgeInsets insets;
  final bool video;
  final TtCoachSide? side;
  final double arrowX;
  final ValueChanged<TtCoachPlacement>? onPlaced;

  @override
  _RenderNotePlacer createRenderObject(BuildContext context) =>
      _RenderNotePlacer(
        hole: hole,
        insets: insets,
        video: video,
        side: side,
        arrowX: arrowX,
        onPlaced: onPlaced,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderNotePlacer renderObject,
  ) {
    renderObject
      ..hole = hole
      ..insets = insets
      ..video = video
      ..side = side
      ..arrowX = arrowX
      ..onPlaced = onPlaced;
  }
}

class _RenderNotePlacer extends RenderShiftedBox {
  new({
    required this._hole,
    required this._insets,
    required this._video,
    required this.side,
    required this.arrowX,
    required this.onPlaced,
  }) : super(null);

  Rect get hole => _hole;
  Rect _hole;
  set hole(Rect value) {
    if (value == _hole) return;
    _hole = value;
    markNeedsLayout();
  }

  EdgeInsets get insets => _insets;
  EdgeInsets _insets;
  set insets(EdgeInsets value) {
    if (value == _insets) return;
    _insets = value;
    markNeedsLayout();
  }

  bool get video => _video;
  bool _video;
  set video(bool value) {
    if (value == _video) return;
    _video = value;
    markNeedsLayout();
  }

  // What the note was built with; a layout that places it otherwise reports.
  TtCoachSide? side;
  double arrowX;
  ValueChanged<TtCoachPlacement>? onPlaced;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void performLayout() {
    size = constraints.biggest;
    final note = child;
    if (note == null) return;
    final hole = _onScreen(_hole, size, _insets);
    // The larger room beside the hole: a taller note is cut to it and
    // scrolls inside.
    final room = placeCoachNote(
      hole: hole,
      area: size,
      noteHeight: double.infinity,
      insets: _insets,
      video: _video,
    ).maxHeight;
    final width = coachNoteWidthOf(size);
    note.layout(
      BoxConstraints(minWidth: width, maxWidth: width, maxHeight: room),
      parentUsesSize: true,
    );
    final placed = placeCoachNote(
      hole: hole,
      area: size,
      noteHeight: note.size.height,
      insets: _insets,
      video: _video,
    );
    (note.parentData! as BoxParentData).offset = Offset(
      TtMetrics.coachNoteSide,
      placed.top,
    );
    final report = onPlaced;
    if (report != null && (placed.side != side || placed.arrowX != arrowX)) {
      SchedulerBinding.instance.addPostFrameCallback((_) => report(placed));
    }
  }
}

/// [hole] as far as the screen shows it: clamped into [area] less the system
/// bars in [insets] (R14-21). A control scrolled partly or wholly off screen
/// so never takes the note, and Skip guide in it, off screen with it: wholly
/// above, the note goes under the top bar; wholly below, over the bottom one.
Rect _onScreen(Rect hole, Size area, EdgeInsets insets) {
  final top = insets.top;
  final bottom = math.max(top, area.height - insets.bottom);
  double x(double v) => v.clamp(0, area.width);
  double y(double v) => v.clamp(top, bottom);
  return Rect.fromLTRB(
    x(hole.left),
    y(hole.top),
    x(hole.right),
    y(hole.bottom),
  );
}
