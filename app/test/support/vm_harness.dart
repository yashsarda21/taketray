import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/core/clock.dart';
import 'package:taketray/data/database/app_database.dart';
import 'package:taketray/data/database/connection.dart';
import 'package:taketray/data/media/thumbnail_cache.dart';
import 'package:taketray/features/onboarding/view_models/onboarding_controller.dart';
import 'package:taketray/features/subscription/view_models/free_week_moments.dart';
import 'package:taketray/platform/background_bridge.dart';
import 'package:taketray/platform/billing_bridge.dart';
import 'package:taketray/platform/copy_bridge.dart';
import 'package:taketray/platform/editors_bridge.dart';
import 'package:taketray/platform/files_bridge.dart';
import 'package:taketray/platform/links_bridge.dart';
import 'package:taketray/platform/media_bridge.dart';

import '../data/media/media_harness.dart';
import 'fake_background_bridge.dart';
import 'fake_billing_bridge.dart';
import 'fake_copy_bridge.dart';
import 'fake_editors_bridge.dart';
import 'fake_files_bridge.dart';
import 'fake_links_bridge.dart';
import 'fixed_moments.dart';
import 'fixed_onboarding.dart';

export '../data/media/media_harness.dart';

/// A [MediaHarness] (fresh in-memory database, [RecordingBridge], fixed
/// clock) plus a [ProviderContainer] whose database, bridges and clock are the
/// harness's, so the view models and `harness.store(...)` see the same data.
/// The background bridge is a [FakeBackgroundBridge] ([background]), so the
/// app's background copy (D-106) never reaches a phone channel; the editors
/// and copy bridges are a [FakeEditorsBridge] ([editors]) and a
/// [FakeCopyBridge] ([copy]), for the same reason (Phase 8). The billing
/// bridge is a [FakeBillingBridge] ([billing]) with no purchases (Phase 15).
///
/// Those two fakes are strict: a view model or hook that calls a bridge
/// method nobody expected throws a `StateError` (the editors bridge answers
/// nothing, the copy bridge only `current`, which the reel delete, the app
/// start and the copy job controller read), and the test fails at its end
/// even if the caller swallowed the error. A test that means to use them
/// says so: `h.editors.allow({'deleteCopies'})`, `h.copy.allowAll()`.
///
/// [appOverrides] put an onboarded phone into the app (a
/// [FixedOnboarding.onboarded]), so the app opens on Reels as it did before
/// onboarding existed (D-136); [onboarding] makes a different controller for
/// a test of first launch.
///
/// `database` replaces the fresh in-memory database (a logged one, say).
///
/// The container is disposed when the test ends.
class VmHarness {
  VmHarness({
    DateTime? now,
    RecordingBridge? bridge,
    FakeBackgroundBridge? background,
    OnboardingController Function()? onboarding,
    AppDatabase? database,
    FreeWeekMoments Function()? moments,
  }) : media = MediaHarness(
         now: now,
         bridge: bridge,
         background: background,
         database: database,
       ),
       moments = moments ?? FixedMoments.new,
       onboarding = onboarding ?? FixedOnboarding.onboarded {
    container = ProviderContainer.test(overrides: overrides);
    editors.allowOnly(const {});
    copy.allowOnly(const {'current'});
    addTearDown(() {
      expect(
        editors.unexpected,
        isEmpty,
        reason: 'an editors bridge call nobody allowed',
      );
      expect(
        copy.unexpected,
        isEmpty,
        reason: 'a copy bridge call nobody allowed',
      );
    });
  }

  final MediaHarness media;

  /// The background bridge in the overrides: the harness's own.
  FakeBackgroundBridge get background => media.background;
  late final ProviderContainer container;

  RecordingBridge get bridge => media.bridge;

  /// The editors bridge in the overrides.
  final FakeEditorsBridge editors = FakeEditorsBridge();

  /// The copy bridge in the overrides.
  final FakeCopyBridge copy = FakeCopyBridge();

  /// The files bridge in the overrides (Phase 10B: the app version in
  /// Settings).
  final FakeFilesBridge files = FakeFilesBridge();

  /// The links bridge in the overrides (Phase 9A: opening a reference).
  final FakeLinksBridge links = FakeLinksBridge();

  /// The billing bridge in the overrides (Phase 15): Google Play with the
  /// launch products and no purchases, so a fresh harness is in its free
  /// week, unlocked.
  final FakeBillingBridge billing = FakeBillingBridge();

  /// Makes the onboarding controller of [appOverrides], once per container.
  final OnboardingController Function() onboarding;

  /// Makes the free-week moments of [appOverrides]: both once-only moments
  /// done unless the test is about them (D-237), which passes
  /// `FreeWeekMoments.new`.
  final FreeWeekMoments Function() moments;

  /// The overrides that put the harness's database, bridge and clock into any
  /// container or `ProviderScope`.
  late final List<Override> overrides = [
    appDatabaseProvider.overrideWithValue(media.db),
    mediaBridgeProvider.overrideWithValue(media.bridge),
    backgroundBridgeProvider.overrideWithValue(background),
    editorsBridgeProvider.overrideWithValue(editors),
    copyBridgeProvider.overrideWithValue(copy),
    filesBridgeProvider.overrideWithValue(files),
    linksBridgeProvider.overrideWithValue(links),
    billingBridgeProvider.overrideWithValue(billing),
    clockProvider.overrideWithValue(media.clock),
  ];

  /// [overrides] plus a thumbnail cache on a folder that does not exist
  /// (pruning it is a no-op), for tests that run the whole app: its start
  /// prunes the cache, and the real folder comes from a platform channel.
  /// The onboarding controller is [onboarding]'s (onboarded unless the test
  /// says otherwise), so the app does not open on the welcome.
  late final List<Override> appOverrides = [
    ...overrides,
    thumbnailCacheProvider.overrideWith(
      (ref) async => ThumbnailCache(media.bridge, Directory('/nonexistent')),
    ),
    onboardingControllerProvider.overrideWith(onboarding),
    // Both once-only moments count as done: the whole-app tests see no
    // free-week sheet and no Plans (F10, D-237).
    freeWeekMomentsProvider.overrideWith(moments),
  ];
}
