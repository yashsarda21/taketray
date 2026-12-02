# Phase 15: the free week and the subscription Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Everyone gets a free week with no card. After it, a person without a plan keeps all their work in read-only, and a Google Play subscription (`taketray_monthly` or `taketray_yearly`, each with its first-year `launch` offer) unlocks tagging, sending, adding and new reels (D-170, as the Phase 15 design amends it).

**Architecture:**
- **Billing first (Tasks 1, 4–6).**
  - Play Billing Library is added in Kotlin, and its merged permissions are read before anything else.
  - A process-wide `PlayBilling` owns the `BillingClient` behind a small `PlayPort` seam. Robolectric fakes the seam; TakeTray Dev swaps in a debug-only `FakeGooglePlay`.
  - `BillingHostApiImpl` (Pigeon `billing_api.dart`) checks every purchase's signature with `java.security`, acknowledges on every query, and calls `showInAppMessages` on resume. Offer tokens, purchase tokens, order IDs and signatures never cross to Dart.
- **The entitlement (Tasks 2, 3, 5).**
  - One pure function, `entitlementOf()`, works from the stored free-week dates, Play's answer, whether a purchase was ever seen, and the last known plan.
  - Phone state (`PhoneStateRepository`, keys in the `settings` table) holds those inputs.
  - One provider (`entitlementControllerProvider`) exposes the result. It asks Play at start, on resume and on every purchase change, and records the last known plan.
- **Read-only (Task 10).** Every listed action calls `requirePlan(context, LockContext)`, which either lets it run or opens the one locked sheet. The practice container overrides the entitlement to unlocked (R14-15).
- **Screens 41–45 (Tasks 7–9, 11, 12).** They are built from `taketray_ui` parts (`TtPlanCard`, `TtDayBar`, `TtTagPill`, `TtButton.busy`). The moments are: the once-only sheet, the Reels banners, Plans once when the week ends, and the day-before notification (Task 13, through the existing background mirror and Reminders channel).
- **Release (Tasks 14, 17, 18).**
  - Upload signing comes from a git-ignored `key.properties`, and the licence key placeholder has a release guard.
  - A gated owner hand-off sets up Play.
  - Last, the real purchases happen on the S24.

