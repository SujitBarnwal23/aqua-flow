import 'dart:convert';

import 'package:riverpod/riverpod.dart';

import 'capabilities.dart';
import 'checksum.dart';
import 'history_engine.dart';
import 'haptics.dart';
import 'modifier_adapter.dart';
import 'models.dart';
import 'offline_sync.dart';
import 'performance.dart';
import 'reducer.dart';
import 'rule_spec.dart';
import 'transitions.dart';
import 'validator.dart';
import 'win_resolver.dart';

final ruleSpecProvider = Provider<RuleSpec>((Ref ref) {
  return RuleSpec.decode(jsonEncode(<String, dynamic>{
    'schema_version': '1.0',
    'bottle_capacity': 4,
    'move_rules': <String, dynamic>{
      'allow_empty_target': true,
      'require_color_match_for_non_empty_target': true,
      'allow_locked_bottles': false,
    }
  }));
});

final moveValidatorProvider = Provider<MoveValidator>((Ref ref) {
  return MoveValidator(ref.watch(ruleSpecProvider));
});

final reducerProvider = Provider<GameReducer>((Ref ref) {
  return GameReducer(ref.watch(moveValidatorProvider));
});

final historyEngineProvider = Provider<HistoryEngine>((Ref ref) {
  return HistoryEngine(capacity: 200);
});

final winResolverProvider = Provider<WinResolver>((Ref ref) {
  return const WinResolver();
});

final capabilityResolverProvider = Provider<CapabilityResolver>((Ref ref) {
  return const CapabilityResolver();
});

final transitionPlannerProvider = Provider<TransitionPlanner>((Ref ref) {
  return const TransitionPlanner();
});

final modifierRenderAdapterProvider = Provider<ModifierRenderAdapter>((Ref ref) {
  return const ModifierRenderAdapter();
});

final defaultHapticDriverProvider = Provider<HapticDriver>((Ref ref) {
  return InMemoryHapticDriver();
});

final hapticDispatcherProvider = Provider<HapticDispatcher>((Ref ref) {
  return HapticDispatcher(
    profile: HapticProfile.androidStandard,
    driver: ref.watch(defaultHapticDriverProvider),
  );
});

final syncQueueProvider = Provider<SyncQueue>((Ref ref) {
  return SyncQueue(cipher: const PayloadCipher('aquaflow-secret'));
});

final offlineLevelCacheProvider = Provider<OfflineLevelCache>((Ref ref) {
  return OfflineLevelCache(schemaVersion: '1.0', ttlMs: 30 * 60 * 1000);
});

final adaptivePerformanceProvider = Provider<AdaptivePerformanceController>((Ref ref) {
  return AdaptivePerformanceController(
    initial: const PerformanceProfile(
      tier: PerformanceTier.balanced,
      maxFps: 60,
      enableParticles: true,
      enableBloom: false,
      enableBlur: false,
    ),
  );
});

class GameController extends StateNotifier<GameState> {
  GameController({
    required GameState initialState,
    required this.reducer,
    required this.history,
    required this.winResolver,
  }) : super(initialState);

  final GameReducer reducer;
  final HistoryEngine history;
  final WinResolver winResolver;

  String get checksum => stateChecksum(state);

  bool apply(MoveCommand command) {
    final GameState previous = state;
    final ReducerResult result = reducer.applyMove(state, command, expectedChecksum: checksum);
    if (!result.legal) {
      return false;
    }

    history.push(previous);
    state = result.state;
    return true;
  }

  bool undo() {
    final HistorySnapshot? snapshot = history.undo(state);
    if (snapshot == null) {
      return false;
    }
    state = snapshot.state;
    return true;
  }

  bool redo() {
    final HistorySnapshot? snapshot = history.redo(state);
    if (snapshot == null) {
      return false;
    }
    state = snapshot.state;
    return true;
  }

  bool isSolved() => winResolver.isSolved(state);
}
