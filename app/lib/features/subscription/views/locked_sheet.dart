import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/features/subscription/views/free_note.dart';
import 'package:taketray/features/subscription/views/require_plan.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

/// Shows the locked sheet (hub 43, `subs.js` `RH.sheets.locked`, D-235) for
/// [lock], and when **See plans** closed it, opens Plans from `locked`.
///
/// [entitlement] picks the words: "Your free week has ended, so …", "Your
/// plan has ended, so …" (lapsed), or, for a payment still pending, the
/// "Payment pending" sheet with **OK** only (R15-20). [waiting] is how many
/// clips wait in To tag; the `tag` sheet says so first when there are any.
///
/// `requirePlan` is the way in: it opens this once however fast the taps.
Future<void> showLockedSheet(
  BuildContext context, {
  required LockContext lock,
  required Entitlement entitlement,
  required int waiting,
}) async {
  final router = GoRouter.of(context);
  final seePlans = await showTtSheet<bool>(
    context,
    builder: (_) =>
        LockedSheet(lock: lock, entitlement: entitlement, waiting: waiting),
  );
  if (seePlans ?? false) {
    unawaited(router.push(Routes.plansFrom(PlansFrom.locked)));
  }
}

/// The locked sheet's panel: the lock in its circle, the title (also the
/// sheet's name for a screen reader), the text, the safe note, then **See
/// plans** (filled) over **Not now** (text), or **OK** alone while a payment
/// is pending. It pops true for See plans.
class LockedSheet extends StatelessWidget {
  const new({
    required this.lock,
    required this.entitlement,
    required this.waiting,
    super.key,
  });

  final LockContext lock;
  final Entitlement entitlement;
  final int waiting;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tt = context.tt;
    final scheme = context.scheme;
    final text = tt.text.material;
    final pending = entitlement.state == PlanState.pending;
    final why = entitlement.state == PlanState.lapsed ? 'lapsed' : 'ended';
    final title = pending
        ? l10n.lockedPendingTitle
        : switch (lock) {
            LockContext.tag => l10n.lockedTitleTag,
            LockContext.send => l10n.lockedTitleSend,
            LockContext.add => l10n.lockedTitleAdd,
            LockContext.addPhotos => l10n.lockedTitleAddPhotos,
            LockContext.reel => l10n.lockedTitleReel,
          };
    final reason = switch (lock) {
      LockContext.tag => l10n.lockedWhyTag(why),
      LockContext.send => l10n.lockedWhySend(why),
      LockContext.add => l10n.lockedWhyAdd(why),
      LockContext.addPhotos => l10n.lockedWhyAddPhotos(why),
      LockContext.reel => l10n.lockedWhyReel(why),
    };
    // subs.js: LOCK.tag, "{n} clips are waiting in To tag. " first.
    final body = pending
        ? l10n.lockedPendingBody
        : lock == LockContext.tag && waiting > 0
        ? '${l10n.lockedWaiting(waiting)} $reason'
        : reason;

    void close({required bool seePlans}) => Navigator.of(context).pop(seePlans);

    return Semantics(
      // handoff: "Locked sheet: the title is the dialog's label."
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: title,
      child: TtSheet(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(
            // The sheet's last row sits as far from its edge as a footer's.
            bottom: TtMetrics.sheetFooterPaddingBottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // proto.css: .sheet .sh-head { padding: 4px 24px 12px }; its
              // p { margin: 4px 0 0 }
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  TtMetrics.sheetHeaderPaddingHorizontal,
                  TtMetrics.sheetHeaderPaddingTop,
                  TtMetrics.sheetHeaderPaddingHorizontal,
                  TtMetrics.sheetHeaderPaddingBottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // proto.css: .pl-lock
                    Padding(
                      padding: const EdgeInsets.only(
                        bottom: TtMetrics.lockedCircleMarginBottom,
                      ),
                      child: ExcludeSemantics(
                        child: Container(
                          width: TtMetrics.lockedCircleSize,
                          height: TtMetrics.lockedCircleSize,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: scheme.secondaryContainer,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Symbols.lock_rounded,
                            fill: 1,
                            size: TtMetrics.lockedIconSize,
                            color: scheme.onSecondaryContainer,
                          ),
                        ),
                      ),
                    ),
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: text.titleLarge!.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    SizedBox(height: tt.spacing.xxs),
                    Text(
                      body,
                      style: text.bodyMedium!.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              // proto.css: .sheet .sh-body > .pl-free, … > .pl-sheet-acts {
              // margin-inline: 16px }
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: TtMetrics.sheetActionsMarginSide,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PlansFreeNote(l10n.lockedSafe),
                    // proto.css: .pl-sheet-acts { gap: 4px; margin-top: 8px }
                    const SizedBox(height: TtMetrics.sheetActionsMarginTop),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: TtMetrics.sheetActionsGap,
                      children: pending
                          ? [
                              TtButton(
                                label: l10n.lockedOk,
                                size: TtButtonSize.large,
                                expand: true,
                                onPressed: () => close(seePlans: false),
                              ),
                            ]
                          : [
                              TtButton(
                                label: l10n.lockedSeePlans,
                                size: TtButtonSize.large,
                                expand: true,
                                onPressed: () => close(seePlans: true),
                              ),
                              TtButton(
                                label: l10n.lockedNotNow,
                                kind: TtButtonKind.text,
                                expand: true,
                                onPressed: () => close(seePlans: false),
                              ),
                            ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
