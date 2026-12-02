# Phase 15: the free week and the subscription (design)

Owner-approved direction, 2026-12-02. This phase builds D-170 (decided 2026-11-22, not built until now). Branch `phase-15-subscription`, in worktree `.claude/worktrees/phase-15`. It is stacked on `phase-14-practice-guide`, which already contains Phase 13. Neither of those is merged yet; both are waiting for their phone checks. New decisions take the next free numbers, starting at D-226.

**The authority:**
- `design/handoff/subscription.md`;
- hub screens 41–45 (group "Subscription");
- the prototype flow "Free week and subscription" (`design/prototype/assets/subs.js` and the "Free week and subscription" section of `assets/proto.css`);
- D-170.

This document does not repeat them. It records what the owner decided since, the approach, and what is left to the builder. Where this document and the handoff disagree, this document wins: it is newer.

## Why

TakeTray needs income before release, and the owner wants it to be fair. Everyone gets a real week to try the app with no card. After that, a person who does not pay keeps everything they made. They can watch it, export it, finish editing it and delete it. They cannot sort new clips or send new edits. In D-170's words: "read-only keeps people's work theirs, which matches TakeTray's privacy promise and earns trust."

**Success:**
- a new person tags their first clips, learns calmly that they are on a free week, and sees the plans;
- a subscriber never meets a lock;
- a person whose week ended is never stuck: every locked action says why, and offers the plans or Not now;
- on the S24, a licence tester buys both plans, restores, cancels and has a pending payment, and the app follows each.

## Goals

These are D-170 and the handoff, in full:
- the free week and its clock rules;
- the two products with their launch offers, and the prices taken from Google Play;
- the entitlement states and the offline rule;
- the read-only gate on the listed actions, with the one locked sheet;
- screens 41–45: Plans, the free-week sheet, banner and notification, the read-only banners, Settings › Subscription, and buying and restoring;
- Google Play's own payment-problem messages;
- acknowledging purchases and checking their signatures;
- the wording changes in README and the docs, as the handoff lists them.

## Non-goals

- No server, no account and no receipt validation off the phone (D-170). Client-side checks can be bypassed; that is accepted for v1.
- No free tier with limits, and no Play free-trial phase.
- No promo codes, family sharing or upgrade and downgrade logic inside the app. Changing plan, cancelling and fixing a payment happen in Google Play, through its deep link.
- No iOS.
- No Play listing or website publishing in this phase; those belong to Phase 11 (release prep). The in-app Terms and Privacy pages are written here (answer 7), and Phase 11 reuses their text.

## Anti-goals (a failure even if it works)

- **The lock hides or deletes anything.** It must never delete or hide a person's work, or stop them from exporting it. It must never stop Shooting mode collecting, or block Done editing (VN copies must always be removable).
- **A paying person sees a lock.** This includes the time before Google Play has answered at start-up, and time offline within the 7-day last-known window.
- **A dark pattern:**
  - a crossed-out price nobody pays;
  - a hidden "Continue read-only";
  - nagging beyond the handoff's moments: one sheet after the first tagging session, one notification and a banner the day before the end, Plans once when the week ends.
- **The app gains a permission beyond what billing needs.** It must also never start talking to the internet itself.

## Decisions since D-170 (the owner's, 2026-12-02)

