import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';
import 'package:taketray/data/editors/edit_session_service.dart';
import 'package:taketray/data/repositories/phone_state_repository.dart';
import 'package:taketray/domain/models/copy_root.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/features/clips/widgets/media_counts.dart';
import 'package:taketray/features/editors/view_models/editor_choices.dart';
import 'package:taketray/features/editors/view_models/status_offers.dart';
import 'package:taketray/features/editors/views/editor_missing_dialog.dart';
import 'package:taketray/features/editors/views/editor_text.dart';
import 'package:taketray/features/editors/views/open_share.dart';
import 'package:taketray/features/practice_guide/practice_seams.dart';
import 'package:taketray/features/practice_guide/view_models/practice_beats.dart';
import 'package:taketray/features/reels/view_models/reel_detail_controller.dart';
import 'package:taketray/features/reels/views/sheet_failure.dart';
import 'package:taketray/features/reels/views/undo_snacks.dart';
import 'package:taketray/features/tagging/views/to_tag_screen.dart'
    show formatClipDuration;
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray/platform/editors_bridge.dart' show SendResult;
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

// Ids, counts, the editor's enum name and error types only (D-10).
final Logger _log = Logger('editorSheet');

/// What a row of the sheet decided.
sealed class _Chosen {
  const _Chosen();

  /// The row to remember as used last (`lastEditor`), or null when this
  /// choice is not a pick of an editor.
  EditorPick? get pick;
}

/// The originals went to [editor], as [outcome] tells (how many, the
/// photos among them, and what became of photos sent as copies).
class _Sent extends _Chosen {
  const _Sent(this.editor, this.outcome);

  final EditorApp editor;
  final SendOutcome outcome;

  @override
  EditorPick get pick => editorPickOf(editor);
}

/// VN: on to the space check.
class _OpenVn extends _Chosen {
  const _OpenVn();

  @override
  EditorPick get pick => EditorPick.vn;
}

/// Other app…: Android's share menu.
class _OpenShare extends _Chosen {
  const _OpenShare();

  @override
  EditorPick get pick => EditorPick.other;
}

/// Choose clips instead: close the sheet and let the caller start choosing.
class _ChooseInstead extends _Chosen {
  const _ChooseInstead();

  @override
  EditorPick? get pick => null;
}

/// A practice run's tap on a row (D-220): the row for the hand-off page, and
/// nothing to remember (`lastEditor` stays as it was).
class _Practiced extends _Chosen {
  const _Practiced(this.row);

  /// The row that was tapped.
  final EditorPick row;

  @override
  EditorPick? get pick => null;
}

/// How the editor sheet ended (D-189). The caller decides what comes next:
/// the sheet itself no longer leaves any route.
enum EditorSheetOutcome {
  /// Dragged away, tapped away or Back: nothing happened.
  dismissed,

  /// CapCut or Instagram Edits got the originals; the snack is on its way
  /// and the Ready to edit question waits for the return (D-213).
  sent,

  /// VN: the space check was pushed.
  openedVn,

  /// Other app…: Android's share menu was opened (or the missing-clips snack
  /// shown).
  shared,

  /// Choose clips instead: nothing was sent or stored; the caller starts
  /// choosing clips.
  chooseInstead,

  /// A practice run (D-220): the row went to the guide's hand-off page, and
  /// nothing was sent, shared, stored or asked. Not a pick.
  practiced,
}

/// Whether an editor was picked.
extension EditorSheetOutcomePicked on EditorSheetOutcome {
  /// True for [EditorSheetOutcome.sent], [EditorSheetOutcome.openedVn] and
  /// [EditorSheetOutcome.shared]: a hand-off started and `lastEditor` was
  /// stored.
  bool get isPicked => switch (this) {
    EditorSheetOutcome.sent ||
    EditorSheetOutcome.openedVn ||
    EditorSheetOutcome.shared => true,
    EditorSheetOutcome.dismissed ||
    EditorSheetOutcome.chooseInstead ||
    EditorSheetOutcome.practiced => false,
  };
}

