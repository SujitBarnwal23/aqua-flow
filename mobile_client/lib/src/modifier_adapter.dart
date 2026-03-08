import 'models.dart';

enum ModifierKind {
  hidden,
  oil,
  frozen,
  chameleon,
  overflow,
  unknown,
}

class ModifierPayload {
  const ModifierPayload({
    required this.type,
    this.data = const <String, dynamic>{},
  });

  final String type;
  final Map<String, dynamic> data;

  ModifierKind get kind {
    switch (type.toUpperCase()) {
      case 'HIDDEN':
        return ModifierKind.hidden;
      case 'OIL':
        return ModifierKind.oil;
      case 'FROZEN':
        return ModifierKind.frozen;
      case 'CHAMELEON':
        return ModifierKind.chameleon;
      case 'OVERFLOW':
        return ModifierKind.overflow;
      default:
        return ModifierKind.unknown;
    }
  }
}

class BottleVisualState {
  const BottleVisualState({
    required this.id,
    required this.visibleLayers,
    this.maskedLayers = 0,
    this.frozen = false,
    this.linkedBottleId,
    this.oilTop = false,
    this.chameleonColor,
  });

  final String id;
  final List<String> visibleLayers;
  final int maskedLayers;
  final bool frozen;
  final String? linkedBottleId;
  final bool oilTop;
  final String? chameleonColor;

  BottleVisualState copyWith({
    List<String>? visibleLayers,
    int? maskedLayers,
    bool? frozen,
    String? linkedBottleId,
    bool? oilTop,
    String? chameleonColor,
  }) {
    return BottleVisualState(
      id: id,
      visibleLayers: visibleLayers ?? this.visibleLayers,
      maskedLayers: maskedLayers ?? this.maskedLayers,
      frozen: frozen ?? this.frozen,
      linkedBottleId: linkedBottleId ?? this.linkedBottleId,
      oilTop: oilTop ?? this.oilTop,
      chameleonColor: chameleonColor ?? this.chameleonColor,
    );
  }
}

class ModifierRenderFrame {
  const ModifierRenderFrame({
    required this.visualByBottleId,
    required this.applied,
    required this.ignored,
  });

  final Map<String, BottleVisualState> visualByBottleId;
  final List<String> applied;
  final List<String> ignored;
}

class ModifierRenderAdapter {
  const ModifierRenderAdapter();

  ModifierRenderFrame buildFrame({
    required GameState state,
    required List<ModifierPayload> modifiers,
    required int moveIndex,
  }) {
    final Map<String, BottleVisualState> visual = <String, BottleVisualState>{
      for (final BottleState bottle in state.bottles)
        bottle.id: BottleVisualState(id: bottle.id, visibleLayers: List<String>.from(bottle.layers)),
    };

    final List<String> applied = <String>[];
    final List<String> ignored = <String>[];

    for (final ModifierPayload payload in modifiers) {
      switch (payload.kind) {
        case ModifierKind.hidden:
          _applyHidden(visual, payload);
          applied.add('HIDDEN');
        case ModifierKind.oil:
          _applyOil(visual, state, payload);
          applied.add('OIL');
        case ModifierKind.frozen:
          _applyFrozen(visual, payload);
          applied.add('FROZEN');
        case ModifierKind.chameleon:
          _applyChameleon(visual, payload, moveIndex);
          applied.add('CHAMELEON');
        case ModifierKind.overflow:
          _applyOverflow(visual, payload);
          applied.add('OVERFLOW');
        case ModifierKind.unknown:
          ignored.add(payload.type);
      }
    }

    return ModifierRenderFrame(
      visualByBottleId: visual,
      applied: applied,
      ignored: ignored,
    );
  }

  void _applyHidden(Map<String, BottleVisualState> visual, ModifierPayload payload) {
    final List<dynamic>? bottleIds = payload.data['bottle_ids'] as List<dynamic>?;
    final Set<String> target = bottleIds == null
        ? visual.keys.toSet()
        : bottleIds.map((dynamic e) => e.toString()).toSet();

    for (final String id in target) {
      final BottleVisualState? current = visual[id];
      if (current == null) {
        continue;
      }
      if (current.visibleLayers.length <= 1) {
        continue;
      }
      visual[id] = current.copyWith(
        visibleLayers: <String>[current.visibleLayers.last],
        maskedLayers: current.visibleLayers.length - 1,
      );
    }
  }

  void _applyOil(Map<String, BottleVisualState> visual, GameState state, ModifierPayload payload) {
    final _ = payload;
    for (final BottleState bottle in state.bottles) {
      final BottleVisualState? current = visual[bottle.id];
      if (current == null) {
        continue;
      }
      final bool oilTop = bottle.layers.isNotEmpty && bottle.layers.last == 'OIL';
      visual[bottle.id] = current.copyWith(oilTop: oilTop);
    }
  }

  void _applyFrozen(Map<String, BottleVisualState> visual, ModifierPayload payload) {
    final List<dynamic>? bottleIds = payload.data['bottle_ids'] as List<dynamic>?;
    if (bottleIds == null) {
      return;
    }

    for (final dynamic entry in bottleIds) {
      final String id = entry.toString();
      final BottleVisualState? current = visual[id];
      if (current == null) {
        continue;
      }
      visual[id] = current.copyWith(frozen: true);
    }
  }

  void _applyChameleon(
    Map<String, BottleVisualState> visual,
    ModifierPayload payload,
    int moveIndex,
  ) {
    final List<dynamic>? cycle = payload.data['cycle'] as List<dynamic>?;
    final int period = (payload.data['period_moves'] as int?) ?? 3;
    final String? bottleId = payload.data['bottle_id'] as String?;

    if (cycle == null || cycle.isEmpty || bottleId == null) {
      return;
    }

    final BottleVisualState? current = visual[bottleId];
    if (current == null) {
      return;
    }

    final int index = (moveIndex ~/ period) % cycle.length;
    visual[bottleId] = current.copyWith(chameleonColor: cycle[index].toString());
  }

  void _applyOverflow(Map<String, BottleVisualState> visual, ModifierPayload payload) {
    final List<dynamic>? pairs = payload.data['pairs'] as List<dynamic>?;
    if (pairs == null) {
      return;
    }

    for (final dynamic pair in pairs) {
      if (pair is! List || pair.length != 2) {
        continue;
      }

      final String a = pair[0].toString();
      final String b = pair[1].toString();

      final BottleVisualState? visualA = visual[a];
      final BottleVisualState? visualB = visual[b];
      if (visualA == null || visualB == null) {
        continue;
      }

      visual[a] = visualA.copyWith(linkedBottleId: b);
      visual[b] = visualB.copyWith(linkedBottleId: a);
    }
  }
}
