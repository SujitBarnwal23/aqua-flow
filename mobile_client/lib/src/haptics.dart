import 'capabilities.dart';

enum HapticEvent {
  uiClick,
  pour,
  invalidMove,
  success,
  iceShatter,
}

class HapticPattern {
  const HapticPattern({
    required this.id,
    required this.durationMs,
    required this.amplitude,
  });

  final String id;
  final int durationMs;
  final int amplitude;
}

class HapticDispatchResult {
  const HapticDispatchResult({
    required this.success,
    required this.reason,
    this.patternId,
  });

  final bool success;
  final String reason;
  final String? patternId;
}

abstract class HapticDriver {
  Future<bool> trigger(HapticPattern pattern);
}

class InMemoryHapticDriver implements HapticDriver {
  InMemoryHapticDriver({
    this.apiAvailable = true,
    this.systemEnabled = true,
    this.permissionGranted = true,
  });

  final bool apiAvailable;
  final bool systemEnabled;
  final bool permissionGranted;

  final List<String> triggeredPatternIds = <String>[];

  @override
  Future<bool> trigger(HapticPattern pattern) async {
    if (!apiAvailable || !systemEnabled || !permissionGranted) {
      return false;
    }

    triggeredPatternIds.add(pattern.id);
    return true;
  }
}

class HapticDispatcher {
  const HapticDispatcher({
    required this.profile,
    required this.driver,
    this.systemHapticsEnabled = true,
  });

  final HapticProfile profile;
  final HapticDriver driver;
  final bool systemHapticsEnabled;

  static const Map<HapticProfile, Map<HapticEvent, HapticPattern>> _profiles = <HapticProfile, Map<HapticEvent, HapticPattern>>{
    HapticProfile.iosCoreHaptics: <HapticEvent, HapticPattern>{
      HapticEvent.uiClick: HapticPattern(id: 'IOS_CLICK_V1', durationMs: 22, amplitude: 68),
      HapticEvent.pour: HapticPattern(id: 'IOS_POUR_V1', durationMs: 52, amplitude: 78),
      HapticEvent.invalidMove: HapticPattern(id: 'IOS_INVALID_V1', durationMs: 40, amplitude: 88),
      HapticEvent.success: HapticPattern(id: 'IOS_SUCCESS_V1', durationMs: 70, amplitude: 94),
      HapticEvent.iceShatter: HapticPattern(id: 'IOS_ICE_SHATTER_V1', durationMs: 95, amplitude: 98),
    },
    HapticProfile.androidStandard: <HapticEvent, HapticPattern>{
      HapticEvent.uiClick: HapticPattern(id: 'ANDROID_CLICK_V1', durationMs: 24, amplitude: 60),
      HapticEvent.pour: HapticPattern(id: 'ANDROID_POUR_V1', durationMs: 56, amplitude: 74),
      HapticEvent.invalidMove: HapticPattern(id: 'ANDROID_INVALID_V1', durationMs: 38, amplitude: 84),
      HapticEvent.success: HapticPattern(id: 'ANDROID_SUCCESS_V1', durationMs: 74, amplitude: 92),
      HapticEvent.iceShatter: HapticPattern(id: 'ANDROID_ICE_SHATTER_V1', durationMs: 100, amplitude: 97),
    },
    HapticProfile.disabled: <HapticEvent, HapticPattern>{},
  };

  HapticPattern? patternFor(HapticEvent event) {
    return _profiles[profile]?[event];
  }

  Future<HapticDispatchResult> trigger(HapticEvent event) async {
    if (!systemHapticsEnabled || profile == HapticProfile.disabled) {
      return const HapticDispatchResult(success: false, reason: 'SYSTEM_DISABLED');
    }

    final HapticPattern? pattern = patternFor(event);
    if (pattern == null) {
      return const HapticDispatchResult(success: false, reason: 'PATTERN_UNMAPPED');
    }

    final bool ok = await driver.trigger(pattern);
    if (!ok) {
      return HapticDispatchResult(success: false, reason: 'DRIVER_UNAVAILABLE', patternId: pattern.id);
    }

    return HapticDispatchResult(success: true, reason: 'OK', patternId: pattern.id);
  }
}
