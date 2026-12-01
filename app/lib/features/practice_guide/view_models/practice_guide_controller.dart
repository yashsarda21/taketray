import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:logging/logging.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:taketray/core/clock.dart';
import 'package:taketray/data/repositories/clips_repository.dart';
import 'package:taketray/domain/models/clip.dart';
import 'package:taketray/domain/models/clip_fingerprint.dart';
import 'package:taketray/features/practice_guide/practice_samples.dart';
import 'package:taketray/features/practice_guide/practice_scope.dart';
import 'package:taketray/features/practice_guide/practice_seams.dart';
import 'package:taketray/features/practice_guide/view_models/practice_beats.dart';
import 'package:taketray/features/practice_guide/view_models/practice_run.dart';
import 'package:taketray/features/reels/view_models/reel_detail_controller.dart';
import 'package:taketray/features/shooting_mode/view_models/shooting_mode_controller.dart';
import 'package:taketray/features/tagging/view_models/pending_clips.dart';
import 'package:taketray/features/tagging/view_models/tag_session_controller.dart';
import 'package:taketray/router/app_router.dart';
import 'package:taketray/router/popup_route_tracker.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart' show TtMetrics;

part 'practice_guide_controller.g.dart';

// Counts and error types only (D-10).
final Logger _log = Logger('practiceGuide');

/// The sample clips' size and type (`tool/make_practice_clips`).
const int _sampleWidth = 540;
const int _sampleHeight = 960;
const String _sampleMimeType = 'video/mp4';

/// What the guide keeps of its own in a practice run (Phase 14, D-221):
/// everything else a beat needs is read from the practice state.
@immutable
class PracticeGuideState {
  const PracticeGuideState({
    this.filming = false,
    this.nudges = 0,
    this.samples = const {},
  });

  /// Step 2's clips are landing, or it is the 1.6 s after the fifth.
  final bool filming;

  /// How many taps the dim has absorbed: each one nudges the note.
  final int nudges;

  /// The sample clips landed so far, by clip id, in the order they landed.
  /// The bad take is the one whose sample is flagged.
  final Map<int, PracticeSample> samples;

  PracticeGuideState copyWith({
    bool? filming,
    int? nudges,
    Map<int, PracticeSample>? samples,
  }) => PracticeGuideState(
    filming: filming ?? this.filming,
    nudges: nudges ?? this.nudges,
    samples: samples ?? this.samples,
  );
}

/// The practice guide's own state, in the practice container (D-221): step
/// 2's sample clips, the nudges and which clip is the bad take.
@Riverpod(keepAlive: true)
class PracticeGuideController extends _$PracticeGuideController {
  /// Ends the wait in progress early (the container went).
  void Function()? _cancel;

  @override
  PracticeGuideState build() {
    ref.onDispose(() => _cancel?.call());
    return const PracticeGuideState();
  }

  /// Step 2: lands the five sample clips in the practice To tag, as picked
  /// clips (`file://` addresses of the run's copies), one every 450 ms from
  /// 300 ms after the tap, or all at once with [reducedMotion]. Sample k is
  /// taken at the tap plus k seconds (R14-19), so they keep their order and
  /// share one scene however fast they land. [PracticeGuideState.filming]
  /// is true from the call, before the first clip, until 1.6 s after the
  /// fifth. A second call while filming, or once all five are in, does
  /// nothing. A failed insert is logged by its type, and the button comes
  /// back for the clips still to land.
  Future<void> addSamples({required bool reducedMotion}) async {
    if (state.filming || state.samples.length >= practiceSampleCount) return;
    state = state.copyWith(filming: true);
    try {
      final files = ref.read(practiceSampleFilesProvider);
      final clips = ref.read(clipsRepositoryProvider);
      final tapped = ref.read(clockProvider).storedNow();
      // With reduced motion all five land at once, straight away.
      if (!reducedMotion && !await _wait(TtMetrics.practiceFirstLandMillis)) {
        return;
      }
      while (state.samples.length < practiceSampleCount) {
        final from = state.samples.length;
        final to = reducedMotion ? practiceSampleCount : from + 1;
        final landing = [
          for (var k = from; k < to; k++) (k, practiceSamples[k]),
        ];
        final result = await clips.addCheckedClips(
          [
            for (final (k, sample) in landing)
              _clipOf(files, sample, k, tapped),
          ],
          // A copy already stored is that clip (the identity is its address).
          sameVideo: (_, _) => true,
        );
        if (!ref.mounted) return;
        state = state.copyWith(
          samples: {
            ...state.samples,
            for (final (i, (_, sample)) in landing.indexed)
              result.ids[i]: sample,
          },
        );
        if (state.samples.length < practiceSampleCount &&
            !await _wait(TtMetrics.practiceLandMillis)) {
          return;
        }
      }
      _log.info('$practiceSampleCount sample clips landed');
      if (!await _wait(TtMetrics.practiceFilmedHoldMillis)) return;
    } on Object catch (error) {
      _log.warning('Adding the sample clips failed: ${error.runtimeType}');
    }
    if (ref.mounted) state = state.copyWith(filming: false);
  }

  /// A tap on the dim: the note nudges.
  void nudge() => state = state.copyWith(nudges: state.nudges + 1);

