import 'capabilities.dart';

enum TransitionRoute {
  homeToLevel,
  levelToCompletion,
}

class TransitionPlan {
  const TransitionPlan({
    required this.route,
    required this.animationId,
    required this.durationMs,
    required this.useRive,
  });

  final TransitionRoute route;
  final String animationId;
  final int durationMs;
  final bool useRive;
}

class TransitionPlanner {
  const TransitionPlanner();

  TransitionPlan resolve({
    required TransitionRoute route,
    required RenderMode renderMode,
    required bool interrupted,
  }) {
    if (interrupted) {
      return TransitionPlan(
        route: route,
        animationId: '${route.name}_fallback_instant',
        durationMs: 90,
        useRive: false,
      );
    }

    final bool lowProfile = renderMode == RenderMode.light;
    switch (route) {
      case TransitionRoute.homeToLevel:
        return TransitionPlan(
          route: route,
          animationId: lowProfile ? 'home_level_simple' : 'home_level_rive',
          durationMs: lowProfile ? 220 : 360,
          useRive: !lowProfile,
        );
      case TransitionRoute.levelToCompletion:
        return TransitionPlan(
          route: route,
          animationId: lowProfile ? 'level_complete_simple' : 'level_complete_rive',
          durationMs: lowProfile ? 260 : 420,
          useRive: !lowProfile,
        );
    }
  }
}
