import 'package:aquaflow_mobile_core/aquaflow_mobile_core.dart';

GameState buildFixtureState() {
  return const GameState(
    seed: 123,
    bottleCapacity: 4,
    bottles: <BottleState>[
      BottleState(id: 'B1', layers: <String>['RED', 'RED']),
      BottleState(id: 'B2', layers: <String>['BLUE', 'BLUE']),
      BottleState(id: 'B3', layers: <String>[]),
      BottleState(id: 'B4', layers: <String>[]),
      BottleState(id: 'B5', layers: <String>['GREEN'], flags: BottleFlags(locked: true)),
    ],
  );
}

RuleSpec fixtureSpec() {
  return const RuleSpec(
    schemaVersion: '1.0',
    bottleCapacity: 4,
    allowEmptyTarget: true,
    requireColorMatch: true,
    allowLockedBottles: false,
  );
}
