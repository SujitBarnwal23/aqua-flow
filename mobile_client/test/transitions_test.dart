import 'package:aquaflow_mobile_core/aquaflow_mobile_core.dart';
import 'package:test/test.dart';

void main() {
  test('transition planner falls back to non-rive for light render mode', () {
    const TransitionPlanner planner = TransitionPlanner();
    final TransitionPlan plan = planner.resolve(
      route: TransitionRoute.homeToLevel,
      renderMode: RenderMode.light,
      interrupted: false,
    );

    expect(plan.useRive, isFalse);
    expect(plan.durationMs, lessThanOrEqualTo(260));
  });

  test('transition planner uses immediate fallback when interrupted', () {
    const TransitionPlanner planner = TransitionPlanner();
    final TransitionPlan plan = planner.resolve(
      route: TransitionRoute.levelToCompletion,
      renderMode: RenderMode.heavy,
      interrupted: true,
    );

    expect(plan.useRive, isFalse);
    expect(plan.durationMs, 90);
  });
}
