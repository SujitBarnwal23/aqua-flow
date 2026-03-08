import 'package:aquaflow_mobile_core/aquaflow_mobile_core.dart';
import 'package:test/test.dart';

void main() {
  const WinResolver resolver = WinResolver();

  test('win true only when every non-empty bottle is full mono-color', () {
    const GameState solved = GameState(
      seed: 1,
      bottleCapacity: 4,
      bottles: <BottleState>[
        BottleState(id: 'B1', layers: <String>['RED', 'RED', 'RED', 'RED']),
        BottleState(id: 'B2', layers: <String>['BLUE', 'BLUE', 'BLUE', 'BLUE']),
        BottleState(id: 'B3', layers: <String>[]),
      ],
    );

    const GameState notSolvedPartial = GameState(
      seed: 1,
      bottleCapacity: 4,
      bottles: <BottleState>[
        BottleState(id: 'B1', layers: <String>['RED', 'RED']),
        BottleState(id: 'B2', layers: <String>['BLUE', 'BLUE', 'BLUE', 'BLUE']),
      ],
    );

    expect(resolver.isSolved(solved), isTrue);
    expect(resolver.isSolved(notSolvedPartial), isFalse);
  });
}