1. **The approach is B:**
   - Google's Play Billing Library in Kotlin, behind TakeTray's own Pigeon bridge (`billing_api.dart`, beside `copy_api`, `share_api` and the others), not the `in_app_purchase` plugin.
   - The Dart side gets a small `BillingBridge` interface that host tests fake. The Kotlin side gets Robolectric tests with a fake `BillingClient`.
   - Signatures are checked in Kotlin with `java.security` (RSA, SHA1withRSA, the app's Play licence public key). No new Dart package is added.
   - *(This replaces the handoff's "Library: Flutter `in_app_purchase`".)*
2. **The permission list may change for billing:**
   - `com.android.vending.BILLING`, which Play Billing Library merges into the manifest, is allowed. It is granted at install and shows no prompt.
   - `tool/check_release_permissions`'s expected list is updated for it, and the change is recorded in a decision.
   - **If the merged manifest also gains `android.permission.INTERNET`** (or any other permission), the builder stops and asks the owner before going on. The handoff's `tools:node="remove"` test is then the first thing tried.
3. **Play Console is ready:** the owner has a developer account, and TakeTray is uploaded to a testing track. Phase 15 therefore ends with real test purchases on the S24, after the Play hand-off in answer 5. (The subscription products do not exist yet: Play allows them only after a build with billing is uploaded.)
4. **Additions the design predates:**
   - **Add photos** (Phase 13) is locked with Add videos (`add` context). The locked sheet's line becomes "Subscribe to add videos and photos" only where the sheet was opened from Add photos. *(My call; the owner's "yes" covered the lock.)*
   - **The practice guide** (Phase 14) is never locked, in any state (R14-15). Its own container keeps the entitlement unlocked.

## Constraints

- **The free week.** `trialStartedAt` is stored at the first launch, with the onboarding state. `latestSeenAt` is the largest "now" ever seen, and every check uses `max(now, latestSeenAt)`.
  - **Existing installs** (the owner's phone, upgrading from Phase 14) have no `trialStartedAt`. It is set at the first launch of this build, so they also get a full week. *(My call.)*
- **Storage:**
  - the trial dates, the last known entitlement with the time of its last successful check, and the once-only flags all live in the existing phone-state store (`PhoneStateRepository`), not in Settings: they are not exported in a backup;
  - an import never restores or resets them;
  - schema changes follow the project's Drift migration rules (a schema dump, migration tests).
- **The entitlement** is computed in one pure Dart function from:
  - the stored dates;
  - the purchases Google Play reports;
  - whether a purchase was ever seen;
  - the last known state.
  
  Its table is the handoff's (`trial`, `active`, `cancelled`, `pending`, `lapsed`, `ended`). One provider exposes it. Every lock reads only `entitlement.unlocks`.
- **Start-up and offline.** Until Google Play first answers in a session, the app uses the last known entitlement (within 7 days of its last successful check), or the trial when the week has not ended.
  - **Last known `active` or `cancelled` older than 7 days, with Google Play unreachable:** the last known state still unlocks until a check succeeds. *(My call: the anti-goal "a paying person sees a lock" outweighs a week of free use by someone who stays offline.)* The builder records this in its decision.
- **Prices** come only from Google Play's product details. No price is hard-coded in the app's code or strings, except in tests and goldens (as fake product details).
- **Acknowledge** every purchased, unacknowledged purchase on every query, not only right after buying: Google Play refunds unacknowledged purchases after 3 days.
- **Google Play's messages.** `showInAppMessages` (TRANSACTIONAL) is called on start and on resume.
- **Logs** never contain an order ID, a purchase token, a signature or an account. Only states and counts appear (D-10).
- **The reminder notification** goes on the existing Reminders channel, at 10:00 the day before the end, only if notifications are allowed. It uses the existing notification scheduling. A new channel is not allowed.
- **Package IDs.** The release app is `app.taketray`; the debug build `app.taketray.dev` (TakeTray Dev) is not a Play app, so it cannot buy. In TakeTray Dev:
  - the billing bridge answers from a debug-only fake Google Play, with switches for every state on the debug screen;
  - Patrol and the hand checks of the gates use that fake;
  - the fake must be absent from the release dex, the way `tool/check_release_permissions` already proves for the other test hooks.
- **Process:**
  - strict TDD with every edge case red first, and mutation checks;
  - docs every task, and the learning guide `docs/learn/phase-15-subscription.md`;
  - goldens for screens 41–45 in light and dark, at 1× and 2×;
  - Patrol tests written with no device, then the phone at the end.

## Approaches considered

1. **How to talk to Google Play.**
   - A: the `in_app_purchase` plugin. It means less Kotlin, but checking signatures needs a Dart crypto package or Kotlin anyway, it is unclear whether it can show Google Play's in-app messages, and host tests would fake a third-party plugin.
   - **B: Play Billing Library in Kotlin behind TakeTray's own bridge (chosen by the owner):** it is built like every other phone bridge in the app, it has the whole billing API, signatures are checked with Android's own code, and it is fully testable without a phone. It costs one more native task.
2. **Where the lock lives.** A check at each button would scatter the rule over about ten screens. **One gate (chosen, my call):** each locked action calls `requirePlan(context, LockContext)` before it acts. That opens the locked sheet and returns false when locked. Tests then check that every listed entry point goes through the gate.
3. **Where the trial and entitlement are stored.** Settings would export them in a backup, and an import could move a trial between phones. **The phone-state store (chosen, my call):** it already holds per-phone state, such as the copy plan and the practice offer flag.

## What the builder must prove first, on the S24 (before the tasks that depend on it)

1. **The permissions Play Billing Library adds,** read from the manifest merger report as soon as the library is added (no phone needed). It decides whether decision 2's "stop and ask" applies.
2. **After the Play hand-off (answer 5), on the S24:**
   - a licence tester's purchase works in the build installed from the testing track, with `INTERNET` removed;
   - the launch offer is returned for a new tester, its `offerToken` buys at the offer price, and a returning tester sees only the base plan.

   This is the last task. Everything before it is proven without Play.

## Left to the builder

- The order of tasks, within the "prove first" rule.
- The exact Pigeon API, the Dart model names and the file layout, following the existing bridges.
- How the debug fake Google Play is switched (the debug screen's existing patterns).
- The skeleton, spinner and banner details beyond the handoff, from existing package parts (`TtBanner`, `TtSheet`, the existing radio-card or list-row parts). New metrics go in `TtMetrics`.
- String wording beyond the handoff's, in the app's plain voice.

## The owner's answers after the builder check (2026-12-02)

5. **Real release signing is part of Phase 15 (option a).**
   - **The owner creates the upload key.** It is the owner's keystore, kept outside the repository.
   - **The build reads `key.properties`.** The file is git-ignored and never committed, and a release build without it fails loudly; it does not quietly sign with the debug key. TakeTray Dev keeps debug signing.
   - **The version code** of each upload goes up by one from the track's last one. The builder writes down how, in `docs/dev-setup.md`.
   - **The order on the Play side is a gated hand-off in the plan:**
     1. Build the signed bundle with billing.
     2. The owner uploads it to the testing track.
     3. The owner creates `taketray_monthly` and `taketray_yearly`, each with its base plan and its `launch` offer for new customers only.
     4. The owner adds a licence tester and gives the builder the Play licence public key.
     5. Only then come the real purchases.
   - **Every task before that hand-off is provable without Play:** host tests, Robolectric, the debug fake Google Play, and Patrol against the fake.
   - **The Play licence public key is committed as a constant.** It is public, not a secret. Until the owner gives it, a clearly named placeholder is used, and a release check fails while the placeholder is still there.
6. **Replacing `app.taketray` on the S24 is approved.** The real-purchase check may uninstall any `app.taketray` on the S24 (its reels and clips are lost; the owner accepted this), then install the build from the testing track through Play.
   - **This is the only exception to the phone-safety rules.** It is only for the real-purchase task, and only for the `app.taketray` package. TakeTray Dev (`app.taketray.dev`) is never touched by it, and every other rule stays.
7. **Terms and Privacy are in-app pages, written in this phase (option b).**
   - Two plain, read-only screens open from Plans, and from Settings › Subscription's Purchases group.
   - **Privacy** states TakeTray's real behaviour:
     - everything stays on the phone;
     - no account;
     - no internet use by TakeTray;
     - "Payments are handled by Google Play under Google's privacy policy; TakeTray never sees your payment details."
   - **Terms** states the subscription terms: the free week, the prices come from Google Play, renewal, cancel anytime in Google Play, read-only without a plan, nothing is deleted.
   - Phase 11 reuses the same text for the Play listing and the website.
   - A test pins each claim the pages make to the code that makes it true where one exists, for example no `INTERNET` in the release permission list.

## My calls after the builder check

- **Internet.** The manifest already removes `INTERNET` (`tools:node="remove"`), so the merged manifest can't show whether Play Billing Library declares it.
  - The check reads the manifest merger report instead.
  - The removal stays. Billing talks to the Play Store app over Android's own IPC, so the app process needs no internet.
  - The real purchase on the S24 is the proof. If billing fails there because of the removal, the builder stops and asks the owner; it does not ship with `INTERNET`.
- **A purchase whose signature fails the check is ignored**, as if Google Play had not reported it. Only a count is logged.
  - So that a wrong key cannot lock real subscribers, a test proves the committed key parses, and a release check fails on the placeholder.
  - The debug fake Google Play does not sign, and its purchases skip the check in TakeTray Dev only.
- **Fixes from the Phase 13 or 14 phone checks are merged into `phase-15-subscription`**, never rebased onto it, as R14-23 did. Phase 15's pull request opens after both are merged.