/// The editor sheet (`screens.js`: `sheets.editor`, D-126, D-189) for the
/// clips [clipIds] of reel [reelId], in shooting order: "Edit {n} clips in…"
/// over **CapCut**, **Instagram Edits**, **VN** and **Other app…**. The
/// editor used last (`lastEditor`) is listed first with a "Last used" pill,
/// when it is installed (or is Other app…).
///
/// With [allClips] (the reel's whole list, from Edit video) and more than one
/// clip, the title says "Edit all {n} clips in…" and **Choose clips instead**
/// sits under the subtitle; it closes the sheet and returns
/// [EditorSheetOutcome.chooseInstead] with nothing sent or stored.
///
/// [photoCount] is how many of [clipIds] are photos (D-200, R13-1). With
/// none the title is as above. With videos and photos it counts them apart,
/// "clips" being the videos: "Edit 8 clips and 2 photos in…", or "Edit all
/// 8 clips and 2 photos in…" for every clip. With photos only it is "Edit 2
/// photos in…", never "all".
///
/// - **CapCut and Instagram Edits** get the originals in one share
///   (`EditSessionService.sendOriginals`: the session and the sent clips are
///   written first and taken back if the share fails). CapCut with videos
///   and photos together gets the videos by that share and the photos as
///   copies in the session's folder, in the same tap (D-207): "Sent 8 clips
///   to CapCut. Add the 2 photos from Pictures › TakeTray", or "Couldn't
///   copy the photos…" when the copy cannot start. **Sent**: the sheet
///   closes, the reel's page shows "Sent {n} clips to {editor}", and "Mark
///   {name} as Ready to edit?" is armed (`StatusOffers.offerReadyOnReturn`,
///   with the photo copy job if one started): it is asked when the person
///   comes back from the editor to the reel's page, only when the reel is
///   still Collecting (D-212, D-213). No route is popped: the page that
///   opened the sheet decides where to go. **Not installed**: the "isn't
///   installed" dialog, the sheet stays and asks the phone again.
///   **Failed** (or a share that throws): "Couldn't open {editor}. Try
///   again." in the sheet, which stays.
/// - **VN** closes the sheet and pushes the space check
///   (`Routes.copySpaceOf`); nothing is written yet.
/// - **Other app…** closes the sheet and opens Android's share menu
///   (`openShare`'s rules): no session, no question.
/// - An editor the phone lacks is greyed out with "Not installed", and a note
///   says so. When asking the phone fails, all three look installed and the
///   share decides.
///
/// When a hand-off starts (the outcome `isPicked`) the row is stored as
/// `lastEditor`, through the container because the sheet is gone by then; a
/// write that fails is logged by type and changes nothing else. Not
/// installed, failed, a dismissed sheet and Choose clips instead store
/// nothing.
///
/// Every row is inert while a send runs (one share, however many taps), and
/// the sheet cannot be dragged away meanwhile.
Future<EditorSheetOutcome> showEditorSheet(
  BuildContext context, {
  required int reelId,
  required List<int> clipIds,
  bool allClips = false,
  int photoCount = 0,
}) async {
  assert(
    photoCount >= 0 && photoCount <= clipIds.length,
    'photoCount counts photos among clipIds',
  );
  // Everything the end needs is looked up now: the page under the sheet may
  // be gone when a send ends well.
  final l10n = AppLocalizations.of(context);
  final router = GoRouter.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final snacks = ReelSnacks.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  // Non-null only in a practice run (R14-5).
  final handOff = container.read(practiceHandOffProvider);

  // Read before the sheet shows, so its first frame already has the editor
  // used last first and no row moves under a finger (a few milliseconds).
  final last = await _readLastEditor(container);
  if (!context.mounted) return EditorSheetOutcome.dismissed;

  final chosen = await showTtSheet<_Chosen>(
    context,
    builder: (_) => _EditorSheet(
      reelId: reelId,
      clipIds: clipIds,
      allClips: allClips,
      photoCount: photoCount,
      lastEditor: last,
      practice: handOff != null,
    ),
  );
  if (chosen == null) return EditorSheetOutcome.dismissed;
  // A practice run goes to the hand-off page, before anything is sent,
  // shared, routed, stored or asked (R14-5, D-220).
  if (chosen case _Practiced(:final row)) {
    handOff?.call(row);
    return EditorSheetOutcome.practiced;
  }
  final pick = chosen.pick;
  // Not awaited: the hand-off never waits for a write.
  if (pick != null) unawaited(_rememberPick(container, pick));
  switch (chosen) {
    case _ChooseInstead():
      return EditorSheetOutcome.chooseInstead;
    case _OpenVn():
      unawaited(router.push(Routes.copySpaceOf(reelId, EditorApp.vn, clipIds)));
      return EditorSheetOutcome.openedVn;
    case _OpenShare():
      await shareClips(
        snacks,
        l10n,
        container.read(editSessionServiceProvider),
        clipIds,
        photoCount: photoCount,
      );
      return EditorSheetOutcome.shared;
    case _Practiced():
      // Handled above, before anything else.
      return EditorSheetOutcome.practiced;
    case _Sent(:final editor, :final outcome):
      // A photo copy that did not start, or photos an old edit cannot take,
      // are words to read, not a Sent: no icon.
      final sentAll = switch (outcome.photoCopies) {
        PhotoCopies.none || PhotoCopies.asCopies => true,
        PhotoCopies.notCopied || PhotoCopies.leftOut => false,
      };
      snacks.show(
        _sentText(l10n, editor, outcome),
        done: sentAll,
        icon: Symbols.open_in_new_rounded,
        // The two long notes (about 170 characters) come as TakeTray returns
        // from the editor, beside the copy screens and the Ready question:
        // they stay as long as a snack with an action (final review M-8).
        duration: sentAll
            ? null
            : Duration(
                milliseconds: TtMetrics.snackDurationWithActionMillis.round(),
              ),
      );
      // The question belongs to the send, not to the page that opened the
      // sheet (the selection dock is gone by the return).
      container
          .read(statusOffersProvider)
          .offerReadyOnReturn(
            reelId,
            router: router,
            navigator: navigator,
            copyJobId: outcome.photoCopyJobId,
          );
      return EditorSheetOutcome.sent;
  }
}

