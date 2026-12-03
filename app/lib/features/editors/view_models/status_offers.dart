import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:taketray/data/repositories/reels_repository.dart';
import 'package:taketray/domain/models/enums.dart';
import 'package:taketray/features/editors/view_models/copy_job_controller.dart';
import 'package:taketray/features/editors/views/mark_status_dialog.dart';
import 'package:taketray/features/shell/view_models/choosing_reel.dart';
import 'package:taketray/router/popup_route_tracker.dart';
import 'package:taketray/router/routes.dart';

part 'status_offers.g.dart';

// Reel ids, the status's enum name and error types only, never a reel name
// or a location (D-10).
final Logger _log = Logger('statusOffers');

/// How long after a send the editor has to take the front (D-212, D-213): a
/// `paused` must come within it, or nothing was handed over to edit and the
/// Ready to edit question is dropped.
// style-check: allow a wait before a question, not motion
const Duration editorFrontWindow = Duration(seconds: 2);

/// How long after Done editing "Mark {name} as Published?" waits (`app.js`:
/// `confirmDoneEditing`, 900 ms): the snack is read first (D-128, D-213).
// style-check: allow a wait before a question, not motion
const Duration publishedOfferDelay = Duration(milliseconds: 900);

/// What [judgeOffer] says about a question waiting.
enum OfferVerdict {
  /// Ask it now.
  ask,

  /// Not yet, and not gone: the send's own copy screens are on top (R14-7).
  hold,

  /// The person has moved on: forget it.
  drop,
}

/// Where the person is, as D-212 reads it.
@immutable
class OfferScene {
  const OfferScene({
    required this.location,
    required this.popupOpen,
    required this.choosingReelId,
  });

  /// The router's top location, path and query.
  final Uri location;

  /// Whether a sheet, dialog or menu is open (`PopupRouteTracker`).
  final bool popupOpen;

  /// The reel whose page is choosing clips (`ChoosingReel`), or null.
  final int? choosingReelId;
}

/// A status question waiting to be asked (D-213).
@immutable
class PendingStatusOffer {
  const PendingStatusOffer({
    required this.reelId,
    required this.status,
    required this.armedAt,
    this.copyJobId,
    this.editorInFront = false,
  });

  /// The reel it asks about.
  final int reelId;

  /// [ReelStatus.ready] (after a send) or [ReelStatus.published] (after Done
  /// editing).
  final ReelStatus status;

  /// The router's location when it was armed.
  final Uri armedAt;

  /// The photo copy job the send started (D-207, R14-7), or null.
  final String? copyJobId;

  /// Whether the app was paused within [editorFrontWindow] of the send: the
  /// editor came to the front. Always false for Published.
  final bool editorInFront;

  /// This question, with the editor noted in front.
  PendingStatusOffer get inFront => PendingStatusOffer(
    reelId: reelId,
    status: status,
    armedAt: armedAt,
    copyJobId: copyJobId,
    editorInFront: true,
  );
}

/// Whether [offer] is asked, held or dropped where [scene] says the person
/// is (D-212, R14-7 to R14-9).
///
/// - **Ready to edit:** asked on the reel's own page (`/reels/<id>`, any
///   query) with no popup and no choosing. Held on this send's copy screens:
///   the progress screen of its job (`/edit/copying?job=<copyJobId>`) and the
///   ready screen of its reel (`/edit/ready?reel=<id>`), when the send
///   started a copy job; a popup there is the copy screen's own and does not
///   count. Dropped anywhere else.
/// - **Published:** asked only at [PendingStatusOffer.armedAt] exactly (path
///   and query), with no popup and no choosing; dropped otherwise. It never
///   holds.
OfferVerdict judgeOffer(PendingStatusOffer offer, OfferScene scene) {
  final calm = !scene.popupOpen && scene.choosingReelId == null;
  final location = scene.location;
  if (offer.status == ReelStatus.published) {
    return location == offer.armedAt && calm
        ? OfferVerdict.ask
        : OfferVerdict.drop;
  }
  if (location.path == Routes.reel(offer.reelId)) {
    return calm ? OfferVerdict.ask : OfferVerdict.drop;
  }
  final jobId = offer.copyJobId;
  if (jobId == null) return OfferVerdict.drop;
  final query = location.queryParameters;
  final ownCopyScreen = switch (location.path) {
    Routes.copyProgress => query[Routes.copyJobParameter] == jobId,
    Routes.copyReady => query[Routes.editReelParameter] == '${offer.reelId}',
    _ => false,
  };
  return ownCopyScreen ? OfferVerdict.hold : OfferVerdict.drop;
}

/// The one [StatusOffers] of the app (of the container: the practice guide's
/// container has its own).
@Riverpod(keepAlive: true)
StatusOffers statusOffers(Ref ref) {
  final offers = StatusOffers(ref);
  ref.onDispose(offers.dispose);
  return offers;
}