  /// Whether [clipId] is the bad take: by its sample's flag, never by its
  /// place in a list.
  bool isBad(int clipId) => state.samples[clipId]?.bad ?? false;

  /// Waits [millis]; false when the container went meanwhile.
  Future<bool> _wait(double millis) {
    final waited = Completer<bool>();
    final timer = Timer(Duration(milliseconds: millis.round()), () {
      _cancel = null;
      waited.complete(ref.mounted);
    });
    _cancel = () {
      timer.cancel();
      if (!waited.isCompleted) waited.complete(false);
    };
    return waited.future;
  }

  static NewClip _clipOf(
    PracticeSampleFiles files,
    PracticeSample sample,
    int k,
    DateTime tapped,
  ) {
    final uri = files.uriOf(sample);
    return NewClip.picker(
      pickerUri: uri.toString(),
      fingerprint: ClipFingerprint(
        sizeBytes: File.fromUri(uri).lengthSync(),
        durationMs: sample.durationMs,
        dateTakenUtc: tapped.add(Duration(seconds: k)),
        displayName: '${sample.name}.mp4',
      ),
      width: _sampleWidth,
      height: _sampleHeight,
      mimeType: _sampleMimeType,
    );
  }
}

/// Runs [change] now, or after the frame when the tree is being built: a
/// router or a navigator can tell its listeners while it builds, and a
/// provider must never change then (D-132).
void _whenNotBuilding(void Function() change) {
  if (SchedulerBinding.instance.schedulerPhase ==
      SchedulerPhase.persistentCallbacks) {
    SchedulerBinding.instance.addPostFrameCallback((_) => change());
  } else {
    change();
  }
}

/// The practice router's location: the top page's (`GoRouter.state`), so a
/// pushed page (the tag player, the hand-off page) counts, which the match
/// list's own location does not. Read through a listener on the router's
/// delegate.
@Riverpod(keepAlive: true)
class PracticeLocation extends _$PracticeLocation {
  @override
  Uri build() {
    final delegate = ref.watch(appRouterProvider).routerDelegate;
    Uri now() =>
        delegate.currentConfiguration.isEmpty ? Uri() : delegate.state.uri;
    void heard() => _whenNotBuilding(() {
      if (ref.mounted) state = now();
    });
    delegate.addListener(heard);
    ref.onDispose(() => delegate.removeListener(heard));
    return now();
  }
}

/// Whether a popup route is open on the practice router
/// (`PopupRouteTracker.isOpen`).
@Riverpod(keepAlive: true)
class PracticePopupOpen extends _$PracticePopupOpen {
  @override
  bool build() {
    final tracker = ref.watch(popupRouteTrackerProvider);
    void heard() => _whenNotBuilding(() {
      if (ref.mounted) state = tracker.isOpen;
    });
    tracker.addListener(heard);
    ref.onDispose(() => tracker.removeListener(heard));
    return tracker.isOpen;
  }
}

/// The facts the beat is worked out from (D-217), read from the practice
/// container and its router (D-221).
///
/// - `path` is the router's location without its query;
/// - `sheetOpen`: a popup is open and it is not the Leave dialog, so only
///   the editor sheet (nothing else the guide lights opens one) makes the
///   beat `editor`;
/// - `tag` is read only on the tag player, from the session the player
///   shows (its `?from=` clip): the clip showing is the bad take by its
///   sample's flag, and `done` is the session's;
/// - `recorded` is how many sample clips landed, `pending` the practice To
///   tag, `kept` the practice reel's clips and `skipped` the practice
///   Skipped.
@riverpod
PracticeFacts practiceFacts(Ref ref) {
  final uri = ref.watch(practiceLocationProvider);
  final reelId = ref.watch(practiceReelIdProvider);
  final guide = ref.watch(practiceGuideControllerProvider);
  final leaving = ref.watch(practiceLeavingProvider);
  PracticeTagView? tag;
  if (uri.path == Routes.tagPlayer) {
    final from = int.tryParse(
      uri.queryParameters[Routes.tagFromParameter] ?? '',
    );
    final session = ref.watch(tagSessionControllerProvider(from)).value;
    if (session != null) {
      final clipId = session.currentClipId;
      tag = PracticeTagView(
        done: session.done,
        currentIsBad:
            clipId != null &&
            ref.read(practiceGuideControllerProvider.notifier).isBad(clipId),
      );
    }
  }
  return PracticeFacts(
    path: uri.path,
    reelId: reelId,
    sheetOpen: ref.watch(practicePopupOpenProvider) && !leaving,
    recorded: guide.samples.length,
    pending: ref.watch(pendingClipsProvider).value?.length ?? 0,
    shootingOn: ref.watch(shootingModeControllerProvider).value?.on ?? false,
    filming: guide.filming,
    tag: tag,
    kept: ref.watch(reelClipsProvider(reelId)).value?.length ?? 0,
    skipped: ref.watch(skippedCountProvider).value ?? 0,
  );
}

/// The beat the practice state is at (`beatOf`).
@riverpod
PracticeBeat practiceBeat(Ref ref) => beatOf(ref.watch(practiceFactsProvider));