/// The Sent snack's words for [outcome] (D-206, D-207): "Sent 2 clips to
/// CapCut", "Sent 2 clips and 1 photo to Instagram Edits", or for CapCut's
/// photos as copies "Sent 8 clips to CapCut. Add the 2 photos from Pictures ›
/// TakeTray"; a photo copy that did not start, or an edit from before the
/// update whose photos cannot join it (R13-15), keeps "Sent 8 clips to
/// CapCut." and adds its own sentence.
String _sentText(AppLocalizations l10n, EditorApp editor, SendOutcome outcome) {
  final name = editorName(l10n, editor);
  final count = outcome.sentCount;
  final photos = outcome.sentPhotos;
  return switch (outcome.photoCopies) {
    PhotoCopies.asCopies => l10n.editorSentPhotosAsCopies(
      l10n.reelCardClips(count),
      name,
      l10n.photoCount(outcome.photoCopyCount),
      // The service always names the root of copies it made or found.
      outcome.photoCopyRoot!.dir,
    ),
    PhotoCopies.notCopied => l10n.editorSentThenNote(
      l10n.reelCardClips(count),
      name,
      l10n.editorPhotosNotCopied,
    ),
    PhotoCopies.leftOut => l10n.editorSentThenNote(
      l10n.reelCardClips(count),
      name,
      l10n.copyPhotosOnlyLeftOutBody(outcome.photoCopyCount),
    ),
    PhotoCopies.none when photos == 0 => l10n.editorSentSnack(count, name),
    PhotoCopies.none => l10n.editorSentSnackWith(
      clipsAndPhotosText(l10n, videos: count - photos, photos: photos),
      name,
    ),
  };
}

/// The editor used last, or null when none was or it cannot be read (logged
/// by the error's type: the sheet then shows its default order).
Future<EditorPick?> _readLastEditor(ProviderContainer container) async {
  try {
    return await container.read(lastEditorProvider.future);
  } on Object catch (error) {
    _log.warning('Reading the last editor failed: ${error.runtimeType}');
    return null;
  }
}

/// Stores [pick] as `lastEditor`. The sheet is gone, so a failing write is
/// logged (the error's type only) and nothing else changes.
Future<void> _rememberPick(ProviderContainer container, EditorPick pick) async {
  try {
    await container.read(phoneStateRepositoryProvider).recordLastEditor(pick);
  } on Object catch (error) {
    _log.warning('Storing the last editor failed: ${error.runtimeType}');
  }
}

class _EditorSheet extends ConsumerStatefulWidget {
  const new({
    required this.reelId,
    required this.clipIds,
    required this.allClips,
    required this.photoCount,
    required this.lastEditor,
    required this.practice,
  });

  final int reelId;
  final List<int> clipIds;

  /// How many of [clipIds] are photos (see [showEditorSheet]).
  final int photoCount;

  /// The row used last, read before the sheet opened; null for none.
  final EditorPick? lastEditor;

  /// Whether this is a practice run: a row closes the sheet for the
  /// hand-off page and sends nothing (R14-5).
  final bool practice;

