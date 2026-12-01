import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/data/repositories/phone_state_repository.dart';
import 'package:taketray/domain/models/media.dart';
import 'package:taketray/features/practice_guide/practice_stand_ins.dart';
import 'package:taketray/features/shooting_mode/view_models/shooting_mode_controller.dart';
import 'package:taketray/platform/background_bridge.dart';

import '../../support/fake_media_bridge.dart';
import '../../support/vm_harness.dart';

/// A phone state whose turning on waits for [gate].
class _SlowOn extends PhoneStateRepository {
  _SlowOn(VmHarness h, this.gate) : super(h.media.db, h.media.clock);

  final Completer<void> gate;

  @override
  Future<ShootingState> turnShootingOn(
    Map<String, VolumeBaseline> baselines,
  ) async {
    await gate.future;
    return await super.turnShootingOn(baselines);
  }
}

/// The practice Shooting mode switch's override (Phase 14, D-219, T11-M):
/// it stores Shooting mode and does nothing else. A phone that would be
/// asked for media access and for the notification permission is not asked,
/// no volume is read and no scan runs; the real switch does all of that on
/// the same phone, so the test is not vacuous.
void main() {
  late VmHarness h;

  setUp(() {
    h = VmHarness();
    h.bridge
      ..put([fakeVideo(id: 1, generation: 5)])
      ..access = const MediaAccess(
        level: MediaAccessLevel.denied,
        canAskAgain: true,
        sdkInt: 34,
      );
    h.background.access = const NotificationAccess(
      granted: false,
      canAsk: true,
      sdkInt: 34,
    );
  });

  // ignore: avoid_positional_boolean_parameters, a test helper
  ProviderContainer phoneWith(bool practice) => ProviderContainer.test(
    overrides: [
      ...h.overrides,
      if (practice)
        shootingModeControllerProvider.overrideWith(
          PracticeShootingModeController.new,
        ),
    ],
  );

  test('the real switch, on this phone, asks for access, reads the volumes '
      'and asks for notifications (the control)', () async {
    final c = phoneWith(false)
      ..listen(shootingModeControllerProvider, (_, _) {});

    await c.read(shootingModeControllerProvider.notifier).setOn(true);
    await settle();

    expect(h.bridge.count('requestAccess'), 1);
    expect(h.bridge.count('volumes'), 1);
    expect(h.background.calls, isNotEmpty);
  });

  test('the practice switch turns Shooting mode on and off in its own '
      'database and touches no bridge', () async {
    final c = phoneWith(true)
      ..listen(shootingModeControllerProvider, (_, _) {});
    final switchOn = c.read(shootingModeControllerProvider.notifier);
    final before = [...h.bridge.calls];

    await switchOn.setOn(true);
    await settle();

    final on = await h.media.phoneState.loadShooting();
    expect(on.on, isTrue);
    expect(on.baselines, isEmpty);
    expect(
      h.bridge.calls,
      before,
      reason: 'no access ask, volume read or scan',
    );
    expect(h.bridge.count('requestAccess'), 0);
    expect(h.background.calls, isEmpty, reason: 'no notification ask');

    await switchOn.setOn(false);
    await settle();

    expect((await h.media.phoneState.loadShooting()).on, isFalse);
    expect(h.bridge.calls, before);
    expect(h.background.calls, isEmpty);
  });

  test('quick taps run one after another: the last one decides', () async {
    final c = phoneWith(true)
      ..listen(shootingModeControllerProvider, (_, _) {});
    final switchOn = c.read(shootingModeControllerProvider.notifier);

    await Future.wait([switchOn.setOn(true), switchOn.setOn(false)]);
    expect((await h.media.phoneState.loadShooting()).on, isFalse);

    await Future.wait([switchOn.setOn(false), switchOn.setOn(true)]);
    expect((await h.media.phoneState.loadShooting()).on, isTrue);
  });

  test('a slow turning on is still over before the turning off after it '
      'starts', () async {
    final gate = Completer<void>();
    final c = ProviderContainer.test(
      overrides: [
        ...h.overrides,
        phoneStateRepositoryProvider.overrideWithValue(_SlowOn(h, gate)),
        shootingModeControllerProvider.overrideWith(
          PracticeShootingModeController.new,
        ),
      ],
    )..listen(shootingModeControllerProvider, (_, _) {});
    final switchOn = c.read(shootingModeControllerProvider.notifier);

    final on = switchOn.setOn(true);
    final off = switchOn.setOn(false);
    await settle();
    gate.complete();
    await Future.wait([on, off]);

    expect((await h.media.phoneState.loadShooting()).on, isFalse);
  });
}