**Tech Stack:**
- Flutter 3.47.7 via `tool/flutter`;
- Riverpod 3 codegen (`flutter_riverpod` 3.4, `riverpod_annotation` 4); go_router 18; drift 2.35 (no schema change); gen-l10n; `intl` (already a dependency) for money and dates;
- Pigeon 29.0.11; Kotlin with **Play Billing Library 8** (`com.android.billingclient:billing-ktx`, the phase's one new dependency) and `java.security`;
- Robolectric 4.17; alchemist goldens (package CI set from the "update goldens" workflow, macOS set locally, D-61; app goldens macOS-only, D-97); Patrol 4.10.

**Spec:**
- `docs/superpowers/specs/2026-12-02-phase-15-subscription-design.md`. It is the newest authority, and it wins over the handoff where they differ. Example: Play Billing Library in Kotlin, not `in_app_purchase`.
- `design/handoff/subscription.md`.
- The prototype `design/prototype/assets/subs.js` (gallery screens 41–45 in `RH.SCREENS`, the flow "Free week and subscription") and the "Free week and subscription" section of `design/prototype/assets/proto.css` (lines 1233–1313).
- D-170 in `docs/decisions.md`.

## Global Constraints

- **Branch:**
  - `phase-15-subscription` in worktree `.claude/worktrees/phase-15`, stacked on `phase-14-practice-guide` (which contains Phase 13). The design is 2b1893c.
  - Fixes from the Phase 13 or 14 phone checks are **merged** into this branch, never rebased onto it.
  - The PR opens only after both earlier PRs are merged. It merges through a green PR after the owner approves.
- **Dependencies:**
  - Exactly one new Gradle dependency: Play Billing Library 8 (`billing-ktx`; Task 1 pins the exact version).
  - No new pub package, no Dart crypto, no `in_app_purchase`.
  - Pigeon changes allowed: the new `pigeons/billing_api.dart` (Task 4), and `pigeons/background_api.dart` gains `freeWeekEndsAtMs` and `LaunchActionMsg.plans` (Task 13).
- **Permissions:**
  - The only permission this phase may add is `com.android.vending.BILLING`.
  - If the merger report shows Play Billing Library bringing anything else (`android.permission.INTERNET` included), the implementer **stops and the controller asks the owner** before going on.
  - `INTERNET` stays `tools:node="remove"`. TakeTray never talks to the internet itself.
  - `tool/check_release_permissions` ends `RELEASE PERMISSIONS OK` with exactly 78c2d80's list plus `com.android.vending.BILLING`.
- **Package IDs:**
  - The release app `app.taketray` talks to the real Google Play.
  - TakeTray Dev (`app.taketray.dev`) always answers from the debug-only `FakeGooglePlay`, which is never in the release dex. Its Dart switches are never in the release `libapp.so` (Task 6).
- **Prices:** only from Google Play's product details (`priceAmountMicros`, currency code, billing period, cycles). No price, currency symbol or amount appears in `app/lib/` or `app_en.arb`; fake product details in tests and goldens are the only exception (a test greps for it, Task 9).
- **Storage (R15-1):**
  - The free-week dates, the last known plan with its check time, "a purchase was ever seen" and the once-only flags are keys in the phone-state store (`PhoneStateRepository`).
  - None of them is in `SettingsRepository.exportedKeys`. An import never removes, restores or resets them.
- **Logs (D-10):** states, product names (`monthly`/`yearly`), response codes and counts only. Never an order ID, a purchase token, a signature, purchase JSON, an offer token or an account.
- **Anti-goals:** each one fails the review even if the feature works.
  - The lock never hides or deletes anything, and never stops an export.
  - Shooting mode always keeps collecting. Done editing is never locked.
  - A paying person never meets a lock: not before Play answers at start-up, and not offline.
  - No dark pattern: no cross-out of a price nobody pays, no hidden "Continue read-only", and nothing beyond the handoff's moments (one sheet, one notification and a Reels banner, Plans once).
- **The notification** goes on the existing Reminders channel (`reminders`); no new channel. It is an inexact alarm (D-101, D-105).
- **Phone rules:**
  - The phone is used **only in Task 18**, by the controller with the owner. S24 `-s RZCY80PHWCZ`.
  - TakeTray Dev for Patrol and the gate hand checks.
  - **The one exception (design answer 6):** in Task 18 only, `app.taketray` may be uninstalled (its reels and clips are lost; the owner accepted this) and installed from the testing track through Play. `app.taketray.dev` is never touched by that step.
  - logcat with `--pid=` only, no screenshots, never read shared storage or other apps' data.
  - Patrol uses only `Movies/TakeTray Test/`, `Pictures/TakeTray Test/` and TakeTray Dev's own folders.
  - After every Patrol run: debug build, `install -r`, `pm clear app.taketray.dev`. Each Patrol file runs once per round.
- **Never:**
  - modify `~/flutter`;
  - commit a keystore, `key.properties`, `local.properties`, a secret, build output or golden failure images (`**/failures/`).
  - The Play licence public key **is** committed (Task 17): it is public.
- **Disk:** the disk is nearly full. Release builds happen only in Tasks 1, 6 and 14, at the controller's end-of-phase check, and in Task 17; each deletes its output afterwards. Patrol builds happen only in Tasks 15 and 18.
- **Commits:** each ends `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`; the PR ends `🤖 Generated with [Claude Code](https://claude.com/claude-code)`.
- **Strict TDD:**
  - every edge-case test of a task is written red first and the RED is recorded; then the code is written once;
  - characterization tests are marked as such and recorded green first;
  - each task names mutation checks (a key line broken, and the test that kills it);
  - never weaken a test.
- **Docs in the same task:** each task writes its D-number in `docs/decisions.md` and its `docs/flow.md` lines in the same commit.
  - Task 1 D-226, Task 2 D-227, Task 3 D-228, Task 4 D-229, Task 5 D-230, Task 6 D-231, Task 7 D-232, Task 8 D-233, Task 9 D-234, Task 10 D-235, Task 11 D-236, Task 12 D-237, Task 13 D-238, Task 14 D-239, Task 15 D-240; the Minors batch D-241; Task 17 D-242.
  - An amended decision gets an "Amended by D-…" line. D-170 gets "Built by D-226 to D-242", and "Amended by D-226" for its library line (`in_app_purchase` → Play Billing Library in Kotlin).
  - `flow.md` gets the entitlement flow D-170 asked for: a new section "The free week and the subscription (`lib/features/subscription/`, Phase 15)".
- **Values:**
  - every new number is a `TtMetrics` constant (colours in `TtColors`), with its source quoted above it: a `proto.css` line or a handoff line;
  - D-19 holds: no raw colour, inset, size, radius or duration in `app/lib/features` or `components`.
- **Access:**
  - text AA; every control has a 48 dp target and a name;
  - light and dark; text 1× and 2×; 360 dp wide;
  - the handoff's screen-reader labels (plan cards, day bar, spinner, locked sheet title, read-only region).
- **Copy:** strings are verbatim in each task, through `app/lib/l10n/app_en.arb`, then `cd app && ../tool/flutter gen-l10n`. The notification's strings are Android resources (`res/values/strings.xml`), as the other reminders' are.
- **Commands:**
  - package: `cd packages/taketray_ui && ../../tool/flutter test <file>`;
  - app: `cd app && ../tool/flutter test <file>`;
  - codegen: `cd app && ../tool/dart run build_runner build --delete-conflicting-outputs`;
  - Pigeon: `cd app && ../tool/dart run pigeon --input pigeons/<file>.dart` (`tool/check_generated` checks it);
  - format only with `tool/dart format`;
  - all checks: `tool/check` from the repo root, which ends `ALL CHECKS PASSED`;
  - Kotlin: `cd app && ../tool/test_android` (`-ProbolectricSdks=35` while iterating, the full run before each commit);
  - release: `tool/check_release_permissions`, which ends `RELEASE PERMISSIONS OK` (before Task 17, run it with `TAKETRAY_ALLOW_PLACEHOLDER_KEY=1`, R15-17);
  - Patrol: `tool/patrol` (Task 15 builds only; Task 18 runs);
  - CI goldens: `tool/pull_ci_goldens`.
- **Goldens (R15-16):**
  - app goldens are macOS-only (`--update-goldens` locally); package macOS goldens are updated in the task, and the package CI goldens come once at the end from the "update goldens" workflow;
  - every changed golden is looked at by eye before the commit;
  - every hub state of screens 41–45 that TakeTray draws is golden, light and dark, at 1×, and each screen's hub "2× text" states at 2×, light and dark. Google Play's own sheet and the notification are system UI and are not drawn.
- **Models (never Haiku; always pass the model):**
  - Opus: the implementers of Tasks 4, 5, 9 and 10;
  - Sonnet: Tasks 1–3, 6–8 and 11–18, every fix and every task review;
  - Opus: the whole-phase review and its re-review (resume the same reviewer).
- **Reviews:**
  - Critical and Important findings are fixed now; Minors are parked for one batch before the final review;
  - a per-step fixer reviews its own fix, and the final review's fix wave gets a separate re-review;
  - the step review may be skipped for Task 16 (docs only). It is never skipped for code, payments (Tasks 4, 5, 9, 10), privacy or the release guard (Tasks 6, 8, 14), phone safety (Tasks 17, 18) or the final review.

## Rulings on the spec's gaps

The design wins wherever it speaks; these rulings fill its silences, settle what the code makes different, and are recorded in the named decision.

- **R15-1 (D-228), no schema change.** Phone state is rows of the existing `settings` key-value table (as `practiceGuideOffered` is, D-222). So the design's "schema changes follow the Drift migration rules" has nothing to apply to: no new table, no schema dump, no migration. If an implementer finds they need one, they stop and ask.
- **R15-2 (D-229), the seam is `PlayPort`, not a `BillingClient` subclass.**
  - `ProductDetails` cannot be built in a test (its constructor is not public), and `BillingClient` is abstract with dozens of methods.
  - So the Kotlin logic talks to an interface that speaks TakeTray's own data classes. `RealPlayPort` is the only file that touches `BillingClient`, `ProductDetails` and `Purchase`.
  - The Robolectric "fake BillingClient" of the design is `FakePlayPort`; TakeTray Dev's fake Google Play is a second `PlayPort`.
- **R15-3 (D-229), tokens stay in Kotlin.**
  - Dart buys by `(productId, offerId?)`. Kotlin keeps the last `ProductDetails` and picks the offer's `offerToken`, or the base plan's when `offerId` is null (the handoff's "Buying" rule).
  - Purchase tokens, order IDs, signatures and JSON are never in a Pigeon message (a test reads the generated Dart classes).
- **R15-4 (D-227), the free week is a floor.**
  - Until the week's end, the entitlement unlocks whatever Play says.
  - A pending payment (UPI Autopay waiting) shows as `pending`, so Settings says "Payment pending", but it unlocks. A first purchase that was refunded or ran out within the week reads `trial` again; `lapsed` exists only after the week.
  - The handoff's table would otherwise lock a person who pressed Subscribe on day 3 for the rest of their free days.
- **R15-5 (D-227), "a purchase was ever seen" means a verified `PURCHASED` one.** A pending payment that was declined never had a plan, so after the week it reads `ended` ("Your free week has ended"), not `lapsed` ("Your plan has ended").
- **R15-6 (D-228), an unreadable start date is a missing one.** It is replaced by now and logged by key name only, like a reinstall (which the owner accepted restarts the week).
- **R15-7 (D-227), days are local calendar days.**
  - Day 1 is the start's local date. "Day n of 7" is clamped to 7.
  - Days left count local dates from today to the end's local date: 1 is "ends tomorrow", and **0 is "ends today"**. The end-day morning would otherwise say "tomorrow".
  - The week itself is exactly `7 × 24 h` from `trialStartedAt`.
- **R15-8 (D-234), how Play's prices are written.**
  - From `priceAmountMicros` and the currency code, with `NumberFormat.simpleCurrency` in the app's locale: no decimals when the amount is whole ("₹899"), two otherwise.
  - "About ₹75 a month" is the yearly price ÷ 12, rounded to a whole unit.
  - Nothing is hard-coded; the amounts and the currency are Play's.
- **R15-9 (D-234), what counts as the launch offer.**
  - Only `offerId == "launch"` with exactly two phases: a finite discounted phase of the base plan's period, then the base plan's own price, infinite.
  - Yearly's discount must be one cycle. Monthly's cycle count is Play's (12 today) and is written into the text.
  - Anything else is ignored (logged by count) and the card shows the base plan.
- **R15-10 (D-234), offers are per product.** Eligibility is "never had *that* subscription", so a person who once had Monthly may see Yearly's offer and Monthly's regular price. Each card follows its own product, and the "Launch offer" tag shows when any card has its offer.
- **R15-11 (D-230, D-234), a pending payment that completes later** shows the snack "Your subscription is active", and Plans, if open, closes. The success dialog is only for a purchase finished in the Plans flow. Its terms come from the offer TakeTray passed to Play, and `Purchase` does not say which offer applied.
- **R15-12 (D-231), there is no debug screen.**
  - The app has none: Dev's existing debug hooks are Kotlin method channels driven by Patrol, and a `--dart-define`.
  - So the fake's switches are a debug-only **"Fake Google Play"** group at the bottom of Settings (`if (kDebugMode)`), over a debug channel `app.taketray/test_billing` that Patrol also uses. Both are proved absent from the release build (dex and `libapp.so`).
- **R15-13 (D-235), what the gate covers beyond the handoff's list.** The handoff's list, plus these. Each is the same act through another door, or the week ending mid-action:
  - To tag's choosing bar: **Tag** and **Skip** (`_tag`, `_skipChosen`; they share code with Tag scene and Skip all);
  - inside the tag player: every tag, Same and Skip (`_act`), and New reel. The player itself cannot be entered while locked, so these matter only when the week ends while it is open;
  - the reel picker's **New reel** row (add and move modes, from the clip viewer and the choosing dock);
  - the reel page's **Add more clips** and **Copy to VN folder** (`send`): both put new clips into an editor's folder. **Done editing** stays open.

  Not gated:
  - the share screen's New reel (it runs in its own engine without billing; parked in `later.md` for the owner);
  - onboarding's reels step;
  - reel edits;
  - moving or adding clips between existing reels;
  - Skipped's Restore.
- **R15-14 (D-235), practice.**
  - The practice container overrides `entitlementControllerProvider` to an unlocked entitlement and `billingBridgeProvider` to a stand-in that refuses everything (R14-15).
  - The Settings › Subscription group and the free-week moments do not show inside a practice run. Plans-once waits until the run ends.
- **R15-15 (D-238), an overdue reminder.**
  - Like Still shooting? (D-106): the app's own mirror write never arms an alarm whose 10:00 has passed, because the Reels banner already says it. The receivers' re-arms (boot, update, clock, zone) still post a missed one if the week has not ended.
  - Posted once per week end (`freeWeekPostedFor`); cancelled, with its alarm, as soon as the mirror stops naming that week (a plan, or the week over).
- **R15-16 (each screen task), goldens.** Every hub state that TakeTray draws, light and dark at 1×; and the hub's own "2× text" states at 2×, light and dark (the hub's list, as R14-16).
- **R15-17 (D-239), release builds without the owner's key.**
  - A release build without `app/android/key.properties` fails with a message naming the file and `docs/dev-setup.md`.
  - The one exception is `TAKETRAY_RELEASE_CHECK_ONLY=1`. `tool/check_release_permissions` sets it, and that build is signed with the debug key and printed as "for the release check only".
  - The licence key placeholder fails `tool/check_release_permissions` unless `TAKETRAY_ALLOW_PLACEHOLDER_KEY=1` turns that one failure into a warning. Every run before Task 17 uses it; Task 18 never does.
- **R15-18 (D-242), two uploads.**
  - Play allows subscription products only after a build with billing is uploaded, and the design has the owner hand over the licence key after that.
  - So the first bundle carries the placeholder key (it only unlocks product creation), and the second carries the real key and is the one the S24 buys with.
  - If the owner gives the key first (it exists already for an app in Play Console: Monetize › Monetization setup › Licensing), one upload is enough.
- **R15-19 (D-237), Plans once is for `ended` only** (not `lapsed`, not `pending`). It opens at app start or resume, after onboarding is done, with no practice run open. The flag is set when the route is pushed.
- **R15-20 (D-235), the locked sheet's reason follows the state:** "Your free week has ended, so …" or "Your plan has ended, so …". `pending` (and the week over) shows the "Payment pending" sheet with OK only.
- **R15-21 (D-234), the success dialog's date** is the purchase's own `purchaseTime` plus the bought offer's first billing period (P1M or P1Y, in local calendar terms).
- **R15-22 (D-234), `ITEM_ALREADY_OWNED`.** Plans asks Play again. If that shows a plan, Plans closes with "Your subscription is active"; otherwise it shows the "Couldn't finish" banner.
- **R15-23 (D-236), Google Play's page.**
  - With a plan: `https://play.google.com/store/account/subscriptions?sku=<productId>&package=app.taketray`. Without: `https://play.google.com/store/account/subscriptions`.
  - Opened through the existing `LinksBridge.openLink` (no new Kotlin). `app.taketray` is a constant, since TakeTray Dev cannot buy.
- **R15-24 (D-238), the Reminders channel's description** grows to name the new reminder: "The evening reminder, the Shooting mode reminder, the VN copies reminder and the day before your free week ends." The channel id and importance are unchanged.
- **R15-25 (controller), the PR's base.** The PR opens after the Phase 13 and Phase 14 PRs are merged (design), against `main`.

## Review Focus

1. **A payer before Google Play answers, or with Play unreachable.**
   - At start-up, offline, after a long trip offline, or after a reinstall.
   - Expected: the last known `active` or `cancelled` unlocks at once and stays unlocked until a check succeeds (the design's call). A reinstall starts a new week, so the payer is unlocked until Play answers `active`.
   - (Task 2 `'Play not answered, last known active 30 days ago: active, unlocks'`; Task 5 `'start-up before Play answers renders unlocked for a payer, and no locked sheet can open'`, `'Play unavailable on resume keeps the last known plan'`.)
2. **A pending payment during the free week.** UPI Autopay waiting on day 3.
   - Expected: nothing locks until the week's end; Settings says "Payment pending"; the week's end with the payment still pending brings the "Payment pending" sheet, not "Subscribe".
   - (Task 2 `'pending within the week: pending, unlocks'`, `'pending after the week: pending, locked'`; Task 10 `'pending after the week: the Payment pending sheet with OK only'`.)
3. **The week ends while TakeTray is open,** even mid-session in the tag player.
   - Expected: the lock arrives at the end instant without a restart, the next tag asks for a plan, and nothing already tagged is undone.
   - (Task 5 `'the week ends while the app is open: locked at the end instant, no restart'`; Task 10 `'the week ends inside the tag player: the next chip tap opens the locked sheet and tags nothing'`.)
4. **A returning subscriber of one product.**
   - Play returns Yearly's `launch` offer but not Monthly's.
   - Expected: Yearly shows its cross-out and the offer, Monthly shows its regular price without a cross-out, and the tag shows. Subscribe buys Yearly with the offer's token and Monthly with the base plan's.
   - (Task 9 `'offer on yearly only: yearly crossed out, monthly regular, tag shown'`; Task 4 `'buy with offerId null uses the base plan token'`.)
5. **Fast or repeated taps around buying.**
   - Subscribe twice, Restore twice, Back while "Opening Google Play…", a locked action tapped twice.
   - Expected: one purchase flow, one restore, one locked sheet. Back during the flow leaves Plans, and Play's late answer is still applied to the entitlement.
   - (Task 9 `'Subscribe twice fast: one buy'`, `'Restore twice fast: one query'`, `'Back during Opening Google Play: Plans closes, the late purchase still unlocks'`; Task 10 `'a locked action tapped twice: one sheet'`.)

## Parked items (`docs/later.md`)

Each item that touches this phase's parts, and where it goes:
- **"Next: free week and subscription"**: this plan. Task 16 moves it to "Built in Phase 15".
- **R14-15, "Keep practice unlocked when Phase 11 adds the gate"**: Task 5 (the override) and Task 10 (`'the whole guide runs with the real entitlement ended'`). Task 5 deletes the item.
- **Phase 13 T2, `ManifestTest.declaredPermissions()` keyed by name**: Task 1. Billing is a merged library adding a permission, which is the case this Minor is about.
- **Phase 11, "Release as an app bundle or split per ABI"**: Task 14 builds and uploads `.aab`, which settles it. Task 14 marks it done.
- **R14-2, "A notification tap during the guide waits until the guide ends"**: kept as it is. The new reminder's tap follows the same rule (Task 13), and the owner's choice for it is still open.
- **Phase 10, "Two TakeTray notifications at once are grouped"**: dropped for this phase. It is standard Android behaviour, and the new reminder is one more Reminders notification under the same rule.
- **Phase 11, the Play Console declaration for `READ_MEDIA_VIDEO`**: stays in Phase 11. It belongs to the listing's declarations, not to billing, and the owner's testing track already holds an upload.
- **Phase 11, "ShareActivity's library uri"**: stays. It does not touch billing or the release signing.

---

## File map

| Area | Create | Modify |
|---|---|---|
| Build, permissions | — | `android/app/build.gradle.kts`, `tool/check_release_permissions`, `ManifestTest.kt` |
| Rule | `domain/models/plan.dart`, `domain/rules/free_week.dart`, `domain/rules/entitlement.dart` | — |
| Store | — | `data/repositories/phone_state_repository.dart` |
| Kotlin bridge | `pigeons/billing_api.dart`, `android/.../billing/{PlayPort,RealPlayPort,PlayBilling,BillingHostApiImpl,PurchaseCheck,PlayLicenceKey}.kt` | `MainActivity.kt`, `{debug,release,profile}/.../DebugHooks.kt` |
| Dart bridge, provider | `platform/billing_bridge.dart`, `features/subscription/view_models/entitlement_controller.dart` | `app.dart`, `practice_guide/practice_scope.dart`, `practice_stand_ins.dart` |
| Dev fake | `src/debug/.../{FakeGooglePlay,DebugBillingHooks}.kt`, `features/subscription/debug/{debug_billing_switches,debug_billing_group}.dart` | `settings_screen.dart`, `tool/check_release_permissions` |
| Package | `components/plan_card.dart`, `components/day_bar.dart`, `components/tag_pill.dart`, `widgetbook/lib/components/subscription.dart` | `buttons.dart` (`busy`), `tt_metrics.dart`, `taketray_ui.dart`, `widgetbook/lib/catalog.dart` |
| Terms, Privacy | `features/subscription/views/{terms_screen,privacy_screen,legal_page}.dart` | `router/routes.dart`, `router/app_router.dart` |
| Plans | `domain/rules/plan_prices.dart`, `view_models/plans_controller.dart`, `views/{plans_screen,subscribed_dialog,restore_purchase}.dart` | `routes.dart`, `app_router.dart` |
| Gate | `views/{require_plan,locked_sheet}.dart` | `to_tag_screen.dart`, `tag_player_screen.dart`, `reels_screen.dart`, `reel_detail_screen.dart`, `reel_choosing_dock.dart`, `reel_picker_sheet.dart`, `shooting_mode_section.dart` |
| Settings | `settings_rows/subscription_group.dart`, `views/subscription_screen.dart` | `settings_screen.dart`, `routes.dart`, `app_router.dart` |
| Moments | `view_models/free_week_moments.dart`, `views/{free_week_sheet,subscription_moments_host,plan_banners}.dart` | `app.dart`, `reels_screen.dart`, `to_tag_screen.dart`, `tag_player_screen.dart` |
| Notification | — | `pigeons/background_api.dart`, `background_bridge.dart`, `background_sync.dart`, `launch_actions.dart`, `BackgroundState.kt`, `BackgroundStateStore.kt`, `ReminderTimes.kt`, `ReminderScheduler.kt`, `ReminderReceiver.kt`, `Notifier.kt`, `LaunchActions.kt`, `Arming.kt`, `res/values/strings.xml` |
| Signing | `tool/build_release_bundle` | `android/app/build.gradle.kts`, `tool/check_release_permissions`, `docs/dev-setup.md` |
| Patrol | `patrol_test/subscription_test.dart`, `patrol_test/support/test_billing.dart` | `patrol_test/support/onboarded.dart` |

App paths are under `app/lib/` unless written in full; `features/subscription/` holds views in `views/` and view models in `view_models/`, as the other features. Kotlin paths are under `app/android/app/src/main/kotlin/app/taketray/` unless `src/debug` or `src/test` is named. Component paths are under `packages/taketray_ui/lib/src/`.

---
### Task 1: Play Billing Library in the build, the permissions it merges, and the release check

**Model:** Sonnet. **D-226** (amends D-170's library line; amends the D-68/D-101 permission list).

**Files:**
- Modify:
  - `app/android/app/build.gradle.kts` (the dependency)
  - `tool/check_release_permissions` (`ALLOWED_PERMISSIONS`, the header comment)
  - `app/android/app/src/test/kotlin/app/taketray/ManifestTest.kt`
  - `docs/decisions.md`, `docs/flow.md` ("Release permission check")
- Read only: `app/build/app/outputs/logs/manifest-merger-release-report.txt`.

**Interfaces:**
- Produces: `com.android.billingclient:billing-ktx` on the app's classpath, and `com.android.vending.BILLING` in the release allow-list.
- **Version:** the newest stable 8.x on Google's Maven, at least 8.0.0, written exactly in `build.gradle.kts` and D-226. Play requires PBL 8 for new apps and updates from 31 Aug 2026.
- **The later.md Minor folded in** (Phase 13, T2): `ManifestTest.declaredPermissions()` collects `(name, maxSdkVersion)` pairs instead of a map by name, so a merged library's second, unbounded entry of a permission is seen.

- [ ] **Step 1: Write the failing tests** (`ManifestTest.kt`):
  ```kotlin
  @Test fun `billing is requested, granted at install`()  // "com.android.vending.BILLING" in requested
  @Test fun `declared permissions keep every entry, also two of one name`()  // a fixture list of two READ_EXTERNAL_STORAGE entries (max 32, none) gives both pairs
  ```
- [ ] **Step 2: Run** `cd app && ../tool/test_android -ProbolectricSdks=35`. Expected: FAIL (BILLING not requested; pairs not collected).
- [ ] **Step 3: Add the dependency, then read the merger report.** After it, write the third test from what the report shows, and run it red:
  ```kotlin
  @Test fun `the queries billing adds are the ones D-226 names, and no package query`()  // the editors test's "nothing else" allows exactly them
  ```
  ```
  (cd app && ../tool/flutter build apk --config-only)
  (cd app/android && ./gradlew :app:processReleaseMainManifest --console=plain)
  grep -n "uses-permission\|queries\|billingclient" app/build/app/outputs/logs/manifest-merger-release-report.txt
  ```
  - Record every line the billing library adds (permissions, `<queries>`, activities, meta-data) in D-226.
  - **Stop point:** if any permission other than `com.android.vending.BILLING` comes from the library, `INTERNET` included, even one that `tools:node="remove"` then drops, stop and report the lines to the controller. The controller asks the owner. Nothing more is written until they answer.
- [ ] **Step 4: Implement:**
  - the pairs in `declaredPermissions()`;
  - the queries the report names in the editors test's allow-list;
  - `com.android.vending.BILLING` in `ALLOWED_PERMISSIONS`, with a comment naming D-226: "granted at install, no prompt, only lets TakeTray talk to the Play Store app".
- [ ] **Step 5: Run:**
  - `cd app && ../tool/test_android` (all SDKs);
  - `tool/check_release_permissions`. Expected: `RELEASE PERMISSIONS OK`, with `com.android.vending.BILLING` in the printed list and `INTERNET` absent;
  - `tool/check`. Expected: `ALL CHECKS PASSED`.

  Then delete the release build output (disk).
- [ ] **Step 6: Mutation checks:**
  - drop BILLING from `ALLOWED_PERMISSIONS`: the release check fails with "com.android.vending.BILLING permission found in release build, and it is not in ALLOWED_PERMISSIONS";
  - the map-by-name `declaredPermissions` back: `'declared permissions keep every entry …'` fails.
- [ ] **Step 7: Docs and commit** `build: add Play Billing Library and allow its billing permission (D-226)`.
  - **D-226:** the version, the report's lines, the INTERNET finding, why BILLING needs no prompt, and the stop rule.
  - D-170: "Amended by D-226" (Kotlin billing behind Pigeon replaces `in_app_purchase`, design decision 1).
  - `flow.md` "Release permission check": the allow-list with BILLING.
  - `later.md`: the Phase 13 T2 `declaredPermissions` Minor is deleted (done).

---

### Task 2: The entitlement rule and the free-week clock

**Model:** Sonnet. **D-227** (builds D-170 decisions 1 and 5; R15-4, R15-5, R15-7).

**Files:**
- Create:
  - `app/lib/domain/models/plan.dart`
  - `app/lib/domain/rules/free_week.dart`
  - `app/lib/domain/rules/entitlement.dart`
  - `app/test/domain/rules/free_week_test.dart`, `app/test/domain/rules/entitlement_test.dart`

**Interfaces:**
- Produces:
  ```dart
  // plan.dart
  enum PlanProduct {
    monthly('taketray_monthly'), yearly('taketray_yearly');
    const PlanProduct(this.productId);
    final String productId;
    static PlanProduct? ofId(String id);
  }
  /// The handoff's entitlement states.
  enum PlanState { trial, active, cancelled, pending, lapsed, ended }
  /// Where Plans was opened from (its `from` query; logs only).
  enum PlansFrom { settings, offer, banner, reminder, locked, ended }

  @immutable
  class PlayPurchase {           // what Play reported, after Kotlin's checks
    const PlayPurchase({required this.product, required this.pending,
      required this.autoRenewing, required this.purchasedAt});
    final PlanProduct product; final bool pending; final bool autoRenewing;
    final DateTime purchasedAt;
  }

  /// The plan as last confirmed by Play, and when (stored, Task 3).
  @immutable
  class LastKnownPlan {
    const LastKnownPlan({required this.state, required this.product, required this.checkedAt});
    final PlanState state; final PlanProduct? product; final DateTime checkedAt;
  }

  @immutable
  class Entitlement {
    final PlanState state;
    final PlanProduct? product;     // active, cancelled, pending: which one
    final FreeWeek freeWeek;
    final DateTime seenAt;          // max(now, latestSeenAt) when worked out
    final bool confirmed;           // Play answered in this session
    /// active, cancelled, or still inside the free week (R15-4).
    bool get unlocks;
    /// ended, lapsed, or pending after the week: Plans' "after" titles and Continue read-only.
    bool get weekOver;
  }

  // free_week.dart
  const Duration freeWeekLength = Duration(days: 7);
  @immutable
  class FreeWeek {
    const FreeWeek(this.startedAt);
    final DateTime startedAt;                 // UTC
    DateTime get endsAt;                      // startedAt + freeWeekLength
    bool isOn(DateTime now);                  // now < endsAt
    /// 1..7, by local date: the start's local date is day 1 (R15-7).
    int dayOf(DateTime now);
    /// Local dates from now's to endsAt's; never negative. 1: ends tomorrow, 0: ends today.
    int daysLeft(DateTime now);
    /// The Reels banner's window: on, and daysLeft <= 1.
    bool endsSoon(DateTime now);
  }

  // entitlement.dart
  /// How long a last known pending plan stands in for Play (a paid one stands in for ever: the design's call).
  const Duration lastKnownWindow = Duration(days: 7);

  /// Play's answer in this session: null until a purchases query succeeds.
  Entitlement entitlementOf({
    required DateTime now,
    required DateTime? trialStartedAt,   // null: the week starts at the effective now
    required DateTime? latestSeenAt,
    required List<PlayPurchase>? play,
    required bool purchaseEverSeen,
    required LastKnownPlan? lastKnown,
  });
  ```
- **Rules** (the effective now is `max(now, latestSeenAt)`, used for every clock decision):
  1. **Play answered:**
     - a purchased one with `autoRenewing` → `active`;
     - a purchased one that does not renew → `cancelled`;
     - two purchased (a plan change overlapping): the renewing one wins; both renewing → yearly; neither → the later `purchasedAt`;
     - purchased and pending together → as if only the purchased one;
     - only pending → `pending`;
     - none → `trial` while the week is on (R15-4); after it, `lapsed` if a purchase was ever seen (or is in this answer), else `ended`.
  2. **Play not answered:**
     - last known `active` or `cancelled`, **of any age** → that state and product (the design's "a payer is never locked");
     - last known `pending` checked within `lastKnownWindow` → `pending`;
     - anything else (an older pending, `lapsed`, `ended`, `trial`, none) → the clock: `trial`, else `lapsed` if a purchase was ever seen, else `ended`.
  3. `unlocks` is `active || cancelled || freeWeek.isOn(seenAt)`, so `pending` unlocks until the week's end (R15-4).
  4. `confirmed` is `play != null`.

- [ ] **Step 1: Write the failing tests.** Times are UTC instants; zone tests run in `tool/check`'s daylight-saving pass.
  - `free_week_test.dart`:
    ```dart
    test('endsAt is exactly 7 x 24 h after the start, also across a DST change', …)
    test('dayOf: day 1 on the start date, 4 three local dates later, 7 on the last, 7 after the end', …)
    test('daysLeft: Mon 12 Oct of a week ending Fri 16 Oct is 4; Thu is 1; Fri before the end is 0; after the end 0', …)
    test('a start at 23:30 local: day 2 begins at the next local midnight', …)
    test('endsSoon from the local day before the end until the end instant, never after', …)
    ```
  - `entitlement_test.dart`, one test per rule row (the handoff's table plus R15-4 and R15-5):
    ```dart
    test('no purchase, day 3: trial, unlocks', …)
    test('no purchase, the instant the week ends: ended, locked', …)
    test('purchased and renewing: active', …); test('purchased, not renewing: cancelled, unlocks', …)
    test('two purchased, the renewing one wins; both renewing: yearly; neither: the later', …)
    test('purchased and pending together: the purchased one', …)
    test('pending within the week: pending, unlocks', …)            // Review Focus 2
    test('pending after the week: pending, locked', …)               // Review Focus 2
    test('none after one was seen: trial while the week is on, lapsed after it', …)
    test('a declined pending, never purchased, after the week: ended, not lapsed', …)   // R15-5
    test('Play not answered, last known active 30 days ago: active, unlocks', …)        // Review Focus 1
    test('Play not answered, last known cancelled 8 days ago: cancelled, unlocks', …)
    test('Play not answered, last known pending 6 days ago: pending; 8 days ago: the clock', …)
    test('Play not answered, nothing known, day 3: trial; after the week, seen before: lapsed', …)
    test('the clock moved back a month: latestSeenAt counts, the week stays ended', …)
    test('the clock moved forward then back: the week stays ended (the accepted cost)', …)
    test('trialStartedAt null: the week starts now', …)
    test('Play answered with an empty list overrides a last known active', …)
    test('confirmed is true only with an answer', …)
    ```
- [ ] **Step 2: Run** `cd app && ../tool/flutter test test/domain/rules/free_week_test.dart test/domain/rules/entitlement_test.dart`. Expected: FAIL (undefined names).
- [ ] **Step 3: Implement** the three files. All are pure Dart, with no clock or Flutter: `now` comes in as an argument.
- [ ] **Step 4: Run** the tests, then `tool/check`. Expected: PASS; `ALL CHECKS PASSED`.
- [ ] **Step 5: Mutation checks:**
  - `unlocks` without the free-week floor: `'pending within the week …'` fails;
  - `lastKnownWindow` applied to `active`: `'… last known active 30 days ago …'` fails;
  - `now` instead of `max(now, latestSeenAt)`: `'the clock moved back …'` fails;
  - `daysLeft` with hours instead of local dates: `'… Fri before the end is 0'` fails;
  - a pending counted as "seen": `'a declined pending …'` fails.
- [ ] **Step 6: Docs and commit** `feat(subscription): the entitlement rule and the free-week clock (D-227)`.
  - **D-227:** the rule table, R15-4, R15-5, R15-7, and the clock-forward cost.
  - `flow.md`: the new section "The free week and the subscription (`lib/features/subscription/`, Phase 15)", starting with "The rule".

---

### Task 3: The free-week dates, the last known plan and the once-only flags in phone state

**Model:** Sonnet. **D-228** (amends D-146's list of phone-state keys an import keeps; R15-1, R15-6).

**Files:**
- Modify: `app/lib/data/repositories/phone_state_repository.dart`.
- Test: `app/test/data/repositories/phone_state_repository_test.dart`, `app/test/data/backup/backup_service_test.dart`.

**Interfaces:**
- Consumes: Task 2's `LastKnownPlan`, `PlanState`, `PlanProduct`.
- Produces (on `PhoneStateRepository`):
  ```dart
  static const freeWeekStartedAtKey = 'freeWeekStartedAt';   // UTC ms
  static const latestSeenAtKey = 'latestSeenAt';             // UTC ms
  static const lastKnownPlanKey = 'lastKnownPlan';           // {"state","product"|null,"checkedAtMs"}
  static const purchaseEverSeenKey = 'purchaseEverSeen';
  static const freeWeekSheetShownKey = 'freeWeekSheetShown';
  static const plansAtEndShownKey = 'plansAtEndShown';

  /// The clock's two dates, read only.
  Future<({DateTime? startedAt, DateTime? latestSeenAt})> planClock();
  /// In one transaction: the start becomes [now] if missing or unreadable
  /// (R15-6); latestSeenAt becomes max(stored, now). Returns what is stored
  /// after. The first call of this build on an existing install starts its week.
  Future<({DateTime startedAt, DateTime latestSeenAt})> touchPlanClock(DateTime now);
  Future<LastKnownPlan?> lastKnownPlan();           // unreadable: null
  Future<void> recordPlanCheck(LastKnownPlan plan);
  Future<bool> purchaseEverSeen();
  Future<void> markPurchaseSeen();
  Future<bool> freeWeekSheetShown();  Future<void> markFreeWeekSheetShown();
  Future<bool> plansAtEndShown();     Future<void> markPlansAtEndShown();
  /// Emits whenever one of the four plan keys (start, latestSeenAt,
  /// lastKnownPlan, purchaseEverSeen) changes; other keys do not emit.
  Stream<void> watchPlan();
  ```
- **Rules:**
  - Unreadable values are logged by key name only.
  - The class doc's key list grows by six, and says that none is exported and an import keeps them all.
  - `BackupService._removedSettingKeys` is unchanged; a test pins that.

- [ ] **Step 1: Write the failing tests:**
  ```dart
  // phone_state_repository_test.dart
  test('touchPlanClock on an empty store: both dates are now', …)
  test('a second touch keeps the start and moves latestSeenAt only forward', …)
  test('a touch with the clock moved back: latestSeenAt stays', …)
  test('an existing install (onboardingDone, no start): its week starts at this touch', …)
  test('two touches at once write one start', …)                     // Future.wait of two touches
  test('an unreadable start is replaced by now and its key logged, not its value', …)
  test('lastKnownPlan round trip; unreadable (bad JSON, unknown state) is null', …)
  test('purchaseEverSeen and both flags: false until marked, unreadable is false', …)
  test('watchPlan emits for each of the four plan keys and not for homeTipSeen or the flags', …)
  // backup_service_test.dart
  test('no plan key is exported', …)
  test('an import keeps all six plan keys as they were', …)
  ```
- [ ] **Step 2: Run** `cd app && ../tool/flutter test test/data/repositories/phone_state_repository_test.dart test/data/backup/backup_service_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement** the keys and methods, following `_flag`, `_markFlag`, `lastExport` and the transaction pattern of `recordVolumeVersion`.
- [ ] **Step 4: Run** the tests, then `tool/check`. Expected: PASS; `ALL CHECKS PASSED`.
- [ ] **Step 5: Mutation checks:**
  - `touchPlanClock` outside a transaction: `'two touches at once …'` fails;
  - `latestSeenAt = now` instead of the max: `'… clock moved back …'` fails;
  - a plan key added to `_removedSettingKeys`: `'an import keeps all six …'` fails.
- [ ] **Step 6: Docs and commit** `feat(subscription): keep the free week and the last known plan in phone state (D-228)`.
  - **D-228:** the six keys, R15-1, R15-6, "existing installs get a full week from this build's first launch", and that the import keeps them.
  - D-146: "Amended by D-228".
  - `flow.md`: the subscription section, "What is stored" (the six keys and the import rule).

---

### Task 4: The Kotlin billing bridge

**Model:** Opus. **D-229** (R15-2, R15-3).

**Files:**
- Create:
  - `app/pigeons/billing_api.dart`, and its generated `lib/platform/billing_api.g.dart` and `android/.../billing/BillingApi.g.kt`
  - `billing/PlayPort.kt` (the seam and its data classes)
  - `billing/RealPlayPort.kt` (the only file that touches `BillingClient`)
  - `billing/PlayBilling.kt` (the process-wide owner: one port, one listener)
  - `billing/BillingHostApiImpl.kt`
  - `billing/PurchaseCheck.kt` (`fun interface PurchaseCheck`, `SignatureCheck`)
  - `billing/PlayLicenceKey.kt`
  - tests `src/test/kotlin/app/taketray/billing/{FakePlayPort,BillingHostApiImplTest,SignatureCheckTest,PlayLicenceKeyTest}.kt`
- Modify:
  - `MainActivity.kt` (set up, `onResume`, clean-up)
  - `src/{debug,release,profile}/kotlin/app/taketray/DebugHooks.kt` (`billing(context): DebugBilling?`, null in all three until Task 6)
  - `docs/flow.md`, `docs/decisions.md`

**Interfaces:**
- Produces, the Pigeon contract (`billing_api.dart`, Kotlin package `app.taketray.billing`, `errorClassName: 'BillingError'`):
  ```dart
  enum BillingStatusMsg { ok, unavailable, error, userCancelled, alreadyOwned, busy }
  enum RecurrenceMsg { infinite, finite, once }
  class PricePhaseMsg { int priceMicros; String currencyCode; String billingPeriod; int billingCycleCount; RecurrenceMsg recurrence; }
  class OfferMsg { String basePlanId; String? offerId; List<PricePhaseMsg> phases; }   // offerId null: the base plan
  class ProductMsg { String productId; List<OfferMsg> offers; }
  class ProductsMsg { BillingStatusMsg status; List<ProductMsg> products; }
  class PurchaseMsg { String productId; bool pending; bool autoRenewing; int purchaseTimeMs; }
  class PurchasesMsg { BillingStatusMsg status; List<PurchaseMsg> purchases; }

  @HostApi() abstract class BillingHostApi {
    @async ProductsMsg products();                         // taketray_monthly and taketray_yearly, SUBS
    @async PurchasesMsg purchases();                       // verify, acknowledge, report
    @async PurchasesMsg buy(String productId, String? offerId);  // completes when Play's listener answers
  }
  @FlutterApi() abstract class BillingFlutterApi {
    /// A full, checked purchases list after Play changed something outside buy().
    void onPurchasesChanged(PurchasesMsg purchases);
  }
  ```
- Produces, the Kotlin seam (`PlayPort.kt`):
  ```kotlin
  enum class PlayCode { OK, USER_CANCELED, ITEM_ALREADY_OWNED, BILLING_UNAVAILABLE, SERVICE_UNAVAILABLE, ERROR }
  data class PlayPhase(val priceMicros: Long, val currency: String, val period: String, val cycles: Int, val recurrence: Int)
  data class PlayOffer(val basePlanId: String, val offerId: String?, val offerToken: String, val phases: List<PlayPhase>)
  data class PlayProduct(val productId: String, val offers: List<PlayOffer>)
  data class PlayPurchase(val productIds: List<String>, val purchased: Boolean, val pending: Boolean,
      val autoRenewing: Boolean, val acknowledged: Boolean, val purchaseTimeMs: Long,
      val token: String, val originalJson: String, val signature: String)
  interface PlayPort {
      suspend fun products(ids: List<String>): Pair<PlayCode, List<PlayProduct>>
      suspend fun purchases(): Pair<PlayCode, List<PlayPurchase>>
      /** Starts Play's purchase sheet; the result arrives on [updates]. */
      fun launch(activity: Activity, productId: String, offerToken: String): PlayCode
      suspend fun acknowledge(token: String): PlayCode
      fun showInAppMessages(activity: Activity, onStatusUpdated: () -> Unit)
      /** Play's PurchasesUpdatedListener, as (code, purchases). */
      var updates: ((PlayCode, List<PlayPurchase>) -> Unit)?
  }
  fun interface PurchaseCheck { fun verify(originalJson: String, signature: String): Boolean }
  /** RSA, SHA1withRSA, X.509 key in Base64; any failure (bad key, bad Base64, bad signature) is false, never a throw. */
  class SignatureCheck(publicKeyBase64: String) : PurchaseCheck
  object PlayLicenceKey { const val PLACEHOLDER = "TAKETRAY_PLACEHOLDER_PLAY_LICENCE_KEY"; const val BASE64 = PLACEHOLDER; val isPlaceholder: Boolean }
  /** What a debug build swaps in (Task 6); null in release and profile. */
  class DebugBilling(val port: PlayPort, val check: PurchaseCheck)
  ```
- **Rules:**
  - **`RealPlayPort`:**
    - `BillingClient.newBuilder(context)` with the listener, `enablePendingPurchases(...)` as PBL 8 requires, and `enableAutoServiceReconnection()`; every call ensures the connection first.
    - Product details are queried for SUBS. The last `ProductDetails` by product id are kept for `launch`. In-app messages use the TRANSACTIONAL category.
    - It maps response codes to `PlayCode` (anything unknown is `ERROR`).
  - **`PlayBilling.shared(context)`** owns one port per process (the client outlives an activity, as `CopyEngine.shared` does). `MainActivity` takes `DebugHooks.billing(this)?.port ?: PlayBilling.shared(this).port`, and the check from the same place or `SignatureCheck(PlayLicenceKey.BASE64)`.
  - **`products()`:**
    - each product maps with every offer Play returned; the `offerToken` stays in Kotlin;
    - `BILLING_UNAVAILABLE` → `unavailable`; `USER_CANCELED`, `SERVICE_UNAVAILABLE` and `ERROR` → `error`.
  - **`purchases()`:**
    1. Each purchase whose `verify(originalJson, signature)` fails is dropped: not reported, not acknowledged. Only the count is logged.
    2. Each verified, purchased, unacknowledged one is acknowledged. A failed acknowledge is logged by code, the purchase is still reported, and the next query tries again.
    3. Pending ones are reported and never acknowledged.
    4. A purchase naming neither product id is dropped (count logged).
  - **`buy(productId, offerId)`:**
    - The token is the offer's, or the base plan's when `offerId` is null (R15-3).
    - Unknown product or offer (no details yet: products are queried first, once) → `error`, nothing launched.
    - A buy while one waits → `busy`, nothing launched.
    - No activity → `BillingError("no-activity")`.
    - When the listener answers: `OK` → the same checks as `purchases()`, then `ok` with the list; `USER_CANCELED` → `userCancelled`; `ITEM_ALREADY_OWNED` → `alreadyOwned`; anything else → `error`.
  - **Outside a buy:** a listener call, or an in-app message whose result is `SUBSCRIPTION_STATUS_UPDATED`, runs a full `purchases()` and sends it through `BillingFlutterApi.onPurchasesChanged`.
  - **`onHostResumed(activity)`** calls `showInAppMessages`. `MainActivity.onResume` calls it, which covers start and resume. `onHostGone()` fails a waiting buy with `no-activity` and drops the activity.
  - **Logs (tag `TakeTrayBilling`):** the method, the status, product names and counts. Never `token`, `originalJson`, `signature`, an order ID or an account.
  - **The key:** `SignatureCheck(PlayLicenceKey.BASE64)` with the placeholder verifies nothing, so a release build with the placeholder unlocks no one. Task 14's release guard and Task 17's real key exist for this.

- [ ] **Step 1: Write the failing tests:**
  - `SignatureCheckTest.kt`, with a 2048-bit pair from `KeyPairGenerator` and `Signature("SHA1withRSA")`:
    ```kotlin
    @Test fun `a signature made with the pair's private key verifies`()
    @Test fun `changed JSON, another key, an empty or garbage signature: false`()
    @Test fun `a garbage key or bad Base64: false, never a throw`()
    ```
  - `PlayLicenceKeyTest.kt`:
    ```kotlin
    @Test fun `the committed key parses as an RSA public key`()   // Assume.assumeFalse(PlayLicenceKey.isPlaceholder): skipped until Task 17
    @Test fun `the placeholder is named so the release check can find it`()  // BASE64 == PLACEHOLDER today; PLACEHOLDER contains "TAKETRAY_PLACEHOLDER"
    ```
  - `BillingHostApiImplTest.kt` (Robolectric, `FakePlayPort` with a `TestCheck` that accepts signatures `"good"`):
    ```kotlin
    @Test fun `products maps both products with the base plan and the launch offer, tokens absent`()
    @Test fun `a product Play does not return is absent; BILLING_UNAVAILABLE is unavailable`()
    @Test fun `purchases acknowledges a verified purchased one once, and not when already acknowledged`()
    @Test fun `a pending purchase is reported and not acknowledged`()
    @Test fun `a bad signature is dropped, not acknowledged, and the log has the count only`()
    @Test fun `a failed acknowledge still reports the purchase and is tried at the next query`()
    @Test fun `buy with offerId launch uses that offer's token`()
    @Test fun `buy with offerId null uses the base plan token`()                    // Review Focus 4
    @Test fun `buy completes from the listener: OK purchased, USER_CANCELED, ITEM_ALREADY_OWNED, PENDING, ERROR`()
    @Test fun `buy of an unknown offer launches nothing and answers error`()
    @Test fun `a second buy while one waits answers busy and launches nothing`()
    @Test fun `the host gone fails a waiting buy with no-activity`()
    @Test fun `a listener call outside buy sends a full checked list to Flutter`()
    @Test fun `onHostResumed shows in-app messages; a status update sends a fresh list`()
    @Test fun `no log line holds a token, JSON, a signature or an order id`()       // ShadowLog over every test path
    ```
  - Dart, `test/platform/billing_api_shape_test.dart`: the generated message classes have no field whose name contains `token`, `signature`, `json`, `order` or `account`. It reads `lib/platform/billing_api.g.dart`.
- [ ] **Step 2: Run** `cd app && ../tool/test_android -ProbolectricSdks=35` and the Dart test. Expected: FAIL (no classes).
- [ ] **Step 3: Implement:**
  - write `billing_api.dart` and run Pigeon;
  - then the Kotlin files;
  - then `MainActivity`: set up `BillingHostApi` and `BillingFlutterApi`, call `onHostResumed` in `onResume`, and in clean-up `setUp(messenger, null)` and `onHostGone`;
  - then the three `DebugHooks.billing` stubs.
- [ ] **Step 4: Run** `cd app && ../tool/test_android`, the Dart test, then `tool/check`. Expected: PASS; `ALL CHECKS PASSED`.
- [ ] **Step 5: Mutation checks:**
  - acknowledge also pending ones: `'a pending purchase is … not acknowledged'` fails;
  - report unverified ones: `'a bad signature is dropped …'` fails;
  - always the first offer's token: `'buy with offerId null …'` fails;
  - log `purchase.token`: `'no log line holds …'` fails;
  - `SignatureCheck` letting an exception out: `'a garbage key … never a throw'` fails.
- [ ] **Step 6: Docs and commit** `feat(billing): Play Billing behind TakeTray's own bridge (D-229)`.
  - **D-229:** the contract, R15-2, R15-3, the acknowledge rule (Play refunds after 3 days), the signature rule (a failed one is ignored, count logged), in-app messages on resume, and the placeholder key.
  - `flow.md`: a new "Billing bridge (`lib/platform/billing_bridge.dart`, `pigeons/billing_api.dart`, `android/.../billing/`, Phase 15, D-229)" section in the style of "Links bridge"; "Android unit tests" lists the new tests.

---

### Task 5: The Dart billing bridge and the entitlement provider

**Model:** Opus. **D-230** (R15-11).

**Files:**
- Create:
  - `app/lib/platform/billing_bridge.dart`
  - `app/lib/features/subscription/view_models/entitlement_controller.dart`
  - `app/test/support/fake_billing_bridge.dart`
  - tests `app/test/platform/billing_bridge_test.dart`, `app/test/features/subscription/entitlement_controller_test.dart`
- Modify:
  - `app/lib/app.dart` (read the controller at start)
  - `app/lib/features/practice_guide/practice_scope.dart`, `practice_stand_ins.dart` (R15-14)
  - `app/test/support/vm_harness.dart` (the fake in `overrides`)
  - `app/test/features/practice_guide/practice_isolation_test.dart` (the billing stand-in refused nothing)

**Interfaces:**
- Consumes: Task 2 (`entitlementOf`, the models), Task 3 (`touchPlanClock`, `lastKnownPlan`, `recordPlanCheck`, `purchaseEverSeen`, `markPurchaseSeen`), Task 4 (the Pigeon API).
- Produces:
  ```dart
  // billing_bridge.dart
  enum BillingStatus { ok, unavailable, error, userCancelled, alreadyOwned, busy }
  @immutable class PricePhase { final int priceMicros; final String currency; final String period; final int cycles; final Recurrence recurrence; }
  enum Recurrence { infinite, finite, once }
  @immutable class PlayOffer { final String basePlanId; final String? offerId; final List<PricePhase> phases; }
  @immutable class PlayProduct { final PlanProduct product; final List<PlayOffer> offers; }
  @immutable class PlayProducts { final BillingStatus status; final List<PlayProduct> products; }
  @immutable class PlayPurchases { final BillingStatus status; final List<PlayPurchase> purchases; }

  abstract interface class BillingBridge {
    Future<PlayProducts> products();
    Future<PlayPurchases> purchases();
    Future<PlayPurchases> buy(PlanProduct product, {String? offerId});
    /// Play changed something outside buy (Task 4's onPurchasesChanged).
    Stream<PlayPurchases> get changes;
  }
  class PigeonBillingBridge implements BillingBridge { … }   // a PlatformException is status error, logged by code
  @Riverpod(keepAlive: true) BillingBridge billingBridge(Ref ref);

  // entitlement_controller.dart
  @Riverpod(keepAlive: true)
  class EntitlementController extends _$EntitlementController {
    /// touchPlanClock, then the provisional entitlement (play: null) at once,
    /// then a check() in the background.
    @override Future<Entitlement> build();
    /// Asks Play for the purchases. On ok: works the entitlement out with the
    /// answer, records it (recordPlanCheck), marks a purchase seen, and emits.
    /// Otherwise it keeps what it has (logged by status).
    Future<void> check();
    /// A purchases list from buy() or restore: as an ok answer.
    Future<void> apply(PlayPurchases answer);
    /// Fires once each time a pending purchase becomes purchased (R15-11).
    Stream<void> get pendingCompleted;
  }
  /// The practice's entitlement: unlocked, never asks Play (R15-14).
  Entitlement practiceEntitlement(DateTime now);
  /// The practice container's controller: builds practiceEntitlement; check() and apply() do nothing.
  class PracticeEntitlement extends EntitlementController { … }

  // fake_billing_bridge.dart
  class FakeBillingBridge implements BillingBridge {
    BillingStatus productsStatus = BillingStatus.ok;
    List<PlayProduct> productList = launchProducts();    // ₹149/₹129×12, ₹1,199/₹899×1 in micros, "INR"
    BillingStatus purchasesStatus = BillingStatus.ok;
    List<PlayPurchase> owned = const [];
    PlayPurchases Function(PlanProduct, String?)? onBuy; // default: purchased, renewing, now
    final List<(PlanProduct, String?)> bought = [];
    int purchasesAsked = 0;
    void hold(); void release();                          // as FakeLinksBridge
    void emit(PlayPurchases change);
  }
  List<PlayProduct> launchProducts({bool monthlyOffer = true, bool yearlyOffer = true});
  ```
- **Rules:**
  - **When it asks Play:** at build (app start), on every `AppLifecycleState.resumed` (an `AppLifecycleListener` it disposes), on every `changes` event, and after `apply`.
  - **One check at a time:** a check asked for while one runs costs one more after it, never two (as `BackgroundSync`).
  - **Re-evaluated without Play:**
    - a `Timer` at `freeWeek.endsAt` while the week is on, so the lock arrives at the end (Review Focus 3);
    - the clock is touched again on resume.
  - **What is recorded:** `recordPlanCheck(LastKnownPlan(state, product, now))` after each ok answer; `markPurchaseSeen` when the answer holds a purchased one.
  - **A pending purchase that becomes purchased** (through `changes` or a check): the state moves from pending to active or cancelled, and `pendingCompleted` fires once, so Task 12's host shows the snack (R15-11).
  - **Logs:** the state, `confirmed`, status codes and counts.
  - **`app.dart`:** `initState` reads `entitlementControllerProvider` after `backgroundSyncProvider.start()`. This is the first launch of the build, which touches the clock.
  - **Practice:**
    - `practiceOverrides` gains `entitlementControllerProvider.overrideWith(PracticeEntitlement.new)`, which builds `practiceEntitlement`, and `billingBridgeProvider.overrideWithValue(PracticeBillingBridge())`;
    - the stand-in answers `unavailable` and records each call in `refused`.
  - **The harness:** `VmHarness.overrides` gains `billingBridgeProvider.overrideWithValue(billing)`, where `billing` is a `FakeBillingBridge` with no purchases. A fresh harness is therefore in its free week, unlocked.

- [ ] **Step 1: Write the failing tests:**
  - `billing_bridge_test.dart` (a stub `BillingHostApi`):
    ```dart
    test('products map phases, periods, cycles and recurrence; an unknown product id is dropped', …)
    test('purchases map to PlayPurchase in UTC; a PlatformException is status error, code logged', …)
    test('buy passes the product id and offer id', …)
    test('onPurchasesChanged reaches changes', …)
    ```
  - `entitlement_controller_test.dart` (VmHarness with `FixedClock`):
    ```dart
    test('first build on an empty store: trial, unconfirmed, then confirmed after Play answers', …)
    test('start-up before Play answers renders unlocked for a payer, and no locked sheet can open', …)  // Review Focus 1; last known active, Play held
    test('Play unavailable on resume keeps the last known plan', …)                                  // Review Focus 1
    test('an ok answer records the last known plan and marks a purchase seen', …)
    test('the week ends while the app is open: locked at the end instant, no restart', …)            // Review Focus 3; fake async past endsAt
    test('resume touches the clock and asks Play once', …)
    test('three resumes during a running check: two queries, not four', …)
    test('a change from Play (pending to purchased) unlocks and fires pendingCompleted once', …)
    test('apply(answer) after a buy emits active without waiting for a query', …)
    test('the practice container: unlocked with the real week ended, and Play never asked', …)       // R15-14
    test('logs hold states and counts only', …)
    ```
  - `practice_isolation_test.dart`: the billing stand-in's `refused` is empty after a whole guide.
- [ ] **Step 2: Run** `cd app && ../tool/flutter test test/platform/billing_bridge_test.dart test/features/subscription test/features/practice_guide/practice_isolation_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement** the bridge, the fake, the controller, the practice overrides and the harness line; then `build_runner`.
- [ ] **Step 4: Run** the tests, then `tool/check`. Expected: PASS; `ALL CHECKS PASSED`. Every existing whole-app test is still green: a fresh harness is unlocked.
- [ ] **Step 5: Mutation checks:**
  - no timer at `endsAt`: `'the week ends while the app is open …'` fails;
  - provisional built from `lastKnown` only when it is fresh: `'start-up before Play answers … payer'` fails;
  - an error answer treated as an empty list: `'Play unavailable on resume …'` fails;
  - the practice override removed: `'the practice container: unlocked …'` fails.
- [ ] **Step 6: Docs and commit** `feat(subscription): the billing bridge in Dart and one entitlement provider (D-230)`.
  - **D-230:** when Play is asked, the one-check rule, the end-of-week timer, what is recorded, R15-11 and R15-14.
  - D-219: "Amended by D-230" (the practice overrides).
  - `later.md`: delete R14-15 (built).
  - `flow.md` subscription section, "The provider".

---
### Task 6: TakeTray Dev's fake Google Play and its switches

**Model:** Sonnet. **D-231** (R15-12; amends D-77's list of debug-only code).

**Files:**
- Create:
  - `app/android/app/src/debug/kotlin/app/taketray/FakeGooglePlay.kt`, `DebugBillingHooks.kt`
  - tests `src/test/kotlin/app/taketray/{FakeGooglePlayTest,DebugBillingHooksTest}.kt`
  - `app/lib/features/subscription/debug/debug_billing_switches.dart`, `debug_billing_group.dart`
  - `app/test/features/subscription/debug_billing_group_test.dart`
- Modify:
  - `src/debug/.../DebugHooks.kt` (`billing()` returns the fake, and `register` adds the channel)
  - `app/lib/features/settings/views/settings_screen.dart` (`if (kDebugMode) const DebugBillingGroup()` last)
  - `phone_state_repository.dart` (`debugSetFreeWeek`, `debugClearMoments`)
  - `tool/check_release_permissions`

**Interfaces:**
- Consumes: Task 4's `PlayPort`, `PurchaseCheck`, `DebugBilling`; Task 3's keys; Task 5's `entitlementControllerProvider.notifier.check()`.
- Produces:
  ```kotlin
  /** A Google Play that lives in SharedPreferences "fake_google_play" (so it survives restarts; pm clear resets it). */
  class FakeGooglePlay(context: Context) : PlayPort {
      enum class Owned { NONE, MONTHLY, YEARLY }
      enum class NextBuy { SUCCESS, CANCEL, ERROR, PENDING, ALREADY_OWNED }
      var owned: Owned; var pending: Boolean; var autoRenewing: Boolean
      var monthlyOffer: Boolean; var yearlyOffer: Boolean     // launch offer eligible
      var reachable: Boolean                                  // false: every call BILLING_UNAVAILABLE
      var nextBuy: NextBuy
      val acknowledged: List<String>                          // product ids, for tests
      fun completePending()                                   // pending -> purchased, fires updates
  }
  /** Purchases from the fake are unsigned: TakeTray Dev only. */
  object TrustingCheck : PurchaseCheck
  /** Channel "app.taketray/test_billing": state(), set(map), completePending(), reset(). */
  object DebugBillingHooks { const val CHANNEL = "app.taketray/test_billing"; fun register(engine: FlutterEngine, fake: FakeGooglePlay) }
  ```
  ```dart
  // debug_billing_switches.dart (debug builds only; reached only under kDebugMode)
  class DebugBillingSwitches {
    Future<Map<String, Object?>> state();
    Future<void> set({String? owned, bool? pending, bool? autoRenewing, bool? monthlyOffer,
      bool? yearlyOffer, bool? reachable, String? nextBuy});
    Future<void> completePending();
    Future<void> reset();
  }
  // PhoneStateRepository (debug use only)
  Future<void> debugSetFreeWeek(DateTime startedAt, {required DateTime now});  // start and latestSeenAt written as given
  Future<void> debugClearMoments();                                             // both once-only flags false
  ```
- **Rules:**
  - **The fake's prices:** the product details carry the design's prices in micros, INR, with the `launch` offers in R15-9's shape, so Dev shows what Play will. `launch` blocks the sheet for 400 ms before answering, so "Opening Google Play…" can be seen.
  - **The group** ("Fake Google Play · TakeTray Dev only"), last in Settings, debug builds only. Rows, each applying at once and then calling `check()`:
    - **Purchase:** none, monthly, yearly (a menu);
    - **Pending** (switch); **Renews** (switch);
    - **Launch offer:** both, yearly only, none (a menu);
    - **Google Play reachable** (switch);
    - **Next Subscribe:** success, cancel, error, pending, already owned (a menu);
    - **Complete the pending payment;**
    - **Free week:** start again now, ends tomorrow (started 6 days ago), ended (started 7 days and 1 minute ago). These go through `debugSetFreeWeek`.
    - **Show the free-week sheet and Plans-once again** (`debugClearMoments`);
    - **Reset** the fake.
  - **The group's own strings are plain Dart literals,** not in `app_en.arb`: debug-only text, never translated, never shipped.
  - **The release guard** (`tool/check_release_permissions`):
    - `FORBIDDEN_DEX_STRINGS` gains `FakeGooglePlay`, `DebugBillingHooks`, `TrustingCheck` and `test_billing`;
    - a new step unzips `lib/arm64-v8a/libapp.so` and greps it for `test_billing` and `Fake Google Play`, after first finding the probe `BillingHostApi` (so a scan that finds nothing cannot pass). A hit is "debug billing code found in the release Dart snapshot".

- [ ] **Step 1: Write the failing tests:**
  - `FakeGooglePlayTest.kt`:
    ```kotlin
    @Test fun `the default fake: both products with launch offers, nothing owned`()
    @Test fun `owned yearly, renewing: purchases has one purchased, unacknowledged at first`()
    @Test fun `unreachable: every call BILLING_UNAVAILABLE`()
    @Test fun `next buy: each choice answers through updates as Play would`()
    @Test fun `completePending turns the purchase into purchased and fires updates`()
    @Test fun `the state survives a new instance (SharedPreferences)`()
    ```
  - `DebugBillingHooksTest.kt`: `set` with each key, a wrong type is `bad-argument`, `state` returns what was set, and `reset` clears it.
  - `debug_billing_group_test.dart`, over a mock `test_billing` channel:
    ```dart
    testApp('in a debug test build, Settings ends with the Fake Google Play group', …)
    testApp('Free week › ended: the entitlement is ended at once', …)
    testApp('Purchase › yearly: set is sent and the entitlement checks again', …)
    ```
- [ ] **Step 2: Run** `cd app && ../tool/test_android -ProbolectricSdks=35` and the Dart test. Expected: FAIL.
- [ ] **Step 3: Implement** the fake, the hooks, the debug `DebugHooks` wiring, the Dart switches and the group, and the two debug repository methods.
- [ ] **Step 4: Run:**
  - `cd app && ../tool/test_android`;
  - the Dart test;
  - `tool/check`;
  - `TAKETRAY_ALLOW_PLACEHOLDER_KEY=1 tool/check_release_permissions` (the variable takes effect from Task 14; until then the script ignores it).

  Expected: PASS; `ALL CHECKS PASSED`; `RELEASE PERMISSIONS OK` with the new "No debug billing code in the release Dart snapshot" line. Delete the release output.
- [ ] **Step 5: Mutation checks:**
  - move `TrustingCheck` to `src/main` (and use it): the release check fails on `TrustingCheck`;
  - remove the `kDebugMode` guard round the group: the release check fails on `test_billing` in `libapp.so`;
  - the libapp probe misspelled: the release check fails on "the Dart snapshot scan could not find …".

  Revert each.
- [ ] **Step 6: Docs and commit** `feat(dev): a fake Google Play with switches for TakeTray Dev (D-231)`.
  - **D-231:** R15-12, the switches, the release proof (dex and `libapp.so`).
  - D-77: "Amended by D-231".
  - `flow.md` "Release permission check" (the new strings and step) and the subscription section, "TakeTray Dev".
  - `dev-setup.md`: "Fake Google Play in TakeTray Dev", one paragraph.

---

### Task 7: The plan card, the day bar, the tag pill and the busy button in `taketray_ui`

**Model:** Sonnet. **D-232**.

**Files:**
- Create:
  - `packages/taketray_ui/lib/src/components/plan_card.dart`, `day_bar.dart`, `tag_pill.dart`
  - tests `plan_card_test.dart`, `plan_card_golden_test.dart`, `day_bar_test.dart`, `day_bar_golden_test.dart`, `tag_pill_test.dart` (in `packages/taketray_ui/test/components/`)
  - `widgetbook/lib/components/subscription.dart`
- Modify:
  - `components/buttons.dart` (`busy`)
  - `buttons_test.dart`, `buttons_golden_test.dart`
  - `theme/tt_metrics.dart`, `taketray_ui.dart` (exports), `widgetbook/lib/catalog.dart`

**Interfaces:**
- Produces:
  ```dart
  /// A plan as a radio card (`proto.css` .pl-plan): radio mark, name with an
  /// optional badge, the price column (an optional crossed-out regular price,
  /// the price, its period), and a sub-line under it all.
  class TtPlanCard extends StatelessWidget {
    const new({
      required this.name, this.badge, required this.price, this.regularPrice,
      required this.per, required this.sub, required this.selected,
      required this.onTap,            // null: off (aria-disabled)
      required this.semanticsLabel,   // the full label; the strike is not announced
      super.key,
    });
  }
  /// The loading card (`.pl-plan.skel`): two skeleton lines, excluded from semantics.
  class TtPlanCardSkeleton extends StatelessWidget { const new({super.key}); }
  /// A group of [TtPlanCard]s with radiogroup semantics, labelled [label].
  class TtPlanGroup extends StatelessWidget { const new({required this.label, required this.children, this.busy = false, super.key}); }
  /// Seven segments, the first [day] on (`.pl-days`); one image, labelled.
  class TtDayBar extends StatelessWidget { const new({required this.day, this.of = 7, required this.semanticsLabel, super.key}); }
  /// A tertiary-container pill (`.pl-tag` with [icon], `.pl-save` without).
  class TtTagPill extends StatelessWidget { const new(this.label, {this.icon, super.key}); }
  // TtButton gains:
  /// While true: a 18 dp spinner in place of the icon, the button off, and
  /// [busyLabel] as the spinner's name ("Opening Google Play").
  final bool busy; final String? busyLabel;
  ```
- **Rules and metrics** (each a `TtMetrics` constant, its `proto.css` line quoted above it):
  - **`.pl-plan`:**
    - min height 72, padding 14 / 16, radius `shape-large` (16), column gap 12, row gap 2;
    - 1 dp `outlineVariant` border on `surfaceContainerLow`;
    - selected: a 2 dp `primary` border, padding 13 / 15, `secondaryContainer` and `onSecondaryContainer`, and the sub-line takes the card's colour.
  - **The radio:** `TtRadioMark` (20 dp), centred over the two rows.
  - **The name and price:** the name titleMedium, the price titleMedium with tabular figures, the period labelSmall at 85 %.
  - **The cross-out:** labelMedium `onSurfaceVariant` (the card's colour when selected), struck 1.5 dp.
  - **The sub-line:** bodySmall `onSurfaceVariant`, under the name and price columns.
  - **At text ≥ `largeTextScale` (1.5)** (`.fs2 .pl-plan`): the price moves under the name, inline (strike, price, period on one baseline).
  - **`.pl-days`:** seven equal segments, gap 4, height 6, radius 3; on `primary`, off `surfaceContainerHighest`.
  - **`.pl-tag`:** padding 2 / 10 / 2 / 8, the icon 16, labelMedium, `tertiaryContainer` / `onTertiaryContainer`. `.pl-save` has padding 2 / 8 and no icon.
  - **Semantics:**
    - the card is one node with `semanticsLabel`, a radio (`SemanticsRole.radio`, `checked: selected`), enabled when `onTap` is set;
    - the group is `SemanticsRole.radioGroup`, labelled;
    - the day bar is one image node;
    - a busy button reads `busyLabel` and is not enabled.
  - Every target is ≥ 48 dp. AA holds in light and dark for every text (`expectTtAccessible`).

- [ ] **Step 1: Write the failing tests:**
  ```dart
  testWidgets('a plan card: one radio node with the full label; checked follows selected', …)
  testWidgets('the struck price is not in the semantics tree', …)
  testWidgets('onTap null: not enabled, no ink, still 72 dp', …)
  testWidgets('at 1.5x the price moves under the name; at 2x nothing clips at 360 dp', …)
  testWidgets('the group is a radiogroup with its label; busy marks it', …)
  testWidgets('the day bar: day 4 lights four segments, one image node "Day 4 of 7"', …)
  testWidgets('the tag pill with and without an icon', …)
  testWidgets('a busy TtButton: spinner, off, named by busyLabel; not busy: as before', …)
  ```
  - Goldens (macOS locally; CI later):
    - `plan_card_{light,dark}`: yearly offer selected, monthly offer, yearly regular, monthly regular, off, skeleton;
    - `plan_card_2x_{light,dark}`;
    - `day_bar_{light,dark}` (days 1, 4, 7);
    - `buttons_busy_{light,dark}`.
- [ ] **Step 2: Run** `cd packages/taketray_ui && ../../tool/flutter test test/components/plan_card_test.dart test/components/day_bar_test.dart test/components/tag_pill_test.dart test/components/buttons_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement** the components, the metrics, the exports, and the widgetbook page (each state, with knobs for selected, offer, busy and text scale).
- [ ] **Step 4: Run** the tests, the goldens with `--update-goldens` (look at each against hub 41's cards), then `tool/check`. Expected: PASS; `ALL CHECKS PASSED` (the widgetbook coverage test lists the new components).
- [ ] **Step 5: Mutation checks:**
  - the strike text inside the semantics: `'the struck price is not in the semantics tree'` fails;
  - `busy` leaving `onPressed` live: `'a busy TtButton: … off'` fails.
- [ ] **Step 6: Docs and commit** `feat(ui): plan card, day bar, tag pill and a busy button (D-232)`.
  - **D-232:** the components and their sources.
  - `flow.md`: "Design-system pieces for the subscription".

---

### Task 8: The in-app Terms and Privacy pages

**Model:** Sonnet. **D-233** (design answer 7; Phase 11 reuses the text).

**Files:**
- Create:
  - `app/lib/features/subscription/views/legal_page.dart` (the shared layout)
  - `terms_screen.dart`, `privacy_screen.dart`
  - `app/test/features/subscription/legal_pages_test.dart`, `legal_claims_test.dart`, `legal_golden_test.dart`
- Modify: `app/lib/router/routes.dart`, `app/lib/router/app_router.dart` (`subscriptionRoutes()`), `app_en.arb`.

**Interfaces:**
- Produces:
  ```dart
  // Routes
  static const terms = '/terms';
  static const privacy = '/privacy';
  // app_router.dart: top-level, full screen on the root navigator, Back returns
  List<GoRoute> subscriptionRoutes();   // Task 9 adds Plans to it
  class TermsScreen extends StatelessWidget { const new({super.key}); }
  class PrivacyScreen extends StatelessWidget { const new({super.key}); }
  ```
- **Layout:** `TtAppBar` (back, title), then sections. Each section is a titleSmall heading (`onSurfaceVariant`) over a bodyMedium paragraph, with 16 dp gutters, in a scroll view. Read-only; no links out.
- **Strings (verbatim):**
  - `termsTitle` "Terms"
    - `termsFreeWeekTitle` "Your free week" · `termsFreeWeekBody` "TakeTray is free for 7 days from the first time you open it. You don't need a card and there's nothing to sign up for."
    - `termsPlansTitle` "Plans and prices" · `termsPlansBody` "After the free week, a monthly or yearly plan keeps tagging, sending to your editor, adding videos and new reels working. Prices are set in Google Play and shown in your currency before you pay."
    - `termsRenewTitle` "Renewal" · `termsRenewBody` "Plans renew automatically through Google Play until you cancel. A launch offer's lower price lasts for the time it states; after that the regular price applies."
    - `termsCancelTitle` "Cancel anytime" · `termsCancelBody` "Cancel in Google Play, under Payments & subscriptions. You keep everything until the end of the time you paid for."
    - `termsReadOnlyTitle` "Without a plan" · `termsReadOnlyBody` "TakeTray becomes read-only. You can still watch your clips, open your reels, keep Shooting mode on, finish editing, delete what you want, and export or import a backup."
    - `termsNothingDeletedTitle` "Nothing is deleted" · `termsNothingDeletedBody` "TakeTray never deletes or hides your reels or clips because a free week or a plan has ended."
    - `termsPaymentsTitle` "Payments" · `termsPaymentsBody` "Google Play takes the payments and handles refunds and payment problems under its own terms."
  - `privacyTitle` "Privacy"
    - `privacyPhoneTitle` "Everything stays on your phone" · `privacyPhoneBody` "Your reels, clips, shot ideas and references are kept only on this phone. TakeTray has no cloud and no servers. Nothing leaves the phone unless you share a backup file or an error log yourself."
    - `privacyAccountTitle` "No account" · `privacyAccountBody` "You don't sign up or sign in. TakeTray doesn't know who you are."
    - `privacyInternetTitle` "No internet" · `privacyInternetBody` "TakeTray has no internet permission, so it can't send anything anywhere. There are no ads and no analytics."
    - `privacyPaymentsTitle` "Payments" · `privacyPaymentsBody` "Payments are handled by Google Play under Google's privacy policy; TakeTray never sees your payment details. Google Play tells TakeTray on this phone only whether you have a plan, which one, and whether it renews."
    - `privacyPermissionsTitle` "What TakeTray asks for" · `privacyPermissionsBody` "Video access, to find the clips you shoot. Notifications, for your reminders. Starting after a restart, so reminders still come. Google Play billing, to buy a plan."

- [ ] **Step 1: Write the failing tests:**
  - `legal_pages_test.dart`:
    ```dart
    testWidgets('Terms shows its seven sections in order; Back returns', …)
    testWidgets('Privacy shows its five sections; the payments sentence is verbatim', …)
    testWidgets('at 2x every section is reachable by scrolling and nothing clips at 360 dp', …)
    ```
  - `legal_claims_test.dart` pins each claim to the code that makes it true, reading the repository's files:
    ```dart
    test('"No internet": the main manifest removes INTERNET and the release check forbids it', …)
    test('"Everything stays on your phone": allowBackup is false and no backup domain is included', …)  // D-64
    test('"What TakeTray asks for": the four named permissions are the release allow-list, minus the AndroidX receiver one', …)
    test('"No account", "no analytics": pubspec dependencies are exactly the allowed list (no auth, analytics or ads package)', …)
    test('"7 days": freeWeekLength is 7 days', …)
    test('"never sees your payment details": no Pigeon billing message carries a token, order, signature, JSON or account', …)
    test('"Prices are set in Google Play": no currency symbol or price literal in lib/ or app_en.arb', …)
    ```
  - Goldens: `legal_terms_{light,dark}`, `legal_privacy_{light,dark}`, `legal_terms_2x_light`.
- [ ] **Step 2: Run** `cd app && ../tool/flutter test test/features/subscription/legal_pages_test.dart test/features/subscription/legal_claims_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement** the routes, the shared page, the two screens and the strings; then `gen-l10n`.
- [ ] **Step 4: Run** the tests, the goldens with `--update-goldens` (look at each), then `tool/check`. Expected: PASS; `ALL CHECKS PASSED`.
- [ ] **Step 5: Mutation checks:**
  - add `android.permission.INTERNET` without `tools:node` to the main manifest: `'"No internet" …'` fails;
  - add `"₹129"` to an arb string: `'"Prices are set in Google Play" …'` fails.

  Revert both.
- [ ] **Step 6: Docs and commit** `feat(subscription): in-app Terms and Privacy, each claim pinned to the code (D-233)`.
  - **D-233:** the text, which test pins which claim, and that Phase 11 reuses the text.
  - `flow.md`: the subscription section, "Terms and Privacy".

---

### Task 9: Plans, buying and restoring (screens 41 and 45)

**Model:** Opus. **D-234** (R15-8 to R15-11, R15-21, R15-22).

**Files:**
- Create:
  - `app/lib/domain/rules/plan_prices.dart`
  - `app/lib/features/subscription/view_models/plans_controller.dart`
  - `app/lib/features/subscription/views/plans_screen.dart`, `subscribed_dialog.dart`, `restore_purchase.dart`
  - tests `app/test/domain/rules/plan_prices_test.dart`, `app/test/features/subscription/{plans_screen_test,restore_purchase_test,plans_golden_test}.dart`
- Modify: `routes.dart`, `app_router.dart` (Plans in `subscriptionRoutes()`), `app_en.arb`, `tt_metrics.dart`.

**Interfaces:**
- Consumes: Task 5 (`billingBridgeProvider`, `entitlementControllerProvider`), Task 7 (the components), Task 8 (`Routes.terms`, `Routes.privacy`).
- Produces:
  ```dart
  // plan_prices.dart
  @immutable class Money { const Money(this.micros, this.currency); final int micros; final String currency; }
  /// What one card shows, from Play (R15-9).
  @immutable class PlanPrice {
    final PlanProduct product;
    final String? offerId;     // 'launch' when the offer is used, else null (the base plan)
    final Money price;         // what is paid now
    final Money? regular;      // the base price, only with the offer
    final int offerCycles;     // the offer's cycles (12 for monthly, 1 for yearly); 0 without
  }
  /// One PlanPrice for each product Play returned with a usable base plan.
  Map<PlanProduct, PlanPrice> planPricesOf(List<PlayProduct> products);
  /// R15-8: whole amounts with no decimals.
  String formatMoney(Money money, String locale);
  /// The yearly price ÷ 12, rounded to a whole unit ("About ₹75 a month").
  Money perMonth(Money yearly);

  // routes.dart
  static const plans = '/plans';
  static const plansFromParameter = 'from';
  static String plansFrom(PlansFrom from);

  // plans_controller.dart
  enum PlansPhase { loading, ready, error, buying }
  @immutable class PlansState { final PlansPhase phase; final Map<PlanProduct, PlanPrice> prices;
    final PlanProduct pick; final bool buyFailed; }
  @riverpod class PlansController extends _$PlansController {
    PlansState build();                 // loads prices; pick yearly
    void pick(PlanProduct product);     // only when ready
    Future<void> retry();
    /// One buy at a time; returns what the screen shows next.
    Future<BuyOutcome> subscribe();
  }
  sealed class BuyOutcome {}   // Subscribed(product, price, nextPaymentOn), Cancelled, Failed, Pending, AlreadyActive

  /// The FutureProvider the free-week sheet and banner also read (Task 12).
  @riverpod Future<Map<PlanProduct, PlanPrice>> planPrices(Ref ref);

  // restore_purchase.dart
  /// Restore purchase: "Checking Google Play…", then the snack or the dialog.
  /// Once at a time however fast the taps.
  Future<void> restorePurchase(BuildContext context, WidgetRef ref);

  class PlansScreen extends ConsumerWidget { const new({required this.from, super.key}); final PlansFrom from; }
  Future<void> showSubscribedDialog(BuildContext context, Subscribed outcome);
  ```
- **Screen (hub 41; `subs.js` `RH.routes.plans`):**
  - **Order:**
    1. Close (✕) at the top left;
    2. the title and line;
    3. the error, buy-failed or pending banner;
    4. "Choose a plan" with the tag;
    5. `TtPlanGroup` with yearly, then monthly;
    6. "Your subscription includes" with four lines, then the "Always free" note;
    7. Restore purchase · Terms · Privacy;
    8. the sticky bottom bar (`.pl-foot`: a top hairline at `onSurface` 9 %, padding 12 / 16 / 16, gap 6).
  - The cards are above the fold at 360 × 800 (a test).
  - **The bar:** the "Cancel anytime" line, Subscribe (`TtButton` large filled, `busy` while buying), the full terms line, and Continue read-only only when `entitlement.weekOver`. From text 1.5× the bar scrolls with the page.
  - **Title by state:**
    - `lapsed` → `plansTitleLapsed`;
    - `weekOver` → `plansTitleEnded`;
    - otherwise `plansTitleTrial` with `plansLineTrial`, where `{date}` is `DateFormat('EEE d MMM')` of `freeWeek.endsAt` in local time.
  - **Phases:**
    - loading: skeleton cards, `Subscribe` off;
    - error: the warning banner with **Try again**, plans off;
    - buying: "Opening Google Play…" with the spinner;
    - pending (from the entitlement): the callout, Subscribe off.
  - **What `subscribe()` returns:**
    - `ok` with a purchased one → `Subscribed`;
    - `ok` with only a pending one → `Pending`;
    - `userCancelled` → `Cancelled`;
    - `alreadyOwned` → `AlreadyActive`;
    - `error`, `unavailable` or `busy` → `Failed`.
  - **After Subscribe:**
    - `Subscribed` → `apply(answer)`, then the dialog. **Done** pops the dialog and Plans: back where the person was, now unlocked.
    - `Cancelled` → nothing shown.
    - `Failed` → the "Couldn't finish" banner.
    - `Pending` → `apply`, and the callout shows.
    - `AlreadyActive` → `check()`. With a plan, Plans closes with the snack "Your subscription is active"; else the "Couldn't finish" banner (R15-22).
  - **The dialog** (`showTtDialog`, `check_circle`): `subscribedBody` with the plan name, the terms of the bought price, and the date `DateFormat('d MMM y')` of `purchasedAt` + the first period (R15-21); then `subscribedThanks` and **Done**.
  - **Close and Back:**
    - pop when something is under Plans, else `go(Routes.reels)`;
    - while buying, they still close Plans; the buy's late answer still goes to `apply` (the controller is not tied to the screen: `subscribe()` hands the answer to the keep-alive entitlement controller before it returns).
  - **Restore:**
    - one at a time; snack "Checking Google Play…", then `check()`;
    - active or cancelled → snack "Your subscription is active";
    - pending → snack `restorePending`;
    - unreachable → snack `restoreFailed`;
    - none → the dialog `restoreNoneTitle` with **OK**.
  - **Logs:** `from`, the phase, the pick and the outcome; never a price.
- **Strings (verbatim; `{price}`, `{regular}`, `{perMonth}` are `formatMoney` outputs):**
  - **Titles and lines:**
    - `plansTitleTrial` "Keep sorting after your free week" · `plansLineTrial` "Free until {date}. If you subscribe now, your plan starts today."
    - `plansTitleEnded` "Your free week has ended" · `plansTitleLapsed` "Your plan has ended" · `plansLineEnded` "Your reels and clips are safe. Subscribe to keep tagging new clips and sending reels to your editor."
  - **Labels:** `plansClose` "Close" · `plansChoose` "Choose a plan" · `plansLaunchOffer` "Launch offer" · `plansBestValue` "Best value" · `plansYearly` "Yearly" · `plansMonthly` "Monthly"
  - **Periods:** `plansPerFirstYear` "first year" · `plansPerMonth` "a month" · `plansPerYear` "a year"
  - **Sub-lines:**
    - `plansSubYearlyOffer` "About {perMonth} a month in your first year. Then {regular} a year."
    - `plansSubMonthlyOffer` "{months, plural, =1{For your first month.} other{For your first {months} months.}} Then {regular} a month."
    - `plansSubYearly` "About {perMonth} a month, billed once a year" · `plansSubMonthly` "Billed every month"
  - **Card labels:**
    - `plansCardLabelOffer` "{name}{best, select, yes{, best value} other{}}, launch offer {price} {per}, regular price {regular}. {sub}"
    - `plansCardLabel` "{name}{best, select, yes{, best value} other{}}, {price} {per}. {sub}"
  - **Includes:** `plansIncludes` "Your subscription includes" · `plansIncludeTag` "Tag clips into reels, one at a time or a whole scene" · `plansIncludeSend` "Send reels to CapCut, Instagram Edits and VN" · `plansIncludeAdd` "Add friends' videos and earlier days" · `plansIncludeReels` "Plan new reels with shot ideas and references" · `plansAlwaysFree` "Always free: watching your clips, your reels, Shooting mode and backups."
  - **Links:** `plansRestore` "Restore purchase" · `plansTerms` "Terms" · `plansPrivacy` "Privacy"
  - **The bar:**
    - `plansCancelLead` "Cancel anytime" · `plansCancelRest` "in Google Play. You keep everything until the end of the time you paid for."
    - `plansSubscribe` "Subscribe" · `plansSubscribeFor` "Subscribe for {cta}"
    - CTAs: `plansCtaYearlyOffer` "{price} for the first year" · `plansCtaMonth` "{price} a month" · `plansCtaYear` "{price} a year"
    - Terms: `plansTermsYearlyOffer` "{price} for your first year, then {regular} a year" · `plansTermsMonthlyOffer` "{price} a month for your first {months} months, then {regular} a month" · `plansTermsYear` "{price} a year" · `plansTermsMonth` "{price} a month"
    - Fine print: `plansFineOffer` "Launch offer: {terms}. Renews automatically through Google Play." · `plansFine` "{terms}. Renews automatically through Google Play."
    - `plansContinueReadOnly` "Continue read-only" · `plansOpeningPlay` "Opening Google Play…" · `plansOpeningPlayLabel` "Opening Google Play"
  - **Banners and callout:**
    - `plansErrorTitle` "Couldn't reach Google Play" · `plansErrorBody` "Check your connection and try again." · `plansTryAgain` "Try again"
    - `plansBuyFailedTitle` "Couldn't finish the purchase" · `plansBuyFailedBody` "You weren't charged. Try again."
    - `plansPendingTitle` "Payment pending" · `plansPendingBody` "Google Play is confirming your payment. TakeTray unlocks as soon as it's done; you don't need to keep this screen open."
  - **The dialog:** `subscribedTitle` "You're subscribed" · `subscribedBody` "{plan} plan: {terms}. Next payment on {date}. You can cancel anytime in Google Play." · `subscribedThanks` "Thanks for supporting TakeTray." · `subscribedDone` "Done"
  - **Restore:**
    - `restoreChecking` "Checking Google Play…" · `restoreActive` "Your subscription is active" · `restorePending` "Google Play is still confirming your payment" · `restoreFailed` "Couldn't reach Google Play. Try again."
    - `restoreNoneTitle` "No subscription found" · `restoreNoneBody` "There's no TakeTray subscription on the Google account signed in to Play. If you subscribed with another account, switch to it in the Play Store, then try again." · `restoreOk` "OK"

- [ ] **Step 1: Write the failing tests:**
  - `plan_prices_test.dart`:
    ```dart
    test('the design products: yearly launch ₹899 over ₹1,199, 1 cycle; monthly ₹129 over ₹149, 12 cycles', …)
    test('no launch offer: the base plan, no regular', …)
    test('an offer named otherwise, three phases, a discount above the base, or yearly with 2 cycles: ignored, base used', …)
    test('a product with no base plan, or a period other than its product's: dropped', …)
    test('formatMoney: 899000000 INR "₹899"; 129500000 INR "₹129.50"; USD 4990000 "$4.99"', …)
    test('perMonth: ₹899 is ₹75, ₹1,199 is ₹100', …)
    ```
  - `plans_screen_test.dart`, over `FakeBillingBridge` (VmHarness + `pumpScreen`):
    ```dart
    testApp('during the free week: the trial title and Free until Fri 16 Oct; yearly picked; the offer tag', …)
    testApp('the cards are above the fold at 360 x 800', …)
    testApp('yearly offer card: ₹1,199 struck, ₹899, first year, About ₹75 … ; its full label', …)
    testApp('Subscribe for ₹899 for the first year; Launch offer: ₹899 for your first year, then ₹1,199 a year. …', …)
    testApp('monthly picked: Subscribe for ₹129 a month; its 12-month terms', …)
    testApp('no offers (returning): regular prices, no strike, no tag, fine print without "Launch offer:"', …)
    testApp('offer on yearly only: yearly crossed out, monthly regular, tag shown', …)   // Review Focus 4
    testApp('loading: skeletons, Subscribe off; error: the banner, Try again reloads', …)
    testApp('Subscribe: Opening Google Play…, then You're subscribed with Next payment on 12 Oct 2027; Done returns, unlocked', …)
    testApp('cancelled in Play: back to Plans, no message', …)
    testApp('failed: Couldn't finish the purchase / You weren't charged', …)
    testApp('pending: the callout, Subscribe off, the entitlement pending', …)
    testApp('already owned: checks Play; active closes with the snack', …)
    testApp('Subscribe twice fast: one buy', …)                                     // Review Focus 5
    testApp('Back during Opening Google Play: Plans closes, the late purchase still unlocks', …)  // Review Focus 5
    testApp('after the week: Your free week has ended, Continue read-only pops; lapsed: Your plan has ended', …)
    testApp('pending after the week: the ended title, the callout, Subscribe off, Continue read-only shown', …)
    testApp('at 1.5x the bar scrolls with the page; at 2x nothing clips', …)
    testApp('Terms and Privacy open their pages; Close with nothing under goes to Reels', …)
    ```
  - `restore_purchase_test.dart`:
    ```dart
    testApp('active: Checking Google Play…, then Your subscription is active', …)
    testApp('none: the No subscription found dialog, OK closes', …)
    testApp('pending: the pending snack; unreachable: the failed snack', …)
    testApp('Restore twice fast: one query', …)                                     // Review Focus 5
    ```
  - Goldens (R15-16), each `_light` and `_dark` at 360 × 800:
    - 41: `plans_trial`, `plans_monthly`, `plans_no_offer`, `plans_ended`, `plans_loading`, `plans_error`, `plans_buying`, `plans_pending`; `plans_2x` and `plans_ended_2x` at 2×;
    - 45: `buy_done`, `buy_failed`, `restore_none`, `restore_active` (the snack over Plans); `buy_done_2x` at 2×.
- [ ] **Step 2: Run** `cd app && ../tool/flutter test test/domain/rules/plan_prices_test.dart test/features/subscription`. Expected: FAIL.
- [ ] **Step 3: Implement:**
  - the rule;
  - the controller and the providers;
  - the route (top-level, full screen, `from` parsed with an unknown value as `settings`);
  - the screen, the dialog and the restore;
  - the strings and the metrics (`.pl-hero` gap 6 and padding 0 / 16 / 4; `.pl-sec` 12 / 16 / 4, gap 10; `.pl-incl` gap 10, icon 20; `.pl-free` padding 10 / 12, radius 12; `.pl-foot`; `.pl-cancel` icon 18, gap 8).

  Then `build_runner`, `gen-l10n`.
- [ ] **Step 4: Run** the tests, the goldens with `--update-goldens` (look at each against hub 41 and 45), then `tool/check`. Expected: PASS; `ALL CHECKS PASSED`.
- [ ] **Step 5: Mutation checks:**
  - the tag only when both products have offers: `'offer on yearly only …'` fails;
  - no in-flight guard on Subscribe: `'Subscribe twice fast …'` fails;
  - the answer applied by the screen instead of the controller: `'Back during Opening Google Play …'` fails;
  - `formatMoney` always with 2 decimals: `'formatMoney: … "₹899"'` fails;
  - Continue read-only during the week: `'during the free week …'` fails, via the absent-button check.
- [ ] **Step 6: Docs and commit** `feat(subscription): Plans, buying and restoring (D-234)`.
  - **D-234:** the screen and states, R15-8 to R15-11, R15-21 and R15-22, the outcomes, and "the success dialog's terms are the offer passed to Play".
  - `flow.md` subscription section, "Plans" and "Buying and restoring".

---

### Task 10: The read-only gate and the locked sheet (screen 43, its sheet)

**Model:** Opus. **D-235** (R15-13, R15-14, R15-20).

**Files:**
- Create:
  - `app/lib/features/subscription/views/require_plan.dart`, `locked_sheet.dart`
  - tests `app/test/features/subscription/{require_plan_test,locked_sheet_golden_test,read_only_allows_test}.dart`, `app/test/features/subscription/gated_entry_points_test.dart`
- Modify:
  - `features/tagging/views/to_tag_screen.dart` (`_openPlayer`, `_tag`, `_skipChosen`, `_skipAll`, `_openAddVideos`, the menu's Add earlier videos)
  - `features/tagging/views/tag_player_screen.dart` (`_act`, `_newReel`)
  - `features/reels/views/reels_screen.dart` (both New reel buttons)
  - `features/reels/views/reel_detail_screen.dart` (`_openEditorSheet`, `_openAdd`, `_openAddVideos`, `_openAddPhotos`)
  - `features/reels/views/reel_choosing_dock.dart` (its Edit)
  - `features/reels/views/reel_picker_sheet.dart` (the New reel row)
  - `features/shooting_mode/views/shooting_mode_section.dart` (Add earlier videos)
  - `app_en.arb`, `tt_metrics.dart`

**Interfaces:**
- Consumes: Task 5 (`entitlementControllerProvider`, `practiceModeProvider` stays false outside practice), Task 9 (`Routes.plansFrom`).
- Produces:
  ```dart
  enum LockContext { tag, send, add, addPhotos, reel }
  /// True when the entitlement unlocks; otherwise opens the locked sheet once
  /// (a second call while it is open returns false and opens nothing) and
  /// returns false. See plans pushes Plans (from: locked) after the sheet closes.
  Future<bool> requirePlan(BuildContext context, LockContext lock);
  Future<void> showLockedSheet(BuildContext context, {required LockContext lock, required Entitlement entitlement, required int waiting});
  ```
- **Rules:**
  - **The check:**
    - `requirePlan` awaits `ref.read(entitlementControllerProvider.future)` through `ProviderScope.containerOf(context)`;
    - an error reading it unlocks (logged): a broken read must never lock a payer;
    - it reads only `entitlement.unlocks`.
  - **Every entry point calls `requirePlan` first** and does nothing else when it answers false. They are: Start tagging; a tile tap into the player; Tag scene and choosing's Tag; choosing's Skip and Skip all; Add videos (To tag and the reel page); Add earlier videos (To tag's menu and the Shooting mode card); Add photos (`addPhotos`); Edit video (reel page and the choosing dock); Add more clips and Copy to VN folder; New reel (Reels' two buttons, the tag player, the picker's row); and inside the player, every tag, Same and Skip.
  - **The sheet** (hub 43; `RH.sheets.locked`): `showTtSheet`.
    - The lock icon in a 44 dp `secondaryContainer` circle; the title is the dialog's label.
    - The body is two sentences for `tag` (the waiting count from `pendingClipsProvider`, then the reason), one for the others.
    - The safe note (`.pl-free`), then **See plans** (filled, large, block) and **Not now** (text, block).
    - **`pending` and locked:** the "Payment pending" title and body and **OK** only.
  - **Still works while locked**, each a test:
    - Shooting mode on and off (and it keeps collecting);
    - To tag as a list;
    - watching a clip;
    - references;
    - a status change;
    - Done editing;
    - deleting a reel and a clip;
    - Settings;
    - export and import;
    - Skipped's Restore;
    - editing a reel's details;
    - moving a clip to another reel.
  - **Practice (R15-14):** inside a practice run nothing is gated. The whole guide runs with the real entitlement `ended`.
- **Strings (verbatim):**
  - **Titles:** `lockedTitleTag` "Subscribe to tag clips" · `lockedTitleSend` "Subscribe to send reels" · `lockedTitleAdd` "Subscribe to add videos" · `lockedTitleAddPhotos` "Subscribe to add videos and photos" · `lockedTitleReel` "Subscribe to plan new reels"
  - **The waiting line:** `lockedWaiting` "{count, plural, =1{1 clip is waiting in To tag.} other{{count} clips are waiting in To tag.}}"
  - **Reasons:**
    - `lockedWhyTag` "{why, select, lapsed{Your plan has ended} other{Your free week has ended}}, so tagging needs a plan."
    - `lockedWhySend` "{why, select, lapsed{Your plan has ended} other{Your free week has ended}}, so sending clips to CapCut, Instagram Edits or VN needs a plan."
    - `lockedWhyAdd` "{why, select, lapsed{Your plan has ended} other{Your free week has ended}}, so adding friends' videos and earlier days needs a plan."
    - `lockedWhyAddPhotos` "{why, select, lapsed{Your plan has ended} other{Your free week has ended}}, so adding videos and photos needs a plan."
    - `lockedWhyReel` "{why, select, lapsed{Your plan has ended} other{Your free week has ended}}, so new reels need a plan."
  - **The rest:** `lockedSafe` "Your reels and clips are safe. You can still watch them, keep Shooting mode on and export a backup." · `lockedSeePlans` "See plans" · `lockedNotNow` "Not now"
  - **Pending:** `lockedPendingTitle` "Payment pending" · `lockedPendingBody` "Google Play is still confirming your payment. This unlocks as soon as it's done." · `lockedOk` "OK"
- **Metrics:** `.pl-lock` 44 dp, its icon 24 and bottom margin 8; `.pl-sheet-acts` gap 4 and top margin 8.

- [ ] **Step 1: Write the failing tests:**
  - `require_plan_test.dart`:
    ```dart
    testApp('unlocked: true, no sheet', …)
    testApp('ended: the sheet for each context with its title and reason; Not now returns false', …)
    testApp('lapsed: Your plan has ended, so …', …)
    testApp('tag: "3 clips are waiting in To tag." first; none waiting: the reason only', …)
    testApp('addPhotos: Subscribe to add videos and photos', …)
    testApp('See plans: the sheet closes and Plans opens from locked', …)
    testApp('pending after the week: the Payment pending sheet with OK only', …)   // Review Focus 2
    testApp('a locked action tapped twice: one sheet', …)                          // Review Focus 5
    testApp('the entitlement read throws: unlocked, logged by type', …)
    ```
  - `gated_entry_points_test.dart`: one test per entry point, each with the entitlement `ended`, asserting the sheet's context **and** that the action did not happen (no route pushed, no database change, no bridge call):
    ```dart
    testApp('Start tagging: tag sheet, no player', …)
    testApp('a tile tap: tag sheet, no player', …)
    testApp('Tag scene: tag sheet, no picker', …)
    testApp('choosing › Tag and Skip: tag sheet, nothing skipped', …)
    testApp('Skip all: tag sheet, no dialog', …)
    testApp('Add videos from To tag and from a reel: add sheet, no route', …)
    testApp('Add earlier videos from the menu and the Shooting card: add sheet', …)
    testApp('Add photos: addPhotos sheet, no picker call', …)
    testApp('Edit video on the reel page and the choosing dock: send sheet, no editor sheet', …)
    testApp('Add more clips and Copy to VN folder: send sheet', …)
    testApp('New reel on Reels (empty and with reels): reel sheet, no form', …)
    testApp('the picker's New reel row: reel sheet, the picker stays', …)
    testApp('the week ends inside the tag player: the next chip tap opens the locked sheet and tags nothing', …)  // Review Focus 3
    testApp('New reel in the tag player after the end: reel sheet', …)
    ```
  - `read_only_allows_test.dart`, with the entitlement `ended`: one test per "still works" line above, each doing the action and seeing its result with no sheet. That includes `'Shooting mode keeps collecting: a scan adds the new clip to To tag'` and `'Done editing removes the VN copies'`.
  - `practice_guide_test.dart` (unit): `'the whole guide runs with the real entitlement ended'`.
  - Goldens (hub 43), `_light` and `_dark`:
    - `locked_tag`, `locked_send`, `locked_reel`, `locked_add`, `locked_add_photos`, `locked_pending`;
    - `locked_tag_2x` at 2×.
- [ ] **Step 2: Run** `cd app && ../tool/flutter test test/features/subscription test/features/practice_guide`. Expected: FAIL.
- [ ] **Step 3: Implement** the gate and the sheet, then put the call into each entry point. Each is one line before the action, inside its existing `OpenOnce` or `_busy` guard. Then the practice rules, the strings and the metrics.
- [ ] **Step 4: Run** the tests, the goldens with `--update-goldens` (look at each against hub 43), then `tool/check`. Expected: PASS; `ALL CHECKS PASSED`, and every older test still green.
- [ ] **Step 5: Mutation checks** (each one gate call removed is killed by its own test):
  - the `_tag` gate: `'Tag scene …'` and `'choosing › Tag …'` fail;
  - the `_act` gate: `'the week ends inside the tag player …'` fails;
  - the picker row's gate: `'the picker's New reel row …'` fails;
  - `requirePlan` reading `state == trial` instead of `unlocks`: `'… a payer'` (Task 5) and `'unlocked: true'` fail;
  - the practice override dropped: `'the whole guide runs with the real entitlement ended'` fails.
- [ ] **Step 6: Docs and commit** `feat(subscription): read-only after the free week, one gate and one locked sheet (D-235)`.
  - **D-235:** the gate, every entry point, R15-13, R15-14, R15-20, and what still works.
  - `flow.md`: the subscription section, "Read-only"; one line in each gated screen's section ("asks `requirePlan(…)` first").
  - `later.md` Phase 15: the share screen's New reel (R15-13), for the owner.

---
### Task 11: Settings › Subscription (screen 44)

**Model:** Sonnet. **D-236** (amends D-148's Settings groups; R15-23).

**Files:**
- Create:
  - `app/lib/features/settings/views/settings_rows/subscription_group.dart`
  - `app/lib/features/subscription/views/subscription_screen.dart`
  - tests `app/test/features/subscription/{subscription_screen_test,subscription_golden_test}.dart`
- Modify:
  - `settings_screen.dart` (the group first, hidden in practice)
  - `routes.dart` (`subscription = '/settings/subscription'`), `app_router.dart` (a Settings child on the root navigator, as `backup`)
  - `app_en.arb`
  - `app/test/features/settings/settings_screen_test.dart`

**Interfaces:**
- Consumes: Task 5 (the entitlement), Task 7 (`TtDayBar`), Task 8 (Terms and Privacy), Task 9 (`restorePurchase`, `Routes.plansFrom`), and `linksBridgeProvider.openLink`.
- Produces:
  ```dart
  class SubscriptionGroup extends ConsumerWidget { const new({super.key}); }
  class SubscriptionScreen extends ConsumerWidget { const new({super.key}); }
  /// R15-23: Play's subscriptions page, for [product] when given.
  Uri playSubscriptionsLink({PlanProduct? product});
  ```
- **The row** (`subs.js` `RH.routes.settings`):
  - icon `lock` when locked, else `workspace_premium`;
  - title "Free week and plans", or "TakeTray subscription" with `active` or `cancelled`;
  - the subtitle by state;
  - a tap opens `Routes.subscription` once (`OpenOnce`);
  - days left follow `localDayProvider`.
- **The page** (`RH.routes.subscription`):
  - one card (`.pl-card`: margin 4 / 16 / 12, padding 16, radius 16, `surfaceContainer`, gap 8; its icon `primary`) for the state:
    - **trial:** "Free week", the line, the day bar, the note, **See plans**;
    - **ended:** "Read-only", the end date, the note, **See plans**;
    - **active:** "{Plan} plan", "Renews automatically · cancel anytime", the note, **Manage in Google Play** (outlined, `open_in_new`);
    - **cancelled:** the won't-renew title and line, **Keep my plan** (filled, opens Play);
    - **lapsed:** the title and line, **See plans** and **Fix in Google Play**;
    - **pending:** the title and line, no button.
  - Then the Purchases group:
    - Restore purchase;
    - Google Play subscriptions (only without a plan: not `active`, `cancelled` or `lapsed`);
    - Terms; Privacy;
    - the note.
  - See plans opens `Routes.plansFrom(PlansFrom.settings)`. Manage, Keep my plan and Fix open `playSubscriptionsLink(product: entitlement.product)`. Google Play subscriptions opens it with no product. A false from `openLink` shows the snack `subscriptionPlayFailed`.
- **Strings (verbatim):**
  - **Group and row:** `settingsGroupSubscription` "Subscription" · `subscriptionRowFree` "Free week and plans" · `subscriptionRowPlan` "TakeTray subscription"
  - **Row subtitles:** `subscriptionSubTrial` "Free week · {left}" · `subscriptionSubEnded` "Read-only · free week ended" · `subscriptionSubActive` "{plan} · renews automatically" · `subscriptionSubCancelled` "{plan} · won't renew" · `subscriptionSubLapsed` "Read-only · plan ended" · `subscriptionSubPending` "Payment pending"
  - **Days left:**
    - `freeWeekLeftLower` "{count, plural, =0{ends today} =1{ends tomorrow} other{{count} days left}}"
    - `freeWeekLeftUpper` "{count, plural, =0{Ends today} =1{Ends tomorrow} other{{count} days left}}"
    - `freeWeekDayBarLabel` "Day {day} of 7"
  - **The page:** `subscriptionTitle` "Subscription"
    - trial: `subscriptionFreeWeek` "Free week" · `subscriptionFreeWeekLine` "{left} · free until {date}" · `subscriptionFreeWeekNote` "No card needed. Choose a plan any time before it ends to keep tagging." · `subscriptionSeePlans` "See plans"
    - ended: `subscriptionReadOnly` "Read-only" · `subscriptionEndedLine` "Your free week ended on {date}." · `subscriptionEndedNote` "You can still watch your clips, open your reels and export a backup. Subscribe to keep tagging and sending reels."
    - active: `subscriptionPlanTitle` "{plan} plan" · `subscriptionRenews` "Renews automatically · cancel anytime" · `subscriptionRenewsNote` "Google Play shows your price and the next payment date." · `subscriptionManage` "Manage in Google Play"
    - cancelled: `subscriptionWontRenewTitle` "{plan} plan · won't renew" · `subscriptionWontRenewLine` "You cancelled. Everything keeps working until the end of the time you paid for; Google Play shows the date." · `subscriptionKeepPlan` "Keep my plan"
    - lapsed: `subscriptionLapsedTitle` "Your plan has ended" · `subscriptionLapsedLine` "TakeTray is read-only. If a payment failed, fixing it in Google Play brings your plan back." · `subscriptionFix` "Fix in Google Play"
    - pending: `subscriptionPendingTitle` "Payment pending" · `subscriptionPendingLine` "Google Play is confirming your payment for the {plan, select, yearly{yearly} other{monthly}} plan. TakeTray unlocks as soon as it's done."
  - **Purchases:** `subscriptionPurchases` "Purchases" · `subscriptionRestoreSub` "Already subscribed on this Google account?" · `subscriptionPlayRow` "Google Play subscriptions" · `subscriptionPlayRowSub` "Payments, plans and cancelling" · `subscriptionNote` "Cancel any time in Google Play. You keep everything until the end of the time you paid for, and your reels and clips are never deleted." · `subscriptionPlayFailed` "Couldn't open Google Play"
  - Plan names reuse `plansYearly` and `plansMonthly`; Terms and Privacy reuse `plansTerms` and `plansPrivacy`.

- [ ] **Step 1: Write the failing tests:**
  ```dart
  testApp('Settings starts with the Subscription group; the other groups follow in their order', …)
  testApp('the row during the week: Free week and plans · 4 days left; the next local day: 3', …)
  testApp('the row with yearly: TakeTray subscription · Yearly · renews automatically', …)
  testApp('the row for ended, cancelled, lapsed and pending', …)
  testApp('the page per state shows its card and buttons, and nothing else', …)      // six states
  testApp('Manage in Google Play opens …subscriptions?sku=taketray_yearly&package=app.taketray', …)
  testApp('Google Play subscriptions opens the page without sku, and is absent with a plan', …)
  testApp('openLink false: Couldn't open Google Play', …)
  testApp('Restore from the page: as Task 9', …)
  testApp('Terms and Privacy rows open their pages', …)
  testApp('inside a practice run there is no Subscription group', …)
  testApp('at 2x the card's buttons wrap and nothing clips', …)
  ```
  - Goldens (hub 44, and 42's Settings row), each `_light` and `_dark`:
    - `sub_trial`, `sub_yearly`, `sub_monthly`, `sub_cancelled`, `sub_lapsed`, `sub_ended`, `sub_pending`;
    - `settings_sub_row_trial`, `settings_sub_row_yearly`;
    - `sub_restored` (the snack);
    - `sub_yearly_2x` at 2×.
- [ ] **Step 2: Run** `cd app && ../tool/flutter test test/features/subscription/subscription_screen_test.dart test/features/settings`. Expected: FAIL.
- [ ] **Step 3: Implement** the route, the group, the page and the strings.
- [ ] **Step 4: Run** the tests, the goldens with `--update-goldens` (look at each against hub 44), then `tool/check`. Expected: PASS; `ALL CHECKS PASSED`.
- [ ] **Step 5: Mutation checks:**
  - `package=app.taketray.dev` (the build's own id): the link test fails;
  - the Play row shown with a plan: `'… absent with a plan'` fails.
- [ ] **Step 6: Docs and commit** `feat(subscription): Settings › Subscription (D-236)`.
  - **D-236:** the row, the page per state, R15-23.
  - D-148: "Amended by D-236".
  - `flow.md`: the subscription section, "Settings"; "Notifications help, with the interim Settings rows" names the Subscription group as Settings' first.

---

### Task 12: The free-week moments and the read-only banners (screens 42 and 43)

**Model:** Sonnet. **D-237** (R15-7, R15-11, R15-14, R15-19).

**Files:**
- Create:
  - `app/lib/features/subscription/view_models/free_week_moments.dart`
  - `app/lib/features/subscription/views/free_week_sheet.dart`, `subscription_moments_host.dart`, `plan_banners.dart`
  - tests `app/test/features/subscription/{free_week_moments_test,plan_banners_test,moments_golden_test}.dart`
- Modify:
  - `app/lib/app.dart` (the host in the builder, beside `LaunchActionsListener`)
  - `features/reels/views/reels_screen.dart` (the banners at the top of the list)
  - `features/tagging/views/to_tag_screen.dart` (its banner)
  - `features/tagging/views/tag_player_screen.dart` (`sessionEnded` in `dispose`)
  - `app/test/support/vm_harness.dart` (`appOverrides`: the moments count as done)
  - `app_en.arb`

**Interfaces:**
- Consumes: Task 3 (the flags), Task 5 (the entitlement and `pendingCompleted`), Task 7 (`TtDayBar`), Task 9 (`planPricesProvider`, `Routes.plansFrom`, `restoreActive`).
- Produces:
  ```dart
  @immutable class MomentFlags { final bool sheetShown; final bool plansAtEndShown; }
  @Riverpod(keepAlive: true)
  class FreeWeekMoments extends _$FreeWeekMoments {
    @override Future<MomentFlags> build();
    /// The tag player closed after [tagged] clips were tagged in its session
    /// (Close, Back, See your reels or the done screen). Nothing in practice.
    void sessionEnded(int tagged);
    /// A session with ≥ 1 tagged ended, the sheet was never shown, and the state is trial.
    bool get sheetDue;
    Future<void> markSheetShown();
    Future<void> markPlansAtEndShown();
  }
  /// Above the router: shows the sheet when due, opens Plans once at the end,
  /// and turns a completed pending payment into the snack.
  class SubscriptionMomentsHost extends ConsumerStatefulWidget { const new({required this.child, super.key}); }
  Future<void> showFreeWeekSheet(BuildContext context);
  /// The Reels banners: "ends tomorrow / today" (attention, a button), or read-only (info, a region).
  class ReelsPlanBanner extends ConsumerWidget { const new({super.key}); }
  /// To tag's banner: read-only with clips waiting.
  class ToTagPlanBanner extends ConsumerWidget { const new({super.key}); }
  // test/support: FixedMoments(sheetShown: true, plansAtEndShown: true) in VmHarness.appOverrides
  ```
- **Rules:**
  - **The sheet** (hub 42; `RH.sheets.trialOffer`):
    - It is shown by the host when `sheetDue`, the router's location is a tab root (`/reels` or `/to-tag`), no popup is open, onboarding is done and no practice run is on. It waits otherwise.
    - The flag is marked when the sheet closes, by any way. A kill while it is open shows it after the next session that tags.
    - Layout: the title; the body with `{date}` (`EEE d MMM` of `endsAt`); `TtDayBar`; "Day n of 7 · …"; four lines (`.pl-incl.small`: notifications, sell, check_circle, shield); **Got it** (filled, large, block) and **See plans** (text, block, opens Plans from `offer`).
    - The price line uses `planPricesProvider`: Monthly's offer price, else its regular one; while loading or on error, the "unknown" string.
  - **Plans once (R15-19):** at the first frame after onboarding is known done, and on every resume:
    - if the state is `ended`, `plansAtEndShown` is false, no practice run is on, and the location is not `/plans`;
    - then mark the flag, and `push(Routes.plansFrom(PlansFrom.ended))`.
  - **`pendingCompleted`** → the root messenger snack `restoreActive`, and Plans pops if it is on top (R15-11).
  - **Reels:**
    - the trial and `freeWeek.endsSoon(now)` → an attention `TtBanner` (`hourglass_top`, the title by `daysLeft`, the body with the monthly price) whose tap opens Plans from `banner`;
    - locked → an info `TtBanner` (`lock`) in a `Semantics(container: true, label: "Read-only")` region: "Read-only" or "Payment pending", the body by state, and a tonal small **See plans** (none for pending);
    - otherwise nothing.
  - **To tag:** locked and clips waiting → an info banner with the count, its body and **See plans**.
  - **Days follow `localDayProvider`**, so the banner appears at the local midnight of the day before.
  - **Logs:** which moment, and whether it showed or waited.
- **Strings (verbatim):**
  - **The sheet:**
    - `freeWeekSheetTitle` "You're on your free week" · `freeWeekSheetBody` "Nice, your first clips are in their reels. TakeTray is free until {date}, with no card needed." · `freeWeekDayLine` "Day {day} of 7 · {left}"
    - `freeWeekRemind` "We'll remind you the day before it ends." · `freeWeekFromOffer` "After that, keep tagging from {price} a month with the launch offer." · `freeWeekFrom` "After that, keep tagging from {price} a month." · `freeWeekFromUnknown` "After that, keep tagging with a monthly or yearly plan."
    - `freeWeekNoCard` "No card now, and cancel anytime once you subscribe." · `freeWeekStaysYours` "Your reels and clips stay yours either way." · `freeWeekGotIt` "Got it" · `freeWeekSeePlans` "See plans"
  - **The Reels banner:**
    - `freeWeekBannerTitle` "{when, select, today{Your free week ends today} other{Your free week ends tomorrow}}"
    - `freeWeekBannerBodyOffer` "Keep tagging from {price} a month with the launch offer. Your reels stay safe either way." · `freeWeekBannerBody` "Keep tagging from {price} a month. Your reels stay safe either way." · `freeWeekBannerBodyUnknown` "Choose a plan to keep tagging. Your reels stay safe either way."
  - **Read-only:**
    - `readOnlyRegion` "Read-only" · `readOnlyTitle` "Read-only" · `readOnlyPendingTitle` "Payment pending"
    - `readOnlyEndedBody` "Your free week has ended. Subscribe to keep tagging." · `readOnlyLapsedBody` "Your plan has ended. Subscribe again to keep tagging." · `readOnlyPendingBody` "Unlocks as soon as Google Play confirms it." · `readOnlySeePlans` "See plans"
    - `readOnlyWaitingTitle` "{count, plural, =1{1 clip waiting} other{{count} clips waiting}}" · `readOnlyWaitingBody` "Shooting mode keeps collecting. Subscribe to tag them."

- [ ] **Step 1: Write the failing tests:**
  - `free_week_moments_test.dart`:
    ```dart
    testApp('the first session that tags 2 clips: back on To tag, the sheet shows once', …)
    testApp('a session that tags nothing (only skips): no sheet', …)
    testApp('tag then Undo back to 0: no sheet', …)
    testApp('See your reels from the done screen: the sheet shows on Reels', …)
    testApp('a second session: no sheet again', …)
    testApp('subscribed before the first session: no sheet', …)
    testApp('the sheet waits while a dialog is open, then shows', …)
    testApp('the sheet's day line on day 4: Day 4 of 7 · 4 days left; on the last day: ends tomorrow', …)
    testApp('the price line: ₹129 with the offer; ₹149 without; the unknown line offline', …)
    testApp('a kill while the sheet is open: it shows after the next session that tags', …)
    testApp('a practice run's sessions never bring the sheet', …)
    testApp('the week ended: on the next resume Plans opens once from ended; the next resume: not again', …)
    testApp('ended at start-up: Plans opens over Reels once', …)
    testApp('lapsed or pending at the end: no Plans-once', …)
    testApp('during a practice run Plans-once waits for the run to end', …)
    testApp('a pending payment completes: Your subscription is active, and Plans closes', …)
    ```
  - `plan_banners_test.dart`:
    ```dart
    testApp('Reels on day 5: no banner; on day 7: Your free week ends tomorrow; the end morning: ends today', …)
    testApp('the banner appears at the local midnight of the day before without a restart', …)
    testApp('the banner tap opens Plans from banner', …)
    testApp('Reels locked: the Read-only region with See plans; pending: Payment pending, no button', …)
    testApp('To tag locked with 3 waiting: 3 clips waiting; with none: no banner', …)
    testApp('a subscriber sees no banner at all', …)
    ```
  - Goldens, each `_light` and `_dark` at 360 × 800:
    - 42: `week_sheet`, `week_banner`; `week_sheet_2x` and `week_banner_2x` at 2×;
    - 43: `read_only_reels`, `read_only_to_tag`;
    - 44: `lapsed_reels`.
- [ ] **Step 2: Run** `cd app && ../tool/flutter test test/features/subscription test/features/reels test/features/tagging`. Expected: FAIL.
- [ ] **Step 3: Implement** the notifier, the host, the sheet, the banners, the player's `dispose` hook (the tagged count read by `ref.listen` on the session's `taggedPerReel`), the harness default and the strings.
- [ ] **Step 4: Run** the tests, the goldens with `--update-goldens` (look at each against hubs 42 and 43), then `tool/check`. Expected: PASS; `ALL CHECKS PASSED`.
- [ ] **Step 5: Mutation checks:**
  - `sessionEnded` counting skips: `'… only skips: no sheet'` fails;
  - the flag marked when shown instead of on close: `'a kill while the sheet is open …'` fails;
  - Plans-once on `lapsed` too: `'lapsed or pending at the end …'` fails;
  - `endsSoon` from 2 days left: `'Reels on day 5 …'` fails (day 6 is 2 days left).
- [ ] **Step 6: Docs and commit** `feat(subscription): the free-week sheet, Plans once, and the Reels and To tag banners (D-237)`.
  - **D-237:** the three moments, R15-19, the banner rules, and the "ends today" string (R15-7).
  - `flow.md`: the subscription section, "The moments"; the tag player section gains `sessionEnded`.

---

### Task 13: The day-before notification

**Model:** Sonnet. **D-238** (R15-15, R15-24; amends D-105's reminder list and D-107's launch actions).

**Files:**
- Modify:
  - `app/pigeons/background_api.dart` (`BackgroundStateMsg.freeWeekEndsAtMs: int?`, `LaunchActionMsg.plans`) and its generated files
  - `lib/platform/background_bridge.dart` (`BackgroundState.freeWeekEndsAt`, `LaunchAction.plans`)
  - `lib/data/background/background_sync.dart` (a `Clock`; `watchPlan()`; the field)
  - `lib/features/notifications/view_models/launch_actions.dart`
  - Kotlin `background/{BackgroundState,BackgroundStateStore,ReminderTimes,ReminderScheduler,ReminderReceiver,Notifier,LaunchActions,Arming}.kt`
  - `src/debug/.../DebugBackgroundHooks.kt` (`fireFreeWeek`)
  - `res/values/strings.xml`
- Test:
  - Kotlin: `ReminderTimesTest`, `ReminderSchedulerTest`, `ReminderReceiverTest`, `NotifierTest`, `LaunchActionsTest`, `BackgroundStateStoreTest`, `BootReceiverTest`, `DebugBackgroundHandlerTest`;
  - Dart: `background_sync_test.dart`, `launch_actions_test.dart`, `app_test.dart`, `test/support/fake_background_bridge.dart`.

**Interfaces:**
- Consumes: Task 2 (`entitlementOf` with `play: null`), Task 3 (`watchPlan`, the stored inputs), Task 9 (`Routes.plansFrom`).
- Produces:
  ```kotlin
  // ReminderTimes
  /** 10:00 local on the local date before [endsAtMs]'s local date (a gap: the first instant after it). */
  fun freeWeekDueAt(endsAtMs: Long, zone: ZoneId): Long
  // ReminderScheduler
  const val ACTION_FREE_WEEK = "app.taketray.REMINDER_FREE_WEEK"; const val REQUEST_FREE_WEEK_ALARM = 500
  fun armFreeWeek(state: BackgroundState, nowMs: Long, armOverdue: Boolean = true)
  // BackgroundStateStore
  fun freeWeekPostedFor(): Long?; fun setFreeWeekPostedFor(endsAtMs: Long?)
  // Notifier
  const val FREE_WEEK = 4; const val REQUEST_FREE_WEEK_BODY = 501; const val REQUEST_FREE_WEEK_PLANS = 502
  open fun showFreeWeek(): Boolean; fun cancelFreeWeek()
  ```
  ```dart
  // launch_actions.dart: LaunchAction.plans → Routes.plansFrom(PlansFrom.reminder)
  // BackgroundSync: freeWeekEndsAt = (entitlementOf(..., play: null)).state == trial ? freeWeek.endsAt : null
  ```
- **Rules:**
  - **Arming:**
    - The mirror's `freeWeekEndsAtMs` is set only in the trial, so a plan, a pending payment or the week over writes null.
    - Null, or a different end than `freeWeekPostedFor`: cancel the alarm (and the posted notification when null).
    - Otherwise, if not posted for this end, arm `setAndAllowWhileIdle(RTC_WAKEUP)` at `freeWeekDueAt`.
    - With `armOverdue` false (the app's own write) and the due time passed: nothing (R15-15). With it true (boot, update, clock, zone) and the week still on: at now.
  - **The receiver:**
    - posts only if the mirror still names that end and now is before it;
    - marks `freeWeekPostedFor` **before** posting (once, like Still shooting?), then `Notifier.showFreeWeek()`.
  - **The notification:**
    - Reminders channel, `CATEGORY_REMINDER`, auto-cancel;
    - the title and text below;
    - the body and the **See plans** action both open `LaunchActions.intent(context, LaunchActionMsg.PLANS)`;
    - nothing is posted when notifications are not allowed (`canPost`).
  - **The channel description** (R15-24) only. The channel id, name and importance are unchanged.
  - **A tap:**
    - during onboarding it is dropped (D-136);
    - otherwise it goes to Plans from `reminder`;
    - during a practice run it waits on the real router (R14-2), as every tap does.
- **Strings** (`strings.xml`): `free_week_title` "Your free week ends tomorrow" · `free_week_text` "Choose a plan to keep tagging. Your reels stay safe either way." · `action_see_plans` "See plans" · `channel_reminders_description` "The evening reminder, the Shooting mode reminder, the VN copies reminder and the day before your free week ends."

- [ ] **Step 1: Write the failing tests:**
  - Kotlin:
    ```kotlin
    // ReminderTimesTest
    @Test fun `freeWeekDueAt: an end Fri 16 Oct 15:00 is Thu 15 Oct 10:00 local; across a DST change; in another zone`()
    // ReminderSchedulerTest
    @Test fun `trial in the mirror: an alarm at the due time`()
    @Test fun `null in the mirror: no alarm, and the posted notification is cancelled`()
    @Test fun `already posted for this end: no alarm`()
    @Test fun `the app's own write after the due time: nothing; a boot re-arm before the end: at now`()
    // ReminderReceiverTest
    @Test fun `the alarm posts once, marking first; a second delivery posts nothing`()
    @Test fun `after the end, or with the mirror naming another end or none: nothing`()
    // NotifierTest
    @Test fun `showFreeWeek: Reminders channel, the title and text, See plans opens PLANS; nothing without permission`()
    // LaunchActionsTest
    @Test fun `PLANS is allow-listed and carries no reel`()
    // BackgroundStateStoreTest
    @Test fun `a mirror without freeWeekEndsAtMs (an older one) reads null`()
    // DebugBackgroundHandlerTest
    @Test fun `fireFreeWeek sends the alarm's own broadcast`()
    ```
  - Dart:
    ```dart
    test('the mirror carries the end during the trial, null with a plan, pending or after the week', …)   // background_sync_test
    test('a change of a plan key writes the mirror again', …)
    test('LaunchAction.plans opens /plans?from=reminder', …)                                              // launch_actions_test
    testApp('a plans tap during onboarding is dropped; after it, Plans opens', …)                          // app_test
    ```
- [ ] **Step 2: Run** `cd app && ../tool/test_android -ProbolectricSdks=35` and `cd app && ../tool/flutter test test/data/background test/features/notifications test/app_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement:**
  - the Pigeon change and its regeneration;
  - the Dart mirror field, the sync and the launch action;
  - the Kotlin pieces;
  - the debug hook and the strings.
- [ ] **Step 4: Run** both suites in full, then `tool/check`. Expected: PASS; `ALL CHECKS PASSED`.
- [ ] **Step 5: Mutation checks:**
  - mark after posting instead of before: `'the alarm posts once …'` fails on the double delivery;
  - `armOverdue` ignored: `'the app's own write after the due time: nothing …'` fails;
  - the mirror's end sent with a pending payment: the mirror test fails.
- [ ] **Step 6: Docs and commit** `feat(subscription): the day-before reminder on the Reminders channel (D-238)`.
  - **D-238:** the rule, R15-15, R15-24, the request codes.
  - D-105 and D-107: "Amended by D-238".
  - `flow.md` "Background bridge" (the fourth reminder, the `plans` launch action) and the subscription section, "The reminder".

---

### Task 14: Release signing, the version code, and the licence key guard

**Model:** Sonnet. **D-239** (R15-17; replaces the "Real release signing is phase 11" note in `build.gradle.kts`).

**Files:**
- Create: `tool/build_release_bundle` (bash, executable), `tool/test/build_release_bundle_test.dart`.
- Modify:
  - `app/android/app/build.gradle.kts`
  - `tool/check_release_permissions` (sets `TAKETRAY_RELEASE_CHECK_ONLY=1`; the placeholder check)
  - `docs/dev-setup.md` (a new section "Release signing and uploads"), `docs/flow.md` ("Release permission check")

**Interfaces:**
- Produces:
  - **`build.gradle.kts`:**
    - When `app/android/key.properties` is a file, a signing config `upload` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`; a missing field fails, naming the field, never a value) signs `release`.
    - Without the file:
      - with `TAKETRAY_RELEASE_CHECK_ONLY=1`, `release` is signed with the debug key and Gradle prints `Release signed with the debug key for tool/check_release_permissions only (D-239)`;
      - otherwise every `package*Release`, `bundle*Release` and `sign*Release` task fails first with: `Release signing needs app/android/key.properties (storeFile, storePassword, keyAlias, keyPassword); see docs/dev-setup.md, "Release signing and uploads". TakeTray never signs a release with the debug key (D-239).`
    - Debug and TakeTray Dev keep debug signing.
  - **`tool/build_release_bundle [--placeholder-key-ok]`:**
    1. fails without `key.properties`;
    2. fails when `PlayLicenceKey.kt` still holds the placeholder, unless `--placeholder-key-ok` (Task 17's first upload, R15-18);
    3. runs `(cd app && ../tool/flutter build appbundle --release)`;
    4. fails when `keytool -printcert -jarfile` shows `CN=Android Debug`;
    5. prints the version name and code from `pubspec.yaml`, the `.aab` path and its SHA-256.

    `KEYTOOL` and `FLUTTER` can point at stubs for its test.
  - **`tool/check_release_permissions`:** a dex holding `TAKETRAY_PLACEHOLDER_PLAY_LICENCE_KEY` is a problem ("the Play licence key is still the placeholder (D-239)"), unless `TAKETRAY_ALLOW_PLACEHOLDER_KEY=1`, which prints `WARNING: …` instead.
  - **`dev-setup.md` "Release signing and uploads":**
    - the owner's `keytool -genkeypair -v -keystore ~/keys/taketray-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload` (kept outside the repository; the key must be the testing track's upload key, or reset in Play Console);
    - the `key.properties` format;
    - **the version code rule:** `pubspec.yaml`'s `+N` is the testing track's last version code plus one, raised in its own commit before each upload;
    - `tool/build_release_bundle`;
    - why the release check signs with the debug key.

- [ ] **Step 1: Write the failing tests** (`build_release_bundle_test.dart`, a throwaway repo with stub `flutter` and `keytool`, as `check_generated_test.dart`):
  ```dart
  test('no key.properties: exit 1 naming the file and dev-setup', …)
  test('the placeholder key: exit 1; with --placeholder-key-ok: builds', …)
  test('a debug-signed bundle (CN=Android Debug): exit 1', …)
  test('a good run prints version 1.0.0 (code 7), the path and a SHA-256', …)
  ```
- [ ] **Step 2: Run** `cd tool && ../tool/dart test test/build_release_bundle_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement** the script, the Gradle rule and the release-check lines.
- [ ] **Step 4: Run:**
  - the tool test;
  - `(cd app && ../tool/flutter build appbundle --release)` with no `key.properties`. Expected: FAILS with the D-239 message; record the output in D-239;
  - `TAKETRAY_ALLOW_PLACEHOLDER_KEY=1 tool/check_release_permissions`. Expected: `WARNING: the Play licence key is still the placeholder (D-239)` and `RELEASE PERMISSIONS OK`;
  - `tool/check_release_permissions` without it. Expected: FAILS on the placeholder;
  - `tool/check`. Expected: `ALL CHECKS PASSED`.

  Delete the build output.
- [ ] **Step 5: Mutation checks:**
  - the Gradle `else` signing with debug: the appbundle build succeeds where Step 4 needs it to fail;
  - the debug-cert check removed: `'a debug-signed bundle …'` fails.
- [ ] **Step 6: Docs and commit** `build: release signing from key.properties and the licence key guard (D-239)`.
  - **D-239:** the rule, R15-17, the version code rule.
  - `flow.md` "Release permission check" (the two variables).
  - `later.md` Phase 11: "Release as an app bundle" is done (Phase 15 uploads `.aab`); split per ABI is no longer needed.

---

### Task 15: Patrol: the free week, read-only and buying on the fake Google Play (no device)

**Model:** Sonnet. **D-240** (amends D-224's flow list).

**Files:**
- Create:
  - `app/patrol_test/subscription_test.dart`
  - `app/patrol_test/support/test_billing.dart` (the `app.taketray/test_billing` channel and `debugSetFreeWeek` through the app's container)
  - `app/test/patrol_support/{test_billing_test,subscription_source_test}.dart`
- Modify:
  - `app/patrol_test/support/onboarded.dart` (`onboardedOverrides` gains a Patrol copy of `FixedMoments(sheetShown: true, plansAtEndShown: true)`, so other flows meet no moment; the Patrol and unit trees import nothing from each other)
  - `app/patrol_test/support/test_background.dart` (`fireFreeWeek`)
  - `docs/dev-setup.md`, `docs/flow.md` ("On-device test (Patrol)")

**Interfaces:**
- Produces:
  ```dart
  // test_billing.dart
  Future<void> setFakePlay($, {String? owned, bool? pending, bool? autoRenewing, bool? monthlyOffer, bool? yearlyOffer, bool? reachable, String? nextBuy});
  Future<void> completePendingPayment($);
  Future<void> resetFakePlay($);
  /// Moves the free week's start in the running app's phone state (debug only).
  Future<void> moveFreeWeek($, {required Duration ago});
  ```
- **The flows** (each from `pm clear` state, tearing down on failure, with `resetFakePlay` in the tear-down):
  1. `'The first tagging session brings the free-week sheet once'`: a test clip; tag it; close the player; the sheet; **Got it**; a second session; no sheet.
  2. `'The week ends: Plans once, then the gates'`:
     - `moveFreeWeek(ago: 7 days 1 minute)`; a simulated resume; Plans from ended; **Continue read-only**;
     - Start tagging, a tile, New reel and Add videos each show their locked sheet;
     - the Shooting mode switch still turns on and off;
     - a reel's page and a clip still open;
     - a second resume: no Plans.
  3. `'Subscribe on the fake: You're subscribed, then unlocked'`: from flow 2's state, See plans, **Subscribe** (Opening Google Play… seen), Done; Start tagging opens the player.
  4. `'A pending payment, then completed'`: `nextBuy: pending`; the callout; `completePendingPayment`; "Your subscription is active".
  5. `'Restore with and without a plan'`: none → "No subscription found"; `owned: yearly` → "Your subscription is active".
  6. `'Google Play unreachable'`: Plans shows "Couldn't reach Google Play"; Try again after `reachable: true` shows the plans.
  7. `'The day-before reminder opens Plans'`: `moveFreeWeek(ago: 6 days)`, `fireFreeWeek`, the shade's **See plans**, Plans from reminder. It uses `shade.dart` and the notification permission helper of `background_test.dart`.
- **Safety:** as Phase 14's Patrol rules: positive waits before every absent check, tear-downs that run on failure, only the test folders.

- [ ] **Step 1: Write** the support, the flows, `onboarded.dart`'s line, and the support tests:
  - `test_billing_test.dart`: the channel calls' arguments;
  - `subscription_source_test.dart`: every flow tears down, and every flow resets the fake.
- [ ] **Step 2: Run** `cd app && ../tool/flutter test test/patrol_support`, `cd app && ../tool/flutter analyze patrol_test` and `../tool/patrol build android`. Expected: PASS, no issues, and the build succeeds. **Do not run on a device.** Delete the build output.
- [ ] **Step 3: Docs and commit** `test(patrol): the free week, read-only and buying on the fake Google Play (D-240)`.
  - **D-240:** the seven flows and why the fake (Dev cannot buy).
  - D-224: "Amended by D-240".
  - `dev-setup.md`: `tool/patrol test -d RZCY80PHWCZ -t patrol_test/subscription_test.dart`.

---

### Task 16: Docs: the learning guide, README, later.md and the Phase 15 check

**Model:** Sonnet. No new decision. The step review may be skipped (docs only).

**Files:**
- Create: `docs/learn/phase-15-subscription.md`.
- Modify: `README.md`, `docs/later.md`, `docs/dev-setup.md` (a new "Phase 15 check"), `docs/flow.md` (consistency pass only).

- [ ] **Step 1: The learning guide,** in the style of `docs/learn/phase-14-practice-guide.md`:
  - How to read;
  - one section per task;
  - "Paying without a server" (what the phone can and cannot know; why two products);
  - "A clock you can't wind back" (`latestSeenAt`);
  - "Never lock a payer" (the provisional entitlement, the last known plan);
  - "One gate, many doors" (`requirePlan` and the tests that prove each door);
  - "A fake shop for the debug build" (the seam, `src/debug`, and how the release check proves it is gone);
  - "Signing for Play" (upload key, version codes, the licence key);
  - a closing summary.
- [ ] **Step 2: README:**
  - the wording (D-170):
    - "Built with Flutter, for Android 11 and newer. v1 is free." becomes "Built with Flutter, for Android 11 and newer. Free for a week, then a monthly or yearly subscription through Google Play; without one, everything you made stays readable.";
    - the "Fully offline and private" line gains "Payments are handled by Google Play; TakeTray never sees your payment details.";
  - a row `| 15 | The free week and the subscription | Built, Play hand-off and phone check pending |`, and "**Next: Phase 11**" moves to it;
  - a "Phase 15: Free week and subscription" section, one plain line per task (the readme-progress rule), "Phone tests: pending (Task 18)", and the learning guide's link.
- [ ] **Step 3: `later.md`:**
  - "Next: free week and subscription" moves to a "Built in Phase 15" note;
  - the **Phase 11** section gains the wording that ships with the release (D-170): the Play listing ("free" and "no in-app purchases" go; the subscription and the free week are described; the Terms and Privacy text of D-233), the website design's FAQ and hero tags, and the privacy policy's payments sentence (verbatim from `privacyPaymentsBody`);
  - a "Phase 15" section:
    - the share screen's New reel (R15-13);
    - a clock wrongly moved forward ends a free week early (D-227);
    - the parked Minors that the batch does not fix.
- [ ] **Step 4: `dev-setup.md` "Phase 15 check":** Task 18's Dev hand checks and real-purchase steps, numbered, each with what to look at and what passes.
- [ ] **Step 5:** Run `tool/check`. Expected: `ALL CHECKS PASSED`.
- [ ] **Step 6: Commit** `docs: Phase 15 learning guide, README, later.md and the phone check`.

---

### After Task 16 (controller)

1. The Minors batch (Sonnet), one commit, recorded as **D-241** if it changes behaviour.
2. The whole-phase review (Opus), with the design, the handoff, D-170, this plan and D-226 to D-240 in hand. Then one fix wave (Sonnet), and the re-review (the same Opus reviewer, resumed).
3. `TAKETRAY_ALLOW_PLACEHOLDER_KEY=1 tool/check_release_permissions`. It ends `RELEASE PERMISSIONS OK`, with 78c2d80's list plus `com.android.vending.BILLING`, and the placeholder warning. Any other permission is a Critical finding.
4. Push `phase-15-subscription` with `git -c credential.helper= -c credential.helper='!gh auth git-credential' push`. Never force-push.
5. Run the "update goldens" workflow on the branch for the package CI goldens (`plan_card`, `day_bar`, `buttons_busy`), then `tool/pull_ci_goldens`. Look at them, commit, push, and wait for CI to go green on the branch.

---

### Task 17: The Play hand-off (gated: the controller stops for the owner at each ◆)

**Model:** Sonnet (controller with the owner). **D-242** (R15-18; the licence key; the uploads).

**Files:**
- Modify:
  - `app/pubspec.yaml` (the version code)
  - `app/android/app/src/main/kotlin/app/taketray/billing/PlayLicenceKey.kt` (the real key)
  - `docs/decisions.md`, `docs/dev-setup.md`

- [ ] **Step 1 ◆ Ask the owner** (one message, plain words):
  1. **The upload key.** Create it with the `keytool` line in `dev-setup.md`, outside the repository, or use the key that signed the build already on the testing track. Play takes only its upload key; a new one needs Play Console's upload key reset first.
  2. **`app/android/key.properties`.** Write it; it is git-ignored and never committed.
  3. **The version code.** Name the testing track's last one.
  4. **Optional** (R15-18): the licence key now (Monetize › Monetization setup › Licensing). With it, one upload is enough and Steps 2–3 use the real key.

  Wait for the answers.
- [ ] **Step 2: The first bundle.**
  - Set `version: 1.0.0+<last + 1>`; commit `chore(release): version code <n> for the billing upload`.
  - Run `tool/build_release_bundle --placeholder-key-ok` (without the flag if the key came in Step 1 and Step 5 ran first). Expected: the `.aab` path, its SHA-256, and no debug certificate.
- [ ] **Step 3 ◆ The owner** uploads the `.aab` to the testing track and rolls it out.
- [ ] **Step 4 ◆ The owner** sets Play up, then reports back:
  - **`taketray_monthly`:**
    - base plan `monthly`: auto-renewing, P1M, ₹149, grace period and account hold left on (defaults);
    - offer `launch`: eligibility "New customer acquisition › Never had this subscription"; one discounted recurring phase ₹129 for 12 cycles, then the base plan;
    - activate both.
  - **`taketray_yearly`:** base plan `yearly`, P1Y, ₹1,199; offer `launch`, ₹899 for 1 cycle, the same eligibility; activate.
  - **No free-trial phase** on either.
  - **Licence testing:** the tester's Google account in Settings › License testing (response LICENSED), and in the testing track's testers list (opted in through the track's link).
  - **The Play licence public key** (Monetize › Monetization setup › Licensing), if not given in Step 1.
- [ ] **Step 5: The key.**
  - Put it into `PlayLicenceKey.BASE64`. `PlayLicenceKeyTest` now runs instead of skipping.
  - Run `cd app && ../tool/test_android`, `tool/check`, and `tool/check_release_permissions` **without** the variable. Expected: `RELEASE PERMISSIONS OK` and no placeholder warning.
  - Commit `feat(billing): the Play licence key (D-242)`.
- [ ] **Step 6: The second bundle** (skipped when Step 2 already had the key):
  - the version code + 1, in its own commit;
  - `tool/build_release_bundle` (no flag).
- [ ] **Step 7 ◆ The owner** uploads it to the testing track and says when Play serves it to the tester.
- [ ] **Step 8: Docs and commit** `docs: the Play hand-off (D-242)`.
  - **D-242:** R15-18, the products as created (ids, base plans, offers, eligibility), the version codes uploaded, and that the key is public and committed. Never the keystore's path or passwords.
  - `dev-setup.md`: the version codes in "Release signing and uploads".
  - Push.

---

### Task 18: The S24: Patrol on TakeTray Dev, the gate hand checks, then real purchases

**Model:** Sonnet (controller with the owner). Results go into:
- D-226 (billing works with `INTERNET` removed);
- D-229 (acknowledge, signatures, in-app messages);
- D-235 (the gates on the phone);
- D-238 (the notification);
- D-242;
- the README and `dev-setup.md`.

**Safety (repeat before each command):**
- `-s RZCY80PHWCZ`;
- Steps 1–3 touch `app.taketray.dev` only;
- Step 4 is the one exception (design answer 6): `app.taketray` may be uninstalled and installed from Play, and `app.taketray.dev` is not touched by it;
- logcat `--pid=` only, no screenshots;
- no reading of shared storage or other apps;
- Patrol only in the test folders and TakeTray Dev's own.

- [ ] **Step 1: Patrol, each file once.** Run `tool/patrol test -d RZCY80PHWCZ -t patrol_test/<file>.dart` for:
  - `subscription_test.dart` first;
  - then `practice_guide_test.dart`, `tagging_test.dart`, `reels_test.dart`, `editors_test.dart`, `photos_test.dart`, `add_videos_test.dart`, `onboarding_test.dart`, `settings_test.dart`, `background_test.dart`, `app_shell_test.dart`, `references_test.dart`, `media_access_test.dart`, `media_scan_test.dart` and `database_test.dart`.

  (`share_test.dart` stays skipped, D-169.)
- [ ] **Step 2: After every Patrol run**, from the repo root:
  ```
  (cd app && ../tool/flutter build apk --debug)
  tool/adb -s RZCY80PHWCZ install -r app/build/app/outputs/flutter-apk/app-debug.apk
  tool/adb -s RZCY80PHWCZ shell pm clear app.taketray.dev
  ```
  A failure is reported to the owner with its step. A test fault is fixed (and reviewed) before the next round; an app fault goes back to its task.
- [ ] **Step 3: The Dev hand checks** (owner, TakeTray Dev, light and dark, with Settings › Fake Google Play). Write the verdict per number.
  1. **The sheet:** tag the first clips; on leaving the player "You're on your free week" shows once, with day and price lines; the next session shows nothing.
  2. **Ends tomorrow:** Free week › ends tomorrow. The Reels banner shows; tapping it opens Plans. The notification fires at 10:00 (or with the background hook) and **See plans** opens Plans.
  3. **The end:** Free week › ended, then leave and come back. Plans opens once; Continue read-only closes it; a second return does not reopen it.
  4. **Every door:** Start tagging, a tile, Tag scene, Skip all, choosing's Tag and Skip, Add videos (To tag and a reel), Add earlier videos (menu and Shooting card), Add photos, Edit video, Add more clips, Copy to VN folder, New reel (Reels, picker). Each shows its sheet and does nothing.
  5. **Still works:** Shooting mode collects a new clip while read-only; Done editing removes VN copies; export saves a file; a reel and a clip open; the practice guide runs whole.
  6. **Plans:** the offer and no-offer looks (Launch offer › none and yearly only), loading and unreachable, and "Opening Google Play…".
  7. **Buying on the fake:** success, cancel, error, pending then completed, already owned.
  8. **Settings › Subscription** in each state, and Manage in Google Play opening the Play Store app.
  9. **TalkBack:** a plan card reads its full label and "selected"; the day bar reads "Day 4 of 7"; the spinner "Opening Google Play"; the read-only banner as a region.
  10. **Font size max:** Plans' bar scrolls with the page, and every sheet's buttons stay reachable.
- [ ] **Step 4: Real purchases** (owner with the licence tester signed in to Play on the S24; the controller reads logcat by pid):
  1. **Install:**
     - uninstall `app.taketray` (`tool/adb -s RZCY80PHWCZ uninstall app.taketray`, the exception);
     - the owner installs TakeTray from the testing track in the Play Store app;
     - check `dumpsys package app.taketray` for the uploaded version code and **no `android.permission.INTERNET`**.
  2. **Offers for a new tester:** Plans shows ₹1,199 struck to ₹899 (yearly) and ₹149 struck to ₹129 (monthly), with the tag.
  3. **Buy Monthly** with the test card that always approves.
     - Play's sheet says ₹129 for 12 months, then ₹149: the offer token was used.
     - You're subscribed, with the date a month on. Unlocked.
     - logcat shows the purchase verified and acknowledged by count, and no token, order ID or JSON.
     - **This purchase is the proof that billing works with `INTERNET` removed.** If it fails because of that, **stop and ask the owner**; never add `INTERNET`.
  4. **Restore:** Settings › Subscription › Restore purchase → "Your subscription is active". Then uninstall and reinstall from Play: unlocked from the first screen, and Play answers `active`.
  5. **Cancel** in Google Play (Manage in Google Play): back in TakeTray it shows "Monthly · won't renew", still unlocked; **Keep my plan** opens Play.
  6. **Returning tester:** after the test subscription runs out (test renewals are minutes long), Plans shows Monthly at ₹149 with no cross-out, and Yearly still with its offer (R15-10).
  7. **Pending:** buy Yearly with the slow test card that approves after a few minutes.
     - Plans shows "Payment pending" and Settings says so; within the new free week nothing locks (R15-4).
     - When Play approves: "Your subscription is active".
     - Repeat with the slow card that declines: back to the free week.
  8. **In-app messages:** if Play's test cards allow a declining renewal, Google Play's own "payment declined" message shows in TakeTray on resume, and TakeTray draws nothing for it.
- [ ] **Step 5: Record** the results:
  - README Phase 15: "Phone tests …", with the run counts and any fault found and fixed;
  - `dev-setup.md`: the verdicts;
  - the D-numbers named above.

  Commit `docs: Phase 15 phone results`, push, and open the PR when CI is green and the Phase 13 and 14 PRs have merged (R15-25). It merges only on the owner's go.
