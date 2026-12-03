# Learning guide: Phase 15, the free week and the subscription

This guide explains Phase 15. TakeTray used to be free, with no payments at all (D-11). The owner changed that on 22 November 2026 (D-170): a new person gets **a free week** with nothing asked of them, and after it a **monthly or yearly subscription through Google Play** keeps tagging, sending reels and adding videos open. Without a plan the app becomes **read-only**: everything the person made stays visible, Shooting mode keeps collecting, and a backup can still be exported, but the actions that make new work ask for a plan. TakeTray has no server and no internet permission, so the whole thing runs on the phone, on top of Google Play's own billing library.

Every snippet is real code from this repository. You don't need to know Flutter or Android well to follow it; basic programming knowledge is enough.

## How to read this guide

- **Order.** The task sections follow the order the phase was built. The library goes into the build first (Task 1), then the rule that says what the person has (Task 2) and what is stored (Task 3). Next comes the Kotlin bridge to Google Play (Task 4), its Dart side and the one provider everything reads (Task 5), and a fake Google Play for the debug build (Task 6). Then come the screens' building blocks (Task 7), Terms and Privacy (Task 8), Plans (Task 9), the read-only gate (Task 10), Settings › Subscription (Task 11), the free-week moments and banners (Task 12) and the day-before reminder (Task 13). Release signing follows (Task 14), then the phone tests written without a phone (Task 15). After the task sections come the deep dives that several tasks share, and the closing summary.
- **Names you will meet.** `D-xx` is an entry in `docs/decisions.md`; this phase's are D-226 to D-240, built from the owner's design **D-170**. `R15-n` is a ruling that filled a gap in the design, and `F-n` is a finding of the pre-flight check; both are listed in the decisions they belong to. The design is `design/handoff/subscription.md`, and the hub's screens 41 to 45 show the result.
- **Commands.** Run them from the repository root, through the wrappers in `tool/`. A test in the design system package runs with `cd packages/taketray_ui && ../../tool/flutter test <file>`; one in the app with `cd app && ../tool/flutter test <file>`; the Android side with `cd app && ../tool/test_android`.
- **Nine words.**
  - An **entitlement** is the app's one answer to "what does this person have?": a free week, a plan, a plan that will not renew, a payment waiting, or nothing.
  - **Google Play** is the Play Store app on the phone. TakeTray never talks to Google's servers itself; it asks the Play Store app, through Google's **Play Billing Library**.
  - A **product** is one of the two things sold: `taketray_monthly` and `taketray_yearly`. An **offer** is a price rule on a product (the launch offer is one).
  - A **purchase** is what Google Play says the person owns.
  - The **free week** is the seven days from the first launch.
  - **Read-only** is the state after the free week, or after a plan ended.
  - The **gate** is `requirePlan`, the one function every locked action asks first.
  - The **fake Google Play** is the debug build's stand-in for the Play Store app.
  - A **golden** is a stored picture a test compares the screen against.
- **Every task section has the same shape:** **what we built**, **why TakeTray needs it**, **key ideas** (with short snippets of real code), **where it lives**, **try it yourself** and **decisions**.
- **Test-driven.** Every task wrote its edge-case tests first and saw them fail ("red"), then wrote the code, then broke the code on purpose to see that a test noticed (a "mutation check"). The "try it yourself" parts name some of those mutants. Where a task could not do it in that order, its report says so, and the review that found it is part of the story (Task 12).
- **Numbers come from the design.** Every size, colour and duration is a named constant (`TtMetrics.…`, `TtColors.…`) with the line of the design's CSS or JavaScript that it copies written above it. **No price, currency symbol or amount is in the app.** Prices come only from Google Play, and a test greps the source for any.
- **No phone until the end.** Tasks 1 to 15 ran on no phone at all. The Play hand-off (Task 17) and the S24 check (Task 18) come after this guide was written, so this guide cannot say how the free week feels on the phone or whether a real purchase works. `docs/dev-setup.md` ("Phase 15 check") lists what the owner looks at. Phases 13 and 14 are also built but not yet proven on the phone, and this phase sits on top of them.

## Contents