/// The status questions asked after an editor (D-212, built by D-213): "Mark
/// {name} as Ready to edit?" when the person comes back from CapCut or
/// Instagram Edits, and "Mark {name} as Published?" 900 ms after Done
/// editing. One question at a time: arming one replaces the one waiting, and
/// a dropped question is never asked later.
///
/// **Ready to edit** waits for a `paused` within [editorFrontWindow] of the
/// send (none: "the editor never came to the front", dropped), then for the
/// next `resumed`. On that return it reads the copy job again
/// (`CopyJobController.onResume`, the read the copy result opener shares)
/// and waits a frame, so a copy screen about to open is on top before it
/// judges (R14-7). Then [judgeOffer]: ask (the reel is read again and must
/// still be Collecting), hold (judged again at each change of the router or
/// the popups), or drop.
///
/// Until then, and while it holds, the person moving on drops it (R14-8):
/// the router's location leaving the reel's page (other than to the send's
/// copy screens), a popup opening on the reel's page, or choosing starting.
/// Choosing that was on when the question was armed (the selection dock's
/// Edit) and ends with the send is not a start; choosing still on when it
/// is judged is.
///
/// **Published** is armed with the location at the end of Done editing and
/// asked after [publishedOfferDelay] if the person is still there, calm
/// (R14-9); any change before then drops it.
///
/// The question ends (asked or dropped) with its lifecycle listener, timer
/// and listeners gone. Nothing here throws: a failure is logged by its type
/// and the question is forgotten.
class StatusOffers {
  StatusOffers(this._ref);

  final Ref _ref;

  _Question? _question;

  /// The question that has been asked and is being read for (the reel's read
  /// before the dialog shows), or null. Only one question is ever on its way
  /// to the screen: arming another, or [dispose], gives this one up (T1-M3).
  Object? _asking;

  /// The question waiting, or null (tests and logs).
  PendingStatusOffer? get pending => _question?.offer;

  /// After CapCut or Instagram Edits got reel [reelId]'s clips. [copyJobId]
  /// is the photo copy job the send started (D-207), if any. [router] is the
  /// router of the page that sent, [navigator] its root navigator. Replaces
  /// any pending question.
  void offerReadyOnReturn(
    int reelId, {
    required GoRouter router,
    required NavigatorState navigator,
    String? copyJobId,
  }) => _arm(
    reelId,
    ReelStatus.ready,
    router: router,
    navigator: navigator,
    copyJobId: copyJobId,
  );

  /// After Done editing of reel [reelId]: asked after [publishedOfferDelay]
  /// if nothing moved. Replaces any pending question.
  void offerPublished(
    int reelId, {
    required GoRouter router,
    required NavigatorState navigator,
  }) =>
      _arm(reelId, ReelStatus.published, router: router, navigator: navigator);

  /// Forgets the question waiting, and gives up the one being read for, if any
  /// (the container is going).
  void dispose() {
    _asking = null;
    _end();
  }

  void _arm(
    int reelId,
    ReelStatus status, {
    required GoRouter router,
    required NavigatorState navigator,
    String? copyJobId,
  }) {
    // One question at a time, strictly: the newest wins over one that is
    // still being read for.
    _asking = null;
    _end();
    try {
      final question = _Question(
        this,
        PendingStatusOffer(
          reelId: reelId,
          status: status,
          armedAt: router.state.uri,
          copyJobId: copyJobId,
        ),
        router,
        navigator,
      );
      _question = question;
      question.start();
    } on Object catch (error) {
      _log.warning(
        'Arming the ${status.name} offer for reel $reelId failed: '
        '${error.runtimeType}',
      );
      _end();
    }
  }

  void _end() {
    final question = _question;
    _question = null;
    question?.stop();
  }
}

/// One question, from arming to its end.
class _Question {
  _Question(this._owner, this.offer, this._router, this._navigator);

  final StatusOffers _owner;
  final GoRouter _router;
  final NavigatorState _navigator;

  PendingStatusOffer offer;

  PopupRouteTracker? _popups;
  ProviderSubscription<int?>? _choosing;
  AppLifecycleListener? _lifecycle;
  Timer? _timer;

  /// Back from the editor: the copy job read and a frame are done, so the
  /// scene is the one the person sees (Ready only).
  bool _returned = false;

  /// An ask waits for the next frame.
  bool _askDue = false;

  Ref get _ref => _owner._ref;

  /// Whether this is still the question waiting.
  bool get _live => identical(_owner._question, this);

  bool get _ready => offer.status == ReelStatus.ready;

  void start() {
    final popups = _ref.read(popupRouteTrackerProvider)..addListener(_onScene);
    _popups = popups;
    _router.routerDelegate.addListener(_onScene);
    _choosing = _ref.listen<int?>(choosingReelProvider, (_, next) {
      if (next != null) _drop('choosing started');
    });
    if (_ready) {
      _lifecycle = AppLifecycleListener(onPause: _onPause, onResume: _onResume);
      _timer = Timer(editorFrontWindow, _onWindowClosed);
    } else {
      _timer = Timer(publishedOfferDelay, _judge);
    }
  }

