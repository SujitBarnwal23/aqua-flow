enum ThermalState {
  nominal,
  warm,
  hot,
}

class DevicePerformanceSnapshot {
  const DevicePerformanceSnapshot({
    required this.ramGb,
    required this.thermalState,
    required this.batterySaver,
  });

  final int ramGb;
  final ThermalState thermalState;
  final bool batterySaver;
}

enum PerformanceTier {
  high,
  balanced,
  low,
}

class PerformanceProfile {
  const PerformanceProfile({
    required this.tier,
    required this.maxFps,
    required this.enableParticles,
    required this.enableBloom,
    required this.enableBlur,
  });

  final PerformanceTier tier;
  final int maxFps;
  final bool enableParticles;
  final bool enableBloom;
  final bool enableBlur;
}

class AdaptivePerformanceController {
  AdaptivePerformanceController({
    required PerformanceProfile initial,
    this.targetFrameMs = 16,
  }) : _current = initial;

  final int targetFrameMs;
  PerformanceProfile _current;
  int _consecutiveSlowFrames = 0;
  int _consecutiveFastFrames = 0;

  PerformanceProfile get current => _current;

  PerformanceProfile selectProfile(DevicePerformanceSnapshot snapshot) {
    if (snapshot.ramGb <= 2 || snapshot.thermalState == ThermalState.hot || snapshot.batterySaver) {
      _current = const PerformanceProfile(
        tier: PerformanceTier.low,
        maxFps: 45,
        enableParticles: false,
        enableBloom: false,
        enableBlur: false,
      );
      return _current;
    }

    if (snapshot.ramGb <= 4 || snapshot.thermalState == ThermalState.warm) {
      _current = const PerformanceProfile(
        tier: PerformanceTier.balanced,
        maxFps: 60,
        enableParticles: true,
        enableBloom: false,
        enableBlur: false,
      );
      return _current;
    }

    _current = const PerformanceProfile(
      tier: PerformanceTier.high,
      maxFps: 90,
      enableParticles: true,
      enableBloom: true,
      enableBlur: true,
    );
    return _current;
  }

  PerformanceProfile monitorFrameDuration(int frameMs) {
    if (frameMs > targetFrameMs + 6) {
      _consecutiveSlowFrames += 1;
      _consecutiveFastFrames = 0;
    } else if (frameMs <= targetFrameMs) {
      _consecutiveFastFrames += 1;
      _consecutiveSlowFrames = 0;
    } else {
      _consecutiveSlowFrames = 0;
      _consecutiveFastFrames = 0;
    }

    if (_consecutiveSlowFrames >= 4) {
      _current = _degrade(_current);
      _consecutiveSlowFrames = 0;
    }

    if (_consecutiveFastFrames >= 8) {
      _current = _upgrade(_current);
      _consecutiveFastFrames = 0;
    }

    return _current;
  }

  PerformanceProfile _degrade(PerformanceProfile profile) {
    switch (profile.tier) {
      case PerformanceTier.high:
        return const PerformanceProfile(
          tier: PerformanceTier.balanced,
          maxFps: 60,
          enableParticles: true,
          enableBloom: false,
          enableBlur: false,
        );
      case PerformanceTier.balanced:
        return const PerformanceProfile(
          tier: PerformanceTier.low,
          maxFps: 45,
          enableParticles: false,
          enableBloom: false,
          enableBlur: false,
        );
      case PerformanceTier.low:
        return profile;
    }
  }

  PerformanceProfile _upgrade(PerformanceProfile profile) {
    switch (profile.tier) {
      case PerformanceTier.low:
        return const PerformanceProfile(
          tier: PerformanceTier.balanced,
          maxFps: 60,
          enableParticles: true,
          enableBloom: false,
          enableBlur: false,
        );
      case PerformanceTier.balanced:
        return const PerformanceProfile(
          tier: PerformanceTier.high,
          maxFps: 90,
          enableParticles: true,
          enableBloom: true,
          enableBlur: true,
        );
      case PerformanceTier.high:
        return profile;
    }
  }
}