1. [Task 1: The library and its one permission](#task-1-the-library-and-its-one-permission)
2. [Task 2: The rule that says what you have](#task-2-the-rule-that-says-what-you-have)
3. [Task 3: What is stored, and one clock](#task-3-what-is-stored-and-one-clock)
4. [Task 4: The bridge to Google Play, in Kotlin](#task-4-the-bridge-to-google-play-in-kotlin)
5. [Task 5: The Dart bridge and one provider](#task-5-the-dart-bridge-and-one-provider)
6. [Task 6: A fake Google Play for TakeTray Dev](#task-6-a-fake-google-play-for-taketray-dev)
7. [Task 7: The plan card, the day bar and a busy button](#task-7-the-plan-card-the-day-bar-and-a-busy-button)
8. [Task 8: Terms and Privacy, each claim pinned](#task-8-terms-and-privacy-each-claim-pinned)
9. [Task 9: Plans, buying and restoring](#task-9-plans-buying-and-restoring)
10. [Task 10: The read-only gate and the locked sheet](#task-10-the-read-only-gate-and-the-locked-sheet)
11. [Task 11: Settings › Subscription](#task-11-settings--subscription)
12. [Task 12: The free-week moments and the banners](#task-12-the-free-week-moments-and-the-banners)
13. [Task 13: The day-before reminder](#task-13-the-day-before-reminder)
14. [Task 14: Signing for Play](#task-14-signing-for-play)
15. [Task 15: The Patrol flows](#task-15-the-patrol-flows)
16. [Paying without a server](#paying-without-a-server)
17. [A clock you can't wind back](#a-clock-you-cant-wind-back)
18. [Never lock a payer](#never-lock-a-payer)
19. [One gate, many doors](#one-gate-many-doors)
20. [A fake shop for the debug build](#a-fake-shop-for-the-debug-build)
21. [Signing for Play](#signing-for-play)
22. [What the phase leaves you with](#what-the-phase-leaves-you-with)

## Task 1: The library and its one permission

### What we built

Google's **Play Billing Library** in the Android build (`com.android.billingclient:billing-ktx:8.3.0`), and the one permission it brings: `com.android.vending.BILLING`. The library is how an app asks the Play Store app what it sells, opens its purchase sheet and learns what a person owns.

### Why TakeTray needs it

TakeTray has no server, so the only party that can say whether someone paid is Google Play. The other thing at stake is the promise the app has made since Phase 0: **the release app has no internet permission**. A new library could quietly add `INTERNET` through the manifest merger, and then every privacy sentence would be false.

### Key ideas

**1. Read what the merger really did.** Android merges every library's manifest into the app's. After adding the library, the task built the release app and read the merger report. The merged manifest gained exactly one permission, `BILLING`. The library's logging code asks for `INTERNET` and `ACCESS_NETWORK_STATE`, and the report shows both **rejected**, because TakeTray's own manifest says `tools:node="remove"` for them. Billing itself runs inside the Play Store app, so it does not need the app to have the internet. Whether a purchase really works without `INTERNET` can only be proven on a phone, so that is a Task 18 check, and the rule is written down in advance: if it fails, **stop and ask the owner**; never add `INTERNET`.

**2. A check that fails on anything new.** `tool/check_release_permissions` builds a release app and lists its permissions. It now allows `BILLING` and nothing else beyond the list from before the phase. A test proved it by removing `BILLING` from the allowed list: the check failed with the permission named.

**3. The version question.** Play requires billing library 8 or newer from 31 August 2026, so 8.3.0 meets it. Version 9 exists; moving to it is parked in `docs/later.md` under Phase 11.

### Where it lives

- `app/android/app/build.gradle.kts`, `tool/check_release_permissions`.
- `app/android/app/src/test/kotlin/app/taketray/ManifestTest.kt`.

### Try it yourself

Run `cd app && ../tool/test_android --tests app.taketray.ManifestTest`, then `TAKETRAY_ALLOW_PLACEHOLDER_KEY=1 tool/check_release_permissions`, and read the permission list it prints. Remove `com.android.vending.BILLING` from `ALLOWED_PERMISSIONS` in the script, run it again and read the failure. Put it back.

### Decisions

D-226 (and an "Amended by D-226" line on D-170, which had named the `in_app_purchase` package: the billing now runs in Kotlin behind Pigeon, so there is no new pub package).

## Task 2: The rule that says what you have

### What we built

One pure function, `entitlementOf`, and the free week's clock rules. Pure means it reads no clock, no storage and no screen: every input is an argument, so each row of the design's table is one unit test.

### Why TakeTray needs it

The lock, the banners, Settings and Plans must all agree. If each worked the answer out for itself they would drift. So there is one function, and everything else asks it.

### Key ideas

**1. The table is code.** The function's inputs are the time, the free week's start, the largest time ever seen, what Google Play said (or nothing yet), whether a purchase was ever seen and the last plan Play confirmed:

```dart
Entitlement entitlementOf({
  required DateTime now,
  required DateTime? trialStartedAt,
  required DateTime? latestSeenAt,
  required List<PlayPurchase>? play,
  required bool purchaseEverSeen,
  required LastKnownPlan? lastKnown,
}) {
  final seenAt = _later(now, latestSeenAt).toUtc();
  final week = FreeWeek((trialStartedAt ?? seenAt).toUtc());
```

When Play answered, a purchase that renews is `active`, one that does not renew is `cancelled` (it still runs until its end), only a waiting payment is `pending`, and none is `trial` during the week and `lapsed` or `ended` after it. When Play has not answered, the last known plan stands in. That second half is "Never lock a payer" below.

**2. The free week is a floor (R15-4).** The design's table would lock a person who pressed Subscribe on day 3, then saw the payment refused or pending. The rule gives the week back: until its end, the entitlement unlocks whatever Play says. A pending payment still reads `pending` so Settings can say "Payment pending", but it unlocks. A first purchase that was refunded within the week reads `trial` again.

**3. "A purchase was ever seen" means a real one (R15-5).** After the week, a person who once had a plan sees "Your plan has ended" (`lapsed`), and a person who never did sees "Your free week has ended" (`ended`). A payment that was **declined** never became a plan, so it must not turn `ended` into `lapsed`. The pure function cannot see this (it is told the flag), so the rule is enforced where the flag is written, in Tasks 3 and 5.

**4. Days are local dates (R15-7).** The week is exactly 7 × 24 hours. But a person thinks in calendar days, and a clock change makes a day 23 or 25 hours long. `FreeWeek` counts the local dates between two moments:

```dart
int daysLeft(DateTime now) {
  final left = _dates(now, endsAt);
  return left < 0 ? 0 : left;
}
```

So 1 means "ends tomorrow" and **0 means "ends today"**. A count of hours would say "tomorrow" on the morning of the last day. Tests run in the London zone on the two clock-change days, and the file is in `tool/check`'s daylight-saving pass so those cases run and are not skipped.

### Where it lives

- `app/lib/domain/models/plan.dart`, `app/lib/domain/rules/entitlement.dart`, `app/lib/domain/rules/free_week.dart`.
- `app/test/domain/rules/`.

### Try it yourself

Run `cd app && ../tool/flutter test test/domain/rules/entitlement_test.dart`. Then, in `entitlement.dart`, make the "last known pending" window apply to `active` too, and see three tests name the cases ("last known active 30 days ago", and its neighbours). Mutants that were checked: no free-week floor, the window applied to a paying plan, `now` instead of the largest time seen, and `daysLeft` from elapsed hours.

### Decisions

D-227.

## Task 3: What is stored, and one clock

### What we built

Six keys in the database's `settings` table: the free week's start, the largest time seen, the last known plan with the time it was checked, "a purchase was ever seen", and two once-only flags (the free-week sheet and Plans at the end). All six are **phone state**, like the practice guide's flags. None is in a backup.

### Why TakeTray needs it

A backup moved to a new phone must not hand over a free week that is used up, nor restart one. And the clock must be touched in one place, so two callers cannot start two weeks.

### Key ideas

**1. One transaction.** `touchPlanClock` writes the start only when none is stored, and moves "the largest time seen" only forward:

```dart
final startedAt = storedStart ?? at;
final latestSeenAt = storedSeen != null && storedSeen.isAfter(at)
    ? storedSeen
    : at;
```

It is a transaction so that two calls at once write one start: the second sees the first. An install that finished onboarding before this phase has no start, so it gets a full week from the first launch of this build, the same as a reinstall. The owner accepted both (R15-6). An unreadable start counts as a missing one.

**2. An import keeps them.** `BackupService` removes only the Shooting-mode and copy-plan keys on import. A test stores all six, imports a backup and checks all six are as they were; another checks none is exported.

**3. One writer for "a purchase was seen".** `markPurchaseSeen` is the only code that sets it. A test records every state and product through the plan check and shows the flag is still unset; only `markPurchaseSeen` sets it. The caller must pass it only a purchase that is not pending (Task 5 pins that).

**4. `watchPlan` wakes for four keys only.** A flag, `homeTipSeen` or a write that changes nothing does not wake the background mirror.

### Where it lives

- `app/lib/data/repositories/phone_state_repository.dart`.
- `app/test/data/repositories/phone_state_repository_test.dart`, `app/test/data/backup/backup_service_test.dart`.

### Try it yourself

Read the test "purchaseEverSeen is written by markPurchaseSeen alone". Make `recordPlanCheck` also set the flag for a pending plan, and watch that one test fail.

### Decisions

D-228 (and "Amended by D-228" on D-146's list of keys an import keeps).

## Task 4: The bridge to Google Play, in Kotlin

### What we built

`pigeons/billing_api.dart`, the contract between Flutter and Android for billing, and the Kotlin behind it: `products()`, `purchases()` and `buy(productId, offerId)`, plus one message back, `onPurchasesChanged`. The Kotlin checks every purchase before Dart ever hears of it.

### Why TakeTray needs it

Two reasons. A **purchase token** (the code that proves a purchase to Google) is a secret, and so are order IDs and signatures; if they never leave Kotlin, they can never end up in a Dart log or a backup. And the checks (is the signature right, is it our product, is it acknowledged) belong next to the library.

### Key ideas

**1. A seam that can be tested (R15-2).** Google's `ProductDetails` cannot be built in a test, and `BillingClient` has dozens of methods. So the logic talks to a small interface, `PlayPort`, in TakeTray's own data classes. One file, `RealPlayPort`, is the only one that touches Google's classes. A `FakePlayPort` is what the tests use, and Task 6's fake Google Play is a second implementation.

**2. Tokens stay in Kotlin (R15-3).** Dart buys by `(productId, offerId)`. Kotlin keeps the details Play last returned and picks the offer's token itself. A purchase reaches Dart as four plain facts:

```dart
class PurchaseMsg {
  PurchaseMsg({
    required this.productId,
    required this.pending,
    required this.autoRenewing,
    required this.purchaseTimeMs,
  });
```

A test reads the generated Dart classes and fails if any field is named like a token, a signature, an order or an account. That test is reused by Task 8.

**3. The checks, in order.** A purchase is dropped if its signature fails (a check that throws counts as failed), if it names neither product, or if it is neither purchased nor pending. Each purchased one that is not yet acknowledged is **acknowledged**, because Google Play refunds a subscription that is not acknowledged within three days. A pending one is reported and never acknowledged. So everything Dart receives is verified, and `pending: false` means "a verified purchased one", the only kind that may mark "a purchase was seen".

**4. The signature check is a few lines of the standard library:**

```kotlin
val verifier = Signature.getInstance("SHA1withRSA")
verifier.initVerify(publicKey)
verifier.update(originalJson.toByteArray(Charsets.UTF_8))
verifier.verify(Base64.getDecoder().decode(signature))
```

Any failure is false and never an exception. The key is the app's Play licence public key; until the owner has it (Task 17) it is a placeholder that parses as no key at all, so a build with it verifies nothing.

**5. One buy at a time**, with the slot taken before Play's details are even asked for, so a second tap during that lookup answers "busy". If the activity goes away while a buy waits, the buy fails with `no-activity`.

### Where it lives

- `app/pigeons/billing_api.dart` and its generated code.
- `app/android/app/src/main/kotlin/app/taketray/billing/`: `PlayPort.kt`, `RealPlayPort.kt`, `BillingHostApiImpl.kt`, `PurchaseCheck.kt`, `PlayLicenceKey.kt`.
- `app/android/app/src/test/kotlin/app/taketray/billing/`.

### Try it yourself

Run `cd app && ../tool/test_android -ProbolectricSdks=35 --tests 'app.taketray.billing.*'`. Make the bridge report unverified purchases (`val verified = purchases`) and see the bad-signature test fail with the count in its message. After every test an `@After` scan reads the log and fails on a token, a JSON brace or an order-ID prefix.

### Decisions

D-229. What cannot be proven without a phone (the real client's connection sharing, a reconnect on launch and the mapping of a real purchase) is listed in D-229 and checked in Task 18.

## Task 5: The Dart bridge and one provider

### What we built

`BillingBridge`, the Dart side of the contract in TakeTray's own types, and **one** kept-alive provider, `entitlementControllerProvider`, that every screen reads.

### Why TakeTray needs it

A person must see the right answer **before** Play replies, **offline**, and **at the moment the week ends**, without restarting the app. One object holds that.

### Key ideas

**1. A provisional answer first.** At start the controller touches the clock, reads the last known plan, and answers at once with `entitlementOf(play: null)`. Then it asks Play in the background. So a person who paid is unlocked from the first frame ("Never lock a payer" below).

**2. When Play is asked.** At start, on every resume, on every change Kotlin reports, after a buy, and when a debug switch asks. **One check runs at a time**; a request during a check costs exactly one more pass afterwards, never two. Three resumes during a check are two queries, not four, and a test counts them.

**3. The week ends by itself.** Each answer whose week is still on arms a `Timer` at the week's end. When it fires the entitlement is worked out again, with no query and no write, so the lock arrives at the end instant. The timer is cancelled with the controller; a test that pumps the whole app has to dispose the container or a timer is left pending (this bit two older tests).

**4. Buying hands its answer over.** `apply(answer)` takes a buy's or a restore's list as Play's answer, shows it at once, records it, and then asks Play for the full list. An `ok` answer with nothing in it changes nothing (a buy that bought nothing), and a check whose query began before the latest apply is set aside, so a late "nothing" cannot undo a purchase.

**5. A payment that completes later.** When a check moves `pending` to `active`, a one-shot stream `pendingCompleted` fires, so the app can say "Your subscription is active" (Task 12).

**6. Waiting a little for Play, never long.** `afterFirstCheck` answers at once if the entitlement is confirmed, and otherwise waits for the session's first check, **at most three seconds**:

```dart
if (first != null && !first.isCompleted) {
  await first.future.timeout(limit, onTimeout: () => ...);
}
```

The gate uses it ("One gate, many doors").

**7. The practice guide stays unlocked and untouched.** The practice container overrides the controller with `PracticeEntitlement`, which asks Play nothing, arms no timer and writes nothing, and the billing bridge with a stand-in that refuses everything. While a practice run lasts, the real controller only notes that a check is due and does it when the run ends. Phase 14's byte-for-byte isolation tests stay green.

### Where it lives

- `app/lib/platform/billing_bridge.dart`.
- `app/lib/features/subscription/view_models/entitlement_controller.dart`.
- `app/lib/features/practice_guide/practice_scope.dart`, `practice_stand_ins.dart`.
- `app/test/support/fake_billing_bridge.dart`, `fixed_entitlement.dart`.

### Try it yourself

Run `cd app && ../tool/flutter test test/features/subscription/entitlement_controller_test.dart`. Make an error answer from Play count as an empty list, and see "Play unavailable on resume keeps the last known plan" turn `active` into `lapsed`. That mutant is exactly the bug that would lock a payer on a bad network.

### Decisions

D-230 (and "Amended by D-230" on D-219's practice overrides).

## Task 6: A fake Google Play for TakeTray Dev

### What we built

TakeTray Dev (`app.taketray.dev`) never talks to Google Play. It always answers from a **fake Google Play** that exists only in the debug build, with a group of switches at the bottom of Settings ("Fake Google Play · TakeTray Dev only") and the same switches reachable by Patrol through a debug channel. And a proof that **none of it is in the release app**.

### Why TakeTray needs it

You cannot buy with a Dev app (it is not a Play listing) and you should not spend real money while testing every state. The fake lets the owner and the Patrol flows set what the person owns, a pending payment, renewing or cancelled, which launch offers are offered, whether Play is reachable and how the next Subscribe ends. It also moves the free week: start again now, ends tomorrow, ended.

### Key ideas

**1. The seam pays off.** The fake is just another `PlayPort`, plus a `PurchaseCheck` that trusts its own purchases. `MainActivity` picks it through one line, and `DebugHooks.billing` is a function that returns the fake in the debug source set and `null` in release and profile:

```kotlin
val debugBilling = DebugHooks.billing(this)
...
debugBilling?.port ?: PlayBilling.shared(this).port,
debugBilling?.check ?: SignatureCheck(PlayLicenceKey.BASE64),
```

**2. Gone from release, and proved.** The Dart group is built only `if (kDebugMode)`, which the compiler removes from a release. `tool/check_release_permissions` now looks for the fake's names in the release **dex** (the Kotlin side: `FakeGooglePlay`, `DebugBillingHooks`, `TrustingCheck`, `test_billing`) **and** in the release Dart snapshot, `libapp.so` for each phone architecture (`test_billing`, "Fake Google Play"). A scan that finds nothing is not trusted: it first looks for a name that must be there (`BillingHostApi`), so a changed file layout makes it fail, not pass quietly. See "A fake shop for the debug build".

**3. A switch is all or nothing.** Setting a switch validates every field before it writes any, so a bad argument changes nothing. Each row applies at once and then asks the controller to check again, which is how a new free-week start is read and its end timer re-armed.

**4. Not drawn until it knows.** The group renders nothing until the debug channel answers, so the existing Settings goldens did not change.

### Where it lives

- `app/android/app/src/debug/kotlin/app/taketray/`: `FakeGooglePlay.kt`, `DebugBillingHooks.kt`, `DebugHooks.kt`.
- `app/lib/features/subscription/debug/`.
- `tool/check_release_permissions`.

### Try it yourself

Move `TrustingCheck` into `src/main` and use it; the release check fails naming it in the release's mapping. Remove the `kDebugMode` guard in `settings_screen.dart`; the check fails with the debug strings found in all three architectures. Misspell the probe name; it fails because it cannot find the probe.

### Decisions

D-231 (and "Amended by D-231" on D-77's list of debug-only code).

## Task 7: The plan card, the day bar and a busy button

### What we built

Four pieces of the design system (`packages/taketray_ui`): `TtPlanCard` (and a skeleton, and `TtPlanGroup` that makes the cards a radio group), `TtDayBar`, `TtTagPill`, and a `busy` state for `TtButton`. Each has goldens in light and dark, at normal and 2x text, and an entry in the Widgetbook catalogue.

### Why TakeTray needs it

The design's hub 41 to 43 have shapes no existing component draws: a card with a name, a struck price, a price and a period; seven bars for the days; a small "Launch offer" tag.

### Key ideas

**1. Accessibility is the contract.** A plan card is one node: a button that is `checked`, in a mutually exclusive group, with the design's full label ("Yearly, … a year, save …, billed once a year"). The struck-out price is **not** in what a screen reader hears (a test checks the semantics tree), because it is a price nobody pays. The group is a radio group; Flutter has no `aria-busy`, so a busy group is announced as disabled.

**2. A busy button keeps its colours.** While Play's sheet opens, Subscribe shows a spinner and does nothing on tap, but is not greyed out, so the spinner stays visible, as the prototype's does.

**3. A card is 88 dp, not 72.** The prototype's CSS arithmetic gives 88 for a card with a price and a period; 72 is its minimum. The golden check is by eye against the hub.

### Where it lives

- `packages/taketray_ui/lib/src/components/plan_card.dart`, `day_bar.dart`, `tag_pill.dart`, `buttons.dart`.
- `widgetbook/`.

### Try it yourself

Run `cd packages/taketray_ui && ../../tool/flutter test test/components/plan_card_test.dart`. Let the card's strike text into the semantics (`excludeSemantics: false`) and see two tests fail.

### Decisions

D-232.

## Task 8: Terms and Privacy, each claim pinned

### What we built

Two plain pages inside the app, `/terms` and `/privacy`, that Plans and Settings link to. They work offline, change nothing and open no link.

### Why TakeTray needs it

A person who is about to pay should be able to read what they are agreeing to, and what the app does with their data, without leaving the app. The risk with a privacy page is that it says something the code stops doing.

### Key ideas

**1. Every claim has a test that reads the repository.** `legal_claims_test.dart` pins each claim that has code behind it: "No internet" to the manifest (`INTERNET` only with `tools:node="remove"`) and the release check; "Everything stays on your phone" to `allowBackup="false"` and the backup rules; "What TakeTray asks for" to the release check's list of permissions; "No account, no analytics, no ads" to the list of dependencies; "7 days" to `freeWeekLength`; "TakeTray never sees your payment details" to the billing messages (the same scan as Task 4, not a second copy). A change to a permission, a dependency or a billing field means changing the test and the text together.

**2. A review made the Privacy text true (R15-26).** The first draft said "Nothing leaves the phone unless you share a backup file or an error log yourself". The reviewer noticed the app also sends clips to an editor and opens a reference link in the browser. The ruling was to make the claim true, not to soften the feature: the page now lists **every way something leaves the phone because the person started it**. And a new test finds it for good: it scans the Kotlin code for every Android action (`Intent.ACTION_…`), sorts each as inward, system or outward, and requires each outward one to be named in the page. Adding a new outward intent fails the test until the page says so.

**3. No price anywhere.** The pages say "Prices are set in Google Play." A test fails on a currency symbol, a `$` before a digit or a currency code before a number in any Dart or l10n file.

**4. Phase 11 will reuse this text** for the Play listing and the website, so it is plain and exact, with no price, ready to copy.

### Where it lives

- `app/lib/features/subscription/views/legal_page.dart`, `terms_screen.dart`, `privacy_screen.dart`.
- `app/lib/l10n/app_en.arb` (`terms…`, `privacy…`).
- `app/test/features/subscription/legal_claims_test.dart`.

### Try it yourself

Add a new `Intent.ACTION_SENDTO` to `LinksHostApiImpl.kt`; the claims test fails because the list of outward actions is larger than the page names. Change `allowBackup` to `true`; "Everything stays on your phone" fails.

### Decisions

D-233.

## Task 9: Plans, buying and restoring

### What we built

The Plans screen (hub 41): the two plan cards with the launch offer, "Your subscription includes", **Subscribe**, **Restore purchase**, the fine print, and its states (loading, Google Play unreachable, buying, pending, failed). A buy ends in the "You're subscribed" dialog, or a snack, or an error banner.

### Why TakeTray needs it

It is where a person chooses. Everything about it has to be honest: the price Google will charge, the date of the next payment, what a launch offer actually is.

### Key ideas

**1. Prices come from Play and nowhere else.** `planPricesOf` turns Play's product details (an amount in millionths, a currency code, a billing period, a cycle count) into the text a card shows. `NumberFormat.simpleCurrency` writes it in the app's language, with no decimals when the amount is whole. "About ₹75 a month" is the yearly price divided by 12, rounded. Nothing is hard-coded, so a price change in Play Console reaches the app without a release.

**2. What counts as the launch offer (R15-9).** Only an offer named `launch`, with exactly two phases: a finite discounted one of the plan's own period, then the plan's own price forever. Yearly's discount must be one cycle; monthly's cycle count is Play's own and goes into the text. Anything else is ignored and logged by count, and the card shows the regular price. This keeps TakeTray from promising a discount Play does not give.

**3. Offers belong to a product (R15-10).** Eligibility is "never had *that* subscription". A person who once had Monthly may be offered Yearly's launch price and see Monthly at its regular price; each card follows its own product.

**4. A buy cannot be doubled, and nothing is lost.** `subscribe()` moves to the buying phase before its first await, so a second fast tap is `NotStarted`. It hands every `ok` answer to the entitlement controller's `apply` **before** it returns, so a person who leaves Plans while Google's sheet is open still ends up with a plan. A test closes the screen during the buy and checks it.

**5. Two odd answers.** `ITEM_ALREADY_OWNED` makes Plans ask Play again, and close with "Your subscription is active" only if Play does show a plan (R15-22). The success dialog's date is the purchase's own time plus the bought offer's first period (a month or a year in calendar terms; a day the month does not have becomes its last day, R15-21).

**6. A fix a golden found.** The first golden showed "Subscribe for ₹899 for the first ye…" cut off, because the app's font is wider than the prototype's. The button now has `wrapLabel` and takes as many lines as it needs; a review found it still capped at 2x text, so the cap was lifted and tests run 1x, 1.5x, 2x and a very long price on a 360 dp screen.

### Where it lives

- `app/lib/domain/rules/plan_prices.dart`.
- `app/lib/features/subscription/view_models/plans_controller.dart`.
- `app/lib/features/subscription/views/plans_screen.dart`, `subscribed_dialog.dart`, `restore_purchase.dart`.

### Try it yourself

In `plan_prices_test.dart`, accept any two-phase offer as `launch` and see "an offer named otherwise" fail. Make `formatMoney` always use two decimals and see "₹899" turn into "₹899.00".

### Decisions

D-234 (and "Amended by D-234" on D-232).

## Task 10: The read-only gate and the locked sheet

### What we built

`requirePlan(context, LockContext)`, the one call every locked action makes first, and the locked sheet (hub 43) it opens: "Subscribe to tag clips", the reason ("Your free week has ended, so tagging needs a plan"), how many clips wait, a reminder that nothing is lost, **See plans** and **Not now**.

### Why TakeTray needs it

The lock must be the same everywhere and must never lock the wrong person. The design lists the locked actions; real use found more doors to the same act.

### Key ideas

See "One gate, many doors" below for the whole picture. In this task:

- The gate asks `Entitlement.unlocks` and nothing else. A payer who has not been confirmed yet waits for Play's first answer, at most three seconds (F17).
- A **broken read unlocks** (logged by its type): a failure must never lock a payer.
- **One sheet at a time** per navigator: a second locked tap while it is open opens nothing.
- The picker's **New reel** row is gated at the row, before a name is typed, so no one writes a name only to be refused (R15-13).
- **Practice** needs no code: the gate reads the container of its own context, and the practice container is always unlocked.

### Where it lives

- `app/lib/features/subscription/views/require_plan.dart`, `locked_sheet.dart`, `free_note.dart`.
- The screens it is called from: `to_tag_screen.dart`, `tag_player_screen.dart`, `reels_screen.dart`, `reel_detail_screen.dart`, `reel_choosing_dock.dart`, `reel_picker_sheet.dart`, `shooting_mode_section.dart`.
- `app/test/features/subscription/require_plan_test.dart`, `gated_entry_points_test.dart`, `read_only_allows_test.dart`.

### Try it yourself

Make the gate read `state == trial` instead of `unlocks`; three tests fail, among them "start-up, Play held, last known active, week over: a locked action runs, no sheet". Remove the gate from the tag player's `_act`; "the week ends inside the tag player" fails.

### Decisions

D-235.

## Task 11: Settings › Subscription

### What we built

The first group in Settings, "Free week and plans" (or "TakeTray subscription" with a plan), with a line for each state ("Free week · 4 days left", "Yearly · renews automatically", "Read-only · free week ended", "Payment pending"…). It opens the Subscription page (hub 44): the state card, **See plans** or **Manage in Google Play**, **Restore purchase**, Terms and Privacy and the cancel note.

### Why TakeTray needs it

A person must be able to see, any time, what they have and how to change it, outside the moments the app picks.

### Key ideas

**1. Days left come from the local day.** The row and the page read `localDayProvider`, so the count moves at local midnight without a restart. A test moves the day. Tests use dates counted from the week's end, not spelled-out dates, so they hold in any time zone.

**2. Manage in Google Play opens the right page (R15-23).** With a plan the address carries the product and the release package, so Google's page opens on that subscription; without one, the general page. It goes through the existing link opener, so there is no new Kotlin. The package name is a constant, because TakeTray Dev cannot buy.

**3. Whole-screen goldens must not cut the last group.** Adding a group made the stored Settings pictures too short, cutting off About. A review found it. The fix raised the picture heights, and a new guard, `expectContentFitsView`, fails whenever a whole-screen golden's content is taller than its view, so a future group cannot hide silently.

### Where it lives

- `app/lib/features/settings/views/settings_rows/subscription_group.dart`.
- `app/lib/features/subscription/views/subscription_screen.dart`, `plan_text.dart`.
- `app/test/support/fits_view.dart`.

### Try it yourself

Set `playPackage` to the Dev package in `subscription_screen.dart`; five tests about the link fail. Always show the "Google Play subscriptions" row; ten tests fail.

### Decisions

D-236 (and "Amended by D-236" on D-148).

## Task 12: The free-week moments and the banners

### What we built

The moments the design allows, and no others:

- **The free-week sheet**, shown once, when the person leaves the tag player after tagging at least one clip ("You're on your free week", the day, what comes after, no card needed).
- **A banner on Reels** on the last two days ("Your free week ends tomorrow", "today" on the end day).
- **Plans once** at the first look after the week has ended.
- **The Read-only banners** on Reels and To tag after the week or a plan.
- **A snack** and Plans closing when a pending payment completes.

### Why TakeTray needs it

The design's anti-goal is a dark pattern: nothing beyond the listed moments, no hidden way out. So each moment is once-only, waits for a calm place, and is proven not to fire in the wrong one.

### Key ideas

**1. One host, in the app's builder.** `SubscriptionMomentsHost` decides whether a moment may show: the screen is a tab root, no popup is open, onboarding is done, no practice run is open. The sheet waits one frame after the screen changes, because a sheet pushed in the same frame as a page change was taken away with the page and spent its once-only flag.

**2. The flag is spent when the moment closes, not when it opens.** A kill while the sheet is open shows it again next time. Plans-once is marked when its route is pushed.

**3. A payer never sees "Read-only" before Play answers (R15-27).** A review pointed out that the banners could flash for a payer on a slow start. The banners show only for a **confirmed** entitlement. The cost: a read-only person sees the banner up to three seconds later. The locked sheet still explains for a person who is permanently offline.

**4. A location that follows a push.** The router's `currentConfiguration.uri` does not change when a page is pushed (it was a Phase 14 finding too), so the host reads `GoRouter.state.uri`, which does.

**5. An honest TDD note.** The implementer wrote this task's code before its tests, which is not the order asked. The review found three guards that no test covered (onboarding, the tab-root check, Plans already open) and the missing banner rule. The fix round wrote each test red first against a mutant that removed the guard. The task's report says so.

### Where it lives

- `app/lib/features/subscription/view_models/free_week_moments.dart`.
- `app/lib/features/subscription/views/subscription_moments_host.dart`, `free_week_sheet.dart`, `plan_banners.dart`.
- `app/lib/app.dart`.

### Try it yourself

In `free_week_moments_test.dart`, make `sessionEnded` count skips as tagged and see "a session that tags nothing (only skips): no sheet" fail. Show Plans-once on `lapsed` too; "lapsed or pending at the end: no Plans-once" fails.

### Decisions

D-237.

## Task 13: The day-before reminder

### What we built

A notification on the **Reminders** channel the day before the free week ends ("Your free week ends tomorrow"), with **See plans**. It is an inexact alarm like the other reminders, set from Kotlin, so it fires when the app is closed.

### Why TakeTray needs it

The design promises it ("We'll remind you the day before it ends"), and a person who is not opening the app would otherwise meet the end by surprise.

### Key ideas

**1. The mirror.** Kotlin cannot work out the week itself (it has no billing), so Dart writes the week's end into the background copy it already keeps (`freeWeekEndsAtMs`). It writes the end only in the trial state: a plan, a pending payment or an over week writes nothing. A missing stored start writes nothing too, or the copy would change on every write before the first start.

**2. Once per week end.** `freeWeekPostedFor` records which end the reminder was posted for. A refund within the week reads `trial` again with the same end, and the mark stays, so it is still once. The receiver posts only if the mirror still names that end and the end has not passed.

**3. An overdue reminder is the banner's job.** Like "Still shooting?", the app's own write never arms an alarm whose 10:00 has passed, because the Reels banner already says it. The boot, update, clock and zone receivers still post a missed one while the week is on.

**4. A known gap (R15-28).** A plan bought outside the app (say on another device) while the app is closed can still let the reminder post once, because Kotlin cannot ask Google Play. The app corrects it on its next start. It is parked in `docs/later.md`.

**5. The channel's description grew** to name the new reminder, and **See plans** opens TakeTray at Plans through a new launch action.

### Where it lives

- Kotlin: `ReminderScheduler.kt`, `ReminderReceiver.kt`, `Notifier.kt`, `BackgroundStateStore.kt`, `LaunchActions.kt`.
- Dart: `app/lib/data/background/background_sync.dart`, `pigeons/background_api.dart`.

### Try it yourself

Run `cd app && ../tool/test_android --tests '*ReminderReceiverTest'`. Remove the mark-before-post step; "the alarm posts once, marking first" fails.

### Decisions

D-238 (and "Amended by D-238" on D-105 and D-107).

## Task 14: Signing for Play

### What we built

Release signing from a git-ignored `app/android/key.properties`, a rule for the version code, a script that builds the upload bundle (`tool/build_release_bundle`), and a guard that fails while the Play licence key is still the placeholder.

### Why TakeTray needs it

Play accepts an **app bundle** (an `.aab`) signed with an **upload key**. Until now a release was signed with the debug key, which would be a disaster to upload. And the licence key placeholder verifies nothing, so a bundle with it would unlock no payer.

### Key ideas

See "Signing for Play" below. In this task: a release build fails in Gradle's `preReleaseBuild` unless the key file is there, naming the file and the missing field but never a value; `tool/check_release_permissions` signs its one APK with the debug key through a variable only it sets, and Gradle refuses that variable for a bundle.

### Where it lives

- `app/android/app/build.gradle.kts`, `tool/build_release_bundle`, `tool/check_release_permissions`.
- `tool/test/build_release_bundle_test.dart`, `tool/android_test/release_signing_test.dart`.

### Try it yourself

Run `tool/build_release_bundle` with no `key.properties`: it fails with the message. Run `tool/check_release_permissions` with no variable: it ends "RELEASE CHECK FAILED: the Play licence key is still the placeholder". With `TAKETRAY_ALLOW_PLACEHOLDER_KEY=1` it only warns.

### Decisions

D-239.

## Task 15: The Patrol flows

### What we built

Seven on-device flows in `patrol_test/subscription_test.dart`, driving TakeTray Dev's fake Google Play: the first tagging session brings the free-week sheet once; the week ends and Plans opens once, then each gate; Subscribe on the fake; a pending payment, then completed; Restore with and without a plan; Google Play unreachable; the day-before reminder opens Plans. The older Patrol files changed a little (the six plan keys in their first-launch lists, and settings rows scrolled into view).

### Why TakeTray needs it

The phone is where gestures, notifications and the real Android time meet the code. The flows are written now, **with no phone**, so the first S24 run is a check of the flows themselves and of the app together.

### Key ideas

**1. Written and guarded without a device.** Source tests check that each flow's title is the plan's, that the clean-up runs after a failure, that the fake is put back, and that the week is moved before a resume.

**2. Safe on a real phone.** The flows create their own test videos and one reel, delete them, and tap only TakeTray's own notification, found by its exact title. The notification's **See plans** button is not tapped (its words are not only TakeTray's, and the shade rule is to touch only TakeTray's own text); the body sends the same launch action.

**3. Honest about what is unverified.** The finders (the Subscribe button, the Settings reveal) are reasoned from the source. "Opening Google Play…" is on screen for only 400 ms on the fake. The first S24 run is their first check.

### Where it lives

- `app/patrol_test/subscription_test.dart`, `app/patrol_test/support/test_billing.dart`.
- `app/test/patrol_support/`.

### Try it yourself

Run `cd app && ../tool/flutter test test/patrol_support`. To compile the flows with no phone, run `tool/patrol build android`. The on-device run is in `docs/dev-setup.md` ("Phase 15 check") and is the controller's.

### Decisions

D-240 (and "Amended by D-240" on D-224's flow list).

## Paying without a server

TakeTray has no server. So what can the phone know about a payment, and what can it not?

- **It can ask Google Play**, through the Play Store app, what the person owns now. That answer is signed. The phone checks the signature with the app's Play licence **public** key (the key is public, so it is committed in the repository).
- **It cannot** ask whether a purchase was refunded last week if Play cannot be reached, or stop someone who is determined to get round a check on their own phone. The owner accepted that for v1: a client-side check will not stop a rooted phone, and a server is out of scope (D-170).
- **It never sees** a card, an account or an order. Tokens stay in Kotlin, the bridge's messages carry four plain facts, and a test reads the generated classes to keep it so.

### Two products, not one

There are two subscriptions, `taketray_monthly` and `taketray_yearly`, each with one base plan and one launch offer. The reason is in the design: with no server, the app only sees a purchase's **product ID**. It cannot see which base plan of a product was bought, so two plans in one product could not be told apart. Two products also let a person who has had one still be offered the other's launch offer (R15-10).

### What Play tells you, and when

Play's answers have **four moods**: a plan (renewing or not), a payment waiting, nothing, and "can't answer". The last is not the same as nothing. If the code treated "can't answer" as "nothing", every bad network would lock every payer. So each call has a status, and only an `ok` answer can say "nothing" (Task 5's controller and its test "Play unavailable on resume keeps the last known plan").

### The checks that must happen

1. **Verify the signature**, or drop the purchase.
2. **Acknowledge** it, or Google refunds it after three days.
3. **Remember** the last plan Google confirmed, with the time of the check, for the days Play cannot be asked.
4. **Never log** a token, an order, a signature or an account: logs say states, product names, response codes and counts (D-10).

## A clock you can't wind back

The free week is measured from a stored start. A phone's clock belongs to the person, so a cheap trick is to set it back and get days for free. The defence is small. The app stores `latestSeenAt`, the largest "now" it has ever seen, and uses **`max(now, latestSeenAt)`** for every clock decision. Moving the clock back changes nothing. A test writes the two cases down: "the clock moved back a month" and "the clock moved forward then back".

The cost is spelled out in D-227, and a test pins it on purpose: a person who sets the clock **forward**, opens TakeTray, and sets it back finds the week ended. Nothing short of a reinstall restarts it. That is a price the owner chose to pay rather than build a server. It is also in `docs/later.md` ("Phase 15") as a note.

Two smaller points belong with it. The clock is touched on every start and resume (that is when `latestSeenAt` moves, and why a resume emits once), and the touch is one transaction. And the week itself is exactly 168 hours: across a clock change it is a day and an hour of wall clock, or less, which the day count (local dates) hides from the person.

## Never lock a payer

This is the rule the design cares about most, and it appears in five places.

1. **The provisional entitlement.** Before Play has answered, the controller shows what it knows: a last known `active` or `cancelled` plan stands in **of any age**. A person who paid a year ago and has been offline since is still unlocked.
2. **The pending window.** A last known `pending` plan stands in for seven days, not for ever. After that the clock decides, so a payment that never completed does not unlock for ever.
3. **Waiting for Play, but not long.** The gate waits at most three seconds for Play's first answer when what it has is locked and unconfirmed (`afterFirstCheck`). The banners wait for a confirmed entitlement before they say "Read-only" (R15-27).
4. **A broken read unlocks.** If the entitlement cannot be read, the gate lets the action run and logs the error's type.
5. **An error is not "nothing".** "Play unreachable" keeps what the controller has and records nothing.

The cost of leaning this way is small and named: a refund while the person is offline keeps them unlocked until the next successful check, and a plan bought elsewhere while the app is closed can still let the reminder post once (R15-28).

Each of these has a test with a mutant that removes it, and the anti-goal is in the review checklist: **a paying person never meets a lock**.

## One gate, many doors

The design lists the actions a plan unlocks. Real use found more doors to the same act, and the week can end while an action is in progress. So the phase decided the list (R15-13) and proved it twice, in both directions.

### What is locked

Start tagging and a tile tap, Tag scene, choosing's Tag and Skip, Skip all, every chip and Skip inside the tag player, Add videos (To tag and a reel), Add earlier videos (menu and the Shooting card), Add photos, Edit video, Add more clips, Copy to VN folder and New reel (Reels, the tag player and the reel picker). Each calls the same function:

```dart
Future<bool> requirePlan(BuildContext context, LockContext lock) async {
  final container = ProviderScope.containerOf(context, listen: false);
  ...
  if (entitlement.unlocks) return true;
  ...
}
```

It answers true when the entitlement unlocks; otherwise it opens the locked sheet once and answers false, and the action does nothing else.

### What is never locked

Watching clips, opening reels, **Shooting mode** (it keeps collecting), **Done editing** (it removes VN copies), deleting and removing, export and import, references, the status menu, Settings, Skipped's Restore, moving and adding clips between existing reels, and Share. The share screen's **New reel** (it runs in its own engine, which has no billing) is parked in `docs/later.md` for the owner.

### The tests, in both directions

1. **Each door is locked.** `gated_entry_points_test.dart` opens every door with the week ended and checks the sheet shows, with the right words, and that **nothing happened behind it**.
2. **Each open door stays open.** `read_only_allows_test.dart` runs the open actions with the week ended and checks they work.
3. **A source scan pins the list itself.** It reads the `requirePlan(…)` calls in the code, file by file, and checks they are exactly the list, and that none of the open screens' files calls the gate at all. Adding a call, or removing one, fails the test until the list and the doc are changed together. It also holds the promise of the Terms page: the lock never hides or deletes anything and never stops an export.
4. **Mutants prove the tests are real.** Remove one gate line and one named test fails; the table in Task 10's report lists nine.

### The same act through another door

R15-13 adds doors the design did not name: the tag player's chips and New reel (reachable if the week ends while the player is open), the picker's New reel row and the reel page's Add more clips. They share code with a named door, but a test of the named door would not catch a missing call in the shared-code twin. Each has its own test.

## A fake shop for the debug build

TakeTray Dev needs to be able to be in every state, and the release app must not be able to be in any of them but the real one. The pieces:

- **The seam.** `PlayPort` is an interface; the real one talks to Google, the fake one keeps its state in the debug app's own data. Neither knows about the other.
- **`src/debug`.** Android's build puts a file in `src/debug/kotlin` only into debug builds. `DebugHooks.billing` exists in three copies (debug, release, profile); only the debug one returns the fake, and release and profile return `null`. `FakeGooglePlay`, `DebugBillingHooks` and `TrustingCheck` are only in `src/debug`.
- **`kDebugMode` in Dart.** The group of switches in Settings is `if (kDebugMode) DebugBillingGroup()`. Flutter removes it from release at compile time, together with the debug channel name.
- **The proof.** `tool/check_release_permissions` unpacks the release APK and looks for the forbidden names in every Kotlin `classes*.dex` and in the Dart snapshot (`libapp.so`, once per architecture). Before it trusts "nothing found", it looks for a name that must exist (`BillingHostApi`); if the probe is missing the scan fails, because it could not have found anything. Three real mutants (the trusting check in main, the guard removed, the probe misspelled) each failed the check, and each message named what it found.

## Signing for Play

Four ideas, small but easy to get wrong.

**An upload key, not the release key.** Google keeps the key that signs what is sent to phones (Play App Signing). The owner keeps an **upload key** and signs the bundle with it. If the upload key is lost, Google can reset it; if it were the signing key, the app could not be updated. So the key goes outside the repository, `app/android/key.properties` is git-ignored, and `tool/test/build_release_bundle_test.dart` fails if a key file could ever be committed.

**A release without a key fails, early.** The check runs in `preReleaseBuild`, not at configuration time, so debug builds, the Kotlin tests and Patrol need no key. The message names the file and any missing field, never a value:

```kotlin
"app/android/key.properties is missing: ${missing.joinToString(", ")}. " +
    "It needs storeFile, storePassword, keyAlias and keyPassword; " +
```

**A version code that only goes up.** `version: 1.0.0+N` in `pubspec.yaml`: `N` is the version code. Play refuses a code it has seen, so `N` is the last uploaded code plus one, raised in its own commit before each upload.

**The licence key.** The real key is public, so it is committed. Until it is there, `PlayLicenceKey.BASE64` is the placeholder, and a build with it unlocks no one. `tool/build_release_bundle` refuses it (the first upload before Play gives the key passes `--placeholder-key-ok`), and `tool/check_release_permissions` fails on it unless `TAKETRAY_ALLOW_PLACEHOLDER_KEY=1` turns that one failure into a warning. The check looks for the placeholder's **full name**, so after the real key is in, a leftover prefix does not fail a good build (F14). There is a second reason for two uploads (R15-18): Play allows subscription products only after a bundle with billing is uploaded, and the licence key comes from the Play Console after that.

**Never a debug-signed bundle.** The one APK that `tool/check_release_permissions` builds is signed with the debug key because it only reads that APK's manifest and code. A variable that only the script sets allows it; Gradle refuses the variable for a bundle (even if it is left in the owner's shell), and `tool/build_release_bundle` removes it from its environment and checks the finished bundle with `keytool`. A real Gradle test, pointed at a made-up `key.properties` in a temporary folder (never the owner's), proves the key-present path: the upload signing config is used, and each missing field is named.

## What the phase leaves you with

- **One answer to "what do you have?"**: a pure function that every screen, the lock and the background reminder read, with a table of tests, and a controller that is right before Play answers, offline and at the instant the week ends.
- **A bridge to Google Play that keeps secrets.** Tokens, order IDs and signatures never leave Kotlin, every purchase is verified and acknowledged, and the Dart side sees four plain facts.
- **A fake Google Play for TakeTray Dev**, with switches in Settings and a debug channel for Patrol, and a release check that proves none of it is in the release app.
- **The screens:** Plans, the locked sheet, Settings › Subscription, the free-week sheet, the banners, Terms and Privacy; each state a golden in light and dark.
- **A lock that cannot hide anything.** One gate, a list proven in both directions, and a promise (nothing is deleted or hidden, Shooting mode keeps collecting, exports always work) that a test enforces.
- **No price in the app.** Every price is Google Play's own.
- **No new permission but `BILLING`**, and still no `INTERNET`.
- **Release signing and a licence-key guard**, so a debug-signed or placeholder bundle cannot go to Play by mistake.
- **A reminder the day before**, on the existing Reminders channel.
- **Flows for a phone nobody had yet.** The Patrol flows are written and guarded; their first real run is Task 18.
- **What is left for a person to judge** is a numbered list, "Phase 15 check" in `docs/dev-setup.md`, to be answered by number on the S24, then the real-purchase checks from the testing track, and the parked items in `docs/later.md` ("Phase 15" and "Parked Minors of the Phase 15 reviews"). The Play hand-off (Task 17: the upload key, the first upload, the products and the licence key) and the S24 check (Task 18) are still to come, and Phases 13 and 14 are still unproven on the phone, so nothing here is claimed proven on a device.
