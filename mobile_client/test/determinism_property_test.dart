import 'dart:math';

import 'package:aquaflow_mobile_core/aquaflow_mobile_core.dart';
import 'package:test/test.dart';

import 'test_support.dart';

void main() {
  test('deterministic replay yields identical checksums under random valid moves', () {
    final MoveValidator validator = MoveValidator(fixtureSpec());
    final GameReducer reducer = GameReducer(validator);

    final Random random = Random(42);
    for (var run = 0; run < 25; run++) {
      GameState stateA = buildFixtureState();
      GameState stateB = buildFixtureState();

      final List<MoveCommand> script = <MoveCommand>[];
      for (var step = 0; step < 40; step++) {
        final List<MoveCommand> legalMoves = <MoveCommand>[];
        for (final BottleState source in stateA.bottles) {
          for (final BottleState target in stateA.bottles) {
            final MoveCommand command = MoveCommand(fromBottle: source.id, toBottle: target.id);
            final MoveValidationResult valid = validator.validate(
              stateA,
              command,
              expectedChecksum: stateChecksum(stateA),
              actualChecksum: stateChecksum(stateA),
            );
            if (valid.legal) {
              legalMoves.add(command);
            }
          }
        }

        if (legalMoves.isEmpty) {
          break;
        }

        final MoveCommand selected = legalMoves[random.nextInt(legalMoves.length)];
        script.add(selected);

        final ReducerResult nextA = reducer.applyMove(
          stateA,
          selected,
          expectedChecksum: stateChecksum(stateA),
        );
        final ReducerResult nextB = reducer.applyMove(
          stateB,
          selected,
          expectedChecksum: stateChecksum(stateB),
        );

        stateA = nextA.state;
        stateB = nextB.state;
      }

      expect(stateChecksum(stateA), stateChecksum(stateB), reason: 'Run $run deterministic replay diverged');
      expect(stateA.moveIndex, stateB.moveIndex);
      expect(script, isNotEmpty);
    }
  });
}
