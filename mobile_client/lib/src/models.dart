import 'dart:convert';

class BottleFlags {
  const BottleFlags({this.locked = false});

  final bool locked;

  Map<String, dynamic> toJson() => <String, dynamic>{'locked': locked};

  BottleFlags copyWith({bool? locked}) => BottleFlags(locked: locked ?? this.locked);
}

class BottleState {
  const BottleState({
    required this.id,
    required this.layers,
    this.flags = const BottleFlags(),
  });

  final String id;
  final List<String> layers;
  final BottleFlags flags;

  String? get topColor => layers.isEmpty ? null : layers.last;

  BottleState copyWith({String? id, List<String>? layers, BottleFlags? flags}) {
    return BottleState(
      id: id ?? this.id,
      layers: List<String>.unmodifiable(layers ?? this.layers),
      flags: flags ?? this.flags,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'layers': layers,
        'flags': flags.toJson(),
      };
}

class GameState {
  const GameState({
    required this.seed,
    required this.bottleCapacity,
    required this.bottles,
    this.modifiers = const <String>[],
    this.moveIndex = 0,
  });

  final int seed;
  final int bottleCapacity;
  final List<BottleState> bottles;
  final List<String> modifiers;
  final int moveIndex;

  BottleState byId(String id) => bottles.firstWhere((BottleState bottle) => bottle.id == id);

  int indexOf(String id) => bottles.indexWhere((BottleState bottle) => bottle.id == id);

  GameState copyWith({
    int? seed,
    int? bottleCapacity,
    List<BottleState>? bottles,
    List<String>? modifiers,
    int? moveIndex,
  }) {
    return GameState(
      seed: seed ?? this.seed,
      bottleCapacity: bottleCapacity ?? this.bottleCapacity,
      bottles: List<BottleState>.unmodifiable(bottles ?? this.bottles),
      modifiers: List<String>.unmodifiable(modifiers ?? this.modifiers),
      moveIndex: moveIndex ?? this.moveIndex,
    );
  }

  Map<String, dynamic> canonicalJson() {
    final List<Map<String, dynamic>> orderedBottles = List<Map<String, dynamic>>.from(
      bottles.map((BottleState bottle) => bottle.toJson()),
    )..sort((Map<String, dynamic> a, Map<String, dynamic> b) {
        return (a['id'] as String).compareTo(b['id'] as String);
      });

    return <String, dynamic>{
      'seed': seed,
      'bottle_capacity': bottleCapacity,
      'bottles': orderedBottles,
      'modifiers': List<String>.from(modifiers)..sort(),
      'move_index': moveIndex,
    };
  }

  String canonicalString() => jsonEncode(canonicalJson());
}

class MoveCommand {
  const MoveCommand({
    required this.fromBottle,
    required this.toBottle,
  });

  final String fromBottle;
  final String toBottle;
}

enum MoveReasonCode {
  ok,
  sourceEqualsTarget,
  sourceEmpty,
  targetFull,
  colorMismatch,
  bottleLocked,
  bottleNotFound,
  staleChecksum,
  invalidColor,
}

class MoveValidationResult {
  const MoveValidationResult({
    required this.legal,
    required this.reason,
  });

  final bool legal;
  final MoveReasonCode reason;
}