  /// Takes every listener, the lifecycle listener and the timer away.
  void stop() {
    _timer?.cancel();
    _timer = null;
    _lifecycle?.dispose();
    _lifecycle = null;
    _choosing?.close();
    _choosing = null;
    _popups?.removeListener(_onScene);
    _popups = null;
    try {
      _router.routerDelegate.removeListener(_onScene);
    } on Object catch (error) {
      _log.warning('Letting the router go failed: ${error.runtimeType}');
    }
  }

  /// Where the person is. Choosing counts only once the person is back
  /// ([full]): until then a start is heard by its own listener, and the
  /// choosing a dock send ends a frame later is not a start (F15).
  OfferScene _scene({required bool full}) => OfferScene(
    location: _router.state.uri,
    popupOpen: _popups?.isOpen ?? false,
    choosingReelId: full ? _ref.read(choosingReelProvider) : null,
  );

  void _drop(String why) {
    if (!_live) return;
    _log.fine('${_name()} offer for reel ${offer.reelId} dropped: $why');
    _owner._end();
  }

  String _name() => _ready ? 'Ready' : 'Published';

  /// The router or the popups changed.
  void _onScene() {
    if (!_live) return;
    try {
      switch (judgeOffer(offer, _scene(full: _returned))) {
        case OfferVerdict.drop:
          _drop('moved on');
        case OfferVerdict.ask:
          // Back on the reel's page from a copy screen: once its page is
          // built.
          if (_returned) unawaited(_askAfterFrame());
        case OfferVerdict.hold:
          break;
      }
    } on Object catch (error) {
      _log.warning('${_name()} offer failed: ${error.runtimeType}');
      _owner._end();
    }
  }

  void _onPause() {
    if (!_live || offer.editorInFront) return;
    offer = offer.inFront;
    _timer?.cancel();
    _timer = null;
  }

  void _onWindowClosed() {
    if (!_live || offer.editorInFront) return;
    _log.info('Ready offer dropped: the editor never came to the front');
    _owner._end();
  }

  void _onResume() {
    if (!_live || !offer.editorInFront) return;
    unawaited(_back());
  }

  /// Back from the editor: the copy job's read and a frame first (R14-7).
  Future<void> _back() async {
    _returned = false;
    try {
      await _ref.read(copyJobControllerProvider.notifier).onResume();
    } on Object catch (error) {
      _log.warning('Reading the copy job failed: ${error.runtimeType}');
    }
    if (!_live) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!_live) return;
    _returned = true;
    _judge();
  }

  Future<void> _askAfterFrame() async {
    if (_askDue) return;
    _askDue = true;
    await WidgetsBinding.instance.endOfFrame;
    _askDue = false;
    if (_live) _judge();
  }

  /// Judges the whole scene, and asks, holds or drops.
  void _judge() {
    if (!_live) return;
    try {
      switch (judgeOffer(offer, _scene(full: true))) {
        case OfferVerdict.ask:
          final asked = offer;
          final token = _owner._asking = Object();
          _owner._end();
          unawaited(_ask(asked, token));
        case OfferVerdict.hold:
          break;
        case OfferVerdict.drop:
          _drop('moved on');
      }
    } on Object catch (error) {
      _log.warning('${_name()} offer failed: ${error.runtimeType}');
      _owner._end();
    }
  }

  /// Shows the question [asked], which has ended already: no other question
  /// waits behind it.
  ///
  /// [token] is [StatusOffers._asking] while this question is the one on its
  /// way: arming another question or disposing gives it up.
  Future<void> _ask(PendingStatusOffer asked, Object token) async {
    bool given() => !identical(_owner._asking, token);
    try {
      if (asked.status == ReelStatus.ready) {
        final reel = await _ref
            .read(reelsRepositoryProvider)
            .getById(asked.reelId);
        if (reel == null || reel.status != ReelStatus.collecting) return;
      }
      if (given()) return;
      // The navigator's own context has no navigator above it; the overlay is
      // below it.
      final overlay = _navigator.overlay;
      if (!_navigator.mounted || overlay == null) return;
      // Still calm after the read (a sheet may have opened meanwhile).
      final popups = _ref.read(popupRouteTrackerProvider);
      final now = OfferScene(
        location: _router.state.uri,
        popupOpen: popups.isOpen,
        choosingReelId: _ref.read(choosingReelProvider),
      );
      if (judgeOffer(asked, now) != OfferVerdict.ask) return;
      // From here the dialog is on its way: it is no longer given up by
      // another question (that one meets its popup).
      _owner._asking = null;
      await showMarkStatusDialogIn(
        overlay.context,
        ProviderScope.containerOf(overlay.context, listen: false),
        asked.reelId,
        asked.status,
      );
    } on Object catch (error) {
      _log.warning(
        'The ${asked.status.name} offer for reel ${asked.reelId} failed: '
        '${error.runtimeType}',
      );
    } finally {
      if (identical(_owner._asking, token)) _owner._asking = null;
    }
  }
}
