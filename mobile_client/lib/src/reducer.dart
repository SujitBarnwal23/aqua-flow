import 'checksum.dart';
import 'models.dart';
import 'validator.dart';

class ReducerResult {
  const ReducerResult({
    required this.state,
    required this.legal,
    required this.reason,
    required this.checksum,
  });

  final GameState state;
  final bool legal;
  final MoveReasonCode reason;
  final String checksum;
}

class GameReducer {
  const GameReducer(this.validator);

  final MoveValidator validator;

  ReducerResult applyMove(
    GameState state,
    MoveCommand command, {
    String? expectedChecksum,
  }) {
    final String currentChecksum = stateChecksum(state);
    final MoveValidationResult validation = validator.validate(
      state,
      command,
      expectedChecksum: expectedChecksum,
      actualChecksum: currentChecksum,
    );

    if (!validation.legal) {
      return ReducerResult(
        state: state,
        legal: false,
        reason: validation.reason,
        checksum: currentChecksum,
      );
    }

    final int pourAmount = validator.pourAmount(state, command);
    if (pourAmount <= 0) {
      return ReducerResult(
        state: state,
        legal: false,
        reason: MoveReasonCode.sourceEmpty,
        checksum: currentChecksum,
      );
    }

    final int sourceIndex = state.indexOf(command.fromBottle);
    final int targetIndex = state.indexOf(command.toBottle);
    final BottleState source = state.bottles[sourceIndex];
    final BottleState target = state.bottles[targetIndex];

    final String movedColor = source.layers.last;
    final List<String> newSourceLayers = source.layers.sublist(0, source.layers.length - pourAmount);
    final List<String> newTargetLayers = <String>[...target.layers, ...List<String>.filled(pourAmount, movedColor)];

    final List<BottleState> nextBottles = <BottleState>[...state.bottles];
    nextBottles[sourceIndex] = source.copyWith(layers: newSourceLayers);
    nextBottles[targetIndex] = target.copyWith(layers: newTargetLayers);

    final GameState nextState = state.copyWith(
      bottles: nextBottles,
      moveIndex: state.moveIndex + 1,
    );

    return ReducerResult(
      state: nextState,
      legal: true,
      reason: MoveReasonCode.ok,
      checksum: stateChecksum(nextState),
    );
  }
}
