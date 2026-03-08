import 'package:aquaflow_mobile_core/aquaflow_mobile_core.dart';
import 'package:test/test.dart';

void main() {
  test('capability resolver selects low-ram light profile and disabled ios haptics', () {
    const CapabilityResolver resolver = CapabilityResolver();
    const ClientCapabilitiesRequest request = ClientCapabilitiesRequest(
      deviceRamGb: 2,
      supportsImpeller: true,
      supportsCoreHaptics: false,
      platform: ClientPlatform.ios,
    );

    final ClientCapabilitiesResponse response = resolver.resolve(request);

    expect(response.renderMode, RenderMode.light);
    expect(response.effectsProfile, EffectsProfile.mobileLowRam);
    expect(response.hapticProfile, HapticProfile.disabled);
  });

  test('capability resolver selects heavy profile when device supports it', () {
    const CapabilityResolver resolver = CapabilityResolver();
    const ClientCapabilitiesRequest request = ClientCapabilitiesRequest(
      deviceRamGb: 8,
      supportsImpeller: true,
      supportsCoreHaptics: true,
      platform: ClientPlatform.ios,
    );

    final ClientCapabilitiesResponse response = resolver.resolve(request);

    expect(response.renderMode, RenderMode.heavy);
    expect(response.effectsProfile, EffectsProfile.mobileStandard);
    expect(response.hapticProfile, HapticProfile.iosCoreHaptics);
  });
}
