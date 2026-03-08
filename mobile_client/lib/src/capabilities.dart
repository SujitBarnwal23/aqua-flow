enum ClientPlatform {
  ios,
  android,
}

enum RenderMode {
  heavy,
  light,
}

enum EffectsProfile {
  mobileStandard,
  mobileLowRam,
}

enum HapticProfile {
  iosCoreHaptics,
  androidStandard,
  disabled,
}

class ClientCapabilitiesRequest {
  const ClientCapabilitiesRequest({
    required this.deviceRamGb,
    required this.supportsImpeller,
    required this.supportsCoreHaptics,
    required this.platform,
  });

  final int deviceRamGb;
  final bool supportsImpeller;
  final bool supportsCoreHaptics;
  final ClientPlatform platform;
}

class ClientCapabilitiesResponse {
  const ClientCapabilitiesResponse({
    required this.renderMode,
    required this.effectsProfile,
    required this.hapticProfile,
  });

  final RenderMode renderMode;
  final EffectsProfile effectsProfile;
  final HapticProfile hapticProfile;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'render_mode': renderMode.name.toUpperCase(),
      'effects_profile': effectsProfile.name,
      'haptic_profile': hapticProfile.name,
    };
  }
}

class CapabilityResolver {
  const CapabilityResolver();

  ClientCapabilitiesResponse resolve(ClientCapabilitiesRequest request) {
    final bool lowSpec = request.deviceRamGb < 3 || !request.supportsImpeller;

    final RenderMode renderMode = lowSpec ? RenderMode.light : RenderMode.heavy;
    final EffectsProfile effectsProfile = lowSpec ? EffectsProfile.mobileLowRam : EffectsProfile.mobileStandard;

    HapticProfile hapticProfile;
    switch (request.platform) {
      case ClientPlatform.ios:
        hapticProfile = request.supportsCoreHaptics ? HapticProfile.iosCoreHaptics : HapticProfile.disabled;
      case ClientPlatform.android:
        hapticProfile = HapticProfile.androidStandard;
    }

    return ClientCapabilitiesResponse(
      renderMode: renderMode,
      effectsProfile: effectsProfile,
      hapticProfile: hapticProfile,
    );
  }
}
