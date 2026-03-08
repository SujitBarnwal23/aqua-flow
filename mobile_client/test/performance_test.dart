import 'package:aquaflow_mobile_core/aquaflow_mobile_core.dart';
import 'package:test/test.dart';

void main() {
  group('TASK-010 performance profile', () {
    test('selects tier by thermal, ram and battery conditions', () {
      final AdaptivePerformanceController controller = AdaptivePerformanceController(
        initial: const PerformanceProfile(
          tier: PerformanceTier.balanced,
          maxFps: 60,
          enableParticles: true,
          enableBloom: false,
          enableBlur: false,
        ),
      );

      final PerformanceProfile high = controller.selectProfile(
        const DevicePerformanceSnapshot(ramGb: 8, thermalState: ThermalState.nominal, batterySaver: false),
      );
      expect(high.tier, PerformanceTier.high);

      final PerformanceProfile low = controller.selectProfile(
        const DevicePerformanceSnapshot(ramGb: 2, thermalState: ThermalState.hot, batterySaver: true),
      );
      expect(low.tier, PerformanceTier.low);
      expect(low.enableParticles, false);
    });

    test('degrades and recovers using frame-time monitor', () {
      final AdaptivePerformanceController controller = AdaptivePerformanceController(
        initial: const PerformanceProfile(
          tier: PerformanceTier.high,
          maxFps: 90,
          enableParticles: true,
          enableBloom: true,
          enableBlur: true,
        ),
      );

      for (int i = 0; i < 4; i += 1) {
        controller.monitorFrameDuration(30);
      }
      expect(controller.current.tier, PerformanceTier.balanced);

      for (int i = 0; i < 4; i += 1) {
        controller.monitorFrameDuration(30);
      }
      expect(controller.current.tier, PerformanceTier.low);

      for (int i = 0; i < 8; i += 1) {
        controller.monitorFrameDuration(12);
      }
      expect(controller.current.tier, PerformanceTier.balanced);
    });
  });
}