  /// Whether the clips are the reel's whole list (see [showEditorSheet]).
  final bool allClips;

  /// More than one clip, and all of them: the title says so and **Choose
  /// clips instead** is offered (`editflow.js:62-63`, `e.all && n > 1`).
  bool get everyClip => allClips && clipIds.length > 1;

  @override
  ConsumerState<_EditorSheet> createState() => _EditorSheetState();
}

class _EditorSheetState extends ConsumerState<_EditorSheet>
    with WidgetsBindingObserver {
  /// A send is running (or the sheet is closing): the rows do nothing.
  bool _busy = false;

  /// The editor whose send just failed, for the line in the sheet.
  EditorApp? _failed;

  /// The failed send had no clip left to send: the line says so, because
  /// trying again cannot work.
  bool _failedForMissing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back from the Play Store (or anywhere): the phone is asked again, so a
  /// row that was greyed out works once its editor is installed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      ref.invalidate(editorChoicesProvider);
    }
  }

  /// One row of the sheet: [editor] is null for Other app….
  Future<void> _choose(EditorApp? editor) async {
    if (_busy) return;
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _failed = null;
      _failedForMissing = false;
    });
    if (widget.practice) {
      navigator.pop(_Practiced(editorPickOf(editor)));
      return;
    }
    switch (editor) {
      case null:
        navigator.pop(const _OpenShare());
      case EditorApp.vn:
        navigator.pop(const _OpenVn());
      case EditorApp.capcut || EditorApp.edits:
        await _send(editor, navigator);
    }
  }

  /// **Choose clips instead**: close with nothing sent or stored, unless a
  /// send is running.
  void _chooseInstead() {
    if (_busy) return;
    setState(() => _busy = true);
    Navigator.of(context).pop(const _ChooseInstead());
  }

  Future<void> _send(EditorApp editor, NavigatorState navigator) async {
    SendOutcome outcome;
    try {
      outcome = await ref
          .read(editSessionServiceProvider)
          .sendOriginals(widget.reelId, editor, widget.clipIds);
    } on Object catch (error) {
      _log.warning('Sending to ${editor.name} failed: ${error.runtimeType}');
      outcome = const SendOutcome(SendResult.failed, 0);
    }
    if (!mounted) return;
    switch (outcome.result) {
      case SendResult.sent:
        navigator.pop(_Sent(editor, outcome));
      case SendResult.notInstalled:
        await showEditorMissingDialog(context, editor);
        if (!mounted) return;
        // The phone is asked again: the row is greyed out now.
        ref.invalidate(editorChoicesProvider);
        setState(() => _busy = false);
      case SendResult.failed:
        // `failed` with nothing sent is also "no clip of these is left".
        final left = outcome.sentCount == 0 && !_anyClipLeft();
        setState(() {
          _busy = false;
          _failed = editor;
          _failedForMissing = left;
        });
    }
  }

  /// Whether any of the asked clips is still on the phone and in the reel.
  bool _anyClipLeft() {
    final asked = widget.clipIds.toSet();
    final clips = ref.read(reelClipsProvider(widget.reelId)).value ?? const [];
    return clips.any((c) => asked.contains(c.clip.id) && !c.clip.missing);
  }

  /// "Edit {n} clips in…" (or "Edit all {n} clips in…"); with photos the
  /// videos and photos apart, and photos alone never "all" (D-200).
  String _title(AppLocalizations l10n) {
    final count = widget.clipIds.length;
    final photos = widget.photoCount;
    if (photos == 0) {
      return widget.everyClip
          ? l10n.editorSheetTitleAll(count)
          : l10n.editorSheetTitle(count);
    }
    final videos = count - photos;
    if (videos == 0) return l10n.editorSheetTitleWith(l10n.photoCount(photos));
    final counts = clipsAndPhotosText(l10n, videos: videos, photos: photos);
    return widget.everyClip
        ? l10n.editorSheetTitleAllWith(counts)
        : l10n.editorSheetTitleWith(counts);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tt = context.tt;
    final choices =
        ref.watch(editorChoicesProvider).value ??
        [
          for (final e in EditorApp.values)
            EditorChoice(editor: e, installed: true),
        ];
    final reelClips =
        ref.watch(reelClipsProvider(widget.reelId)).value ?? const [];
    final asked = widget.clipIds.toSet();
    final picked = [
      for (final c in reelClips)
        if (asked.contains(c.clip.id)) c.clip,
    ];
    final durationMs = picked.fold(0, (s, c) => s + c.fingerprint.durationMs);
    final bytes = picked.fold(0, (s, c) => s + c.fingerprint.sizeBytes);
    final anyMissing = choices.any((c) => !c.installed);
    final failed = _failed;
    final order = editorRows(widget.lastEditor, choices);

    // The practice guide lights the rows as one group (step 6, D-220): they
    // share one box then. Without a guide they stay the list's own children,
    // so the list reads (its item count, TalkBack) and lays out as before.
    final coached = TtCoachScope.maybeOf(context) != null;

    // A row, and what the practice guide's proxy says and does for it.
    ({Widget view, TtCoachProxy? proxy}) row(EditorApp? editor) {
      final choice = editor == null
          ? null
          : choices.firstWhere((c) => c.editor == editor);
      final installed = choice?.installed ?? true;
      final name = editor == null ? l10n.editorOther : editorName(l10n, editor);
      final lastUsed = order.lastUsed == editorPickOf(editor);
      final subtitle = switch (editor) {
        _ when !installed => l10n.editorNotInstalled,
        null => l10n.editorOtherSub,
        EditorApp.vn => l10n.editorMakesCopies(byteSizeText(l10n, bytes)),
        _ => l10n.editorGetsOriginals,
      };
      final semanticLabel = !installed
          ? l10n.editorNotInstalledSemantics(name)
          : lastUsed
          ? l10n.editorLastUsedSemantics(name, subtitle)
          : null;
      final onTap = installed ? () => unawaited(_choose(editor)) : null;
      return (
        view: TtListRow(
          key: ValueKey<String>('editor-row-${editor?.name ?? 'other'}'),
          tall: true,
          title: name,
          titleTag: lastUsed ? l10n.editorLastUsed : null,
          subtitle: subtitle,
          leading: editor == null
              ? const TtRowIcon(icon: Symbols.apps_rounded)
              : TtAppIcon(
                  png: choice?.icon,
                  fallbackLetters: switch (editor) {
                    EditorApp.capcut => 'C',
                    EditorApp.edits => 'E',
                    EditorApp.vn => 'VN',
                  },
                ),
          trailing: installed
              ? const Icon(Symbols.chevron_right_rounded)
              : null,
          off: !installed,
          semanticLabel: semanticLabel,
          onTap: onTap,
        ),
        // Only a practice guide reads it.
        proxy: coached
            ? TtCoachProxy(
                label: semanticLabel ?? '$name, $subtitle',
                enabled: installed,
                onActivate: onTap,
              )
            : null,
      );
    }

    final rows = [for (final pick in order.rows) row(pick.app)];

    return PopScope(
      // A send is running: the sheet stays until it has an answer.
      canPop: !_busy,
      child: TtSheet(
        title: _title(l10n),
        footer: failed == null
            ? null
            : SheetFailure(
                message: _failedForMissing
                    ? l10n.shareClipsMissing
                    : l10n.editorOpenFailed(editorName(l10n, failed)),
              ),
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.only(bottom: tt.spacing.s),
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: tt.spacing.xl),
              child: Text(
                l10n.editorSheetSubtitle(formatClipDuration(durationMs)),
                style: tt.text.material.bodyMedium!.copyWith(
                  color: context.scheme.onSurfaceVariant,
                ),
              ),
            ),
            if (widget.everyClip)
              // editflow.css:19: .sh-head .ed-choose { margin: 4px 0 0 -12px }
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    start: TtMetrics.sheetChooseInset,
                    top: tt.spacing.xxs,
                  ),
                  child: TtButton(
                    label: l10n.editorChooseInstead,
                    kind: TtButtonKind.text,
                    size: TtButtonSize.small,
                    icon: Symbols.checklist_rounded,
                    onPressed: _chooseInstead,
                  ),
                ),
              ),
            if (coached)
              TtCoachTarget(
                id: PracticeTargets.editorList,
                proxy: TtCoachProxy(
                  label: _title(l10n),
                  items: [for (final r in rows) r.proxy!],
                ),
                child: Column(children: [for (final r in rows) r.view]),
              )
            else
              for (final r in rows) r.view,
            if (anyMissing)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  tt.spacing.xl,
                  tt.spacing.xs,
                  tt.spacing.xl,
                  tt.spacing.none,
                ),
                child: Text(
                  l10n.editorGreyedNote,
                  style: tt.text.material.bodySmall!.copyWith(
                    color: context.scheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
