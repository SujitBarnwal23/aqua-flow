import 'package:aquaflow_mobile_core/aquaflow_mobile_core.dart';
import 'package:test/test.dart';

void main() {
  test('haptic profile exposes unique pattern IDs per interaction class', () {
    final HapticDispatcher dispatcher = HapticDispatcher(
      profile: HapticProfile.iosCoreHaptics,
      driver: InMemoryHapticDriver(),
    );

    final Set<String> patternIds = <String>{
      dispatcher.patternFor(HapticEvent.uiClick)!.id,
      dispatcher.patternFor(HapticEvent.pour)!.id,
      dispatcher.patternFor(HapticEvent.invalidMove)!.id,
      dispatcher.patternFor(HapticEvent.success)!.id,
      dispatcher.patternFor(HapticEvent.iceShatter)!.id,
    };

    expect(patternIds.length, 5);
  });

  test('haptic dispatch fails gracefully when system haptics disabled', () async {
    final HapticDispatcher dispatcher = HapticDispatcher(
      profile: HapticProfile.androidStandard,
      driver: InMemoryHapticDriver(),
      systemHapticsEnabled: false,
    );

    final HapticDispatchResult result = await dispatcher.trigger(HapticEvent.pour);

    expect(result.success, isFalse);
    expect(result.reason, 'SYSTEM_DISABLED');
  });

  test('haptic dispatch reports driver unavailable when API unsupported', () async {
    final HapticDispatcher dispatcher = HapticDispatcher(
      profile: HapticProfile.androidStandard,
      driver: InMemoryHapticDriver(apiAvailable: false),
    );

    final HapticDispatchResult result = await dispatcher.trigger(HapticEvent.iceShatter);

    expect(result.success, isFalse);
    expect(result.reason, 'DRIVER_UNAVAILABLE');
    expect(result.patternId, isNotNull);
  });
}
