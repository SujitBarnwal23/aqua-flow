import 'models.dart';
import 'rule_spec.dart';

class MoveValidator {
  const MoveValidator(this.ruleSpec);

  final RuleSpec ruleSpec;

  MoveValidationResult validate(
    GameState state,
    MoveCommand command, {
    String? expectedChecksum,
    String? actualChecksum,
  }) {
    if (expectedChecksum != null && actualChecksum != null && expectedChecksum != actualChecksum) {
      return const MoveValidationResult(legal: false, reason: MoveReasonCode.staleChecksum);
    }

    if (command.fromBottle == command.toBottle) {
      return const MoveValidationResult(legal: false, reason: MoveReasonCode.sourceEqualsTarget);
    }

    final int sourceIndex = state.indexOf(command.fromBottle);
    final int targetIndex = state.indexOf(command.toBottle);
    if (sourceIndex < 0 || targetIndex < 0) {
      return const MoveValidationResult(legal: false, reason: MoveReasonCode.bottleNotFound);
    }

    final BottleState source = state.bottles[sourceIndex];
    final BottleState target = state.bottles[targetIndex];

    if (!ruleSpec.allowLockedBottles && (source.flags.locked || target.flags.locked)) {
      return const MoveValidationResult(legal: false, reason: MoveReasonCode.bottleLocked);
    }

    if (source.layers.isEmpty) {
      return const MoveValidationResult(legal: false, reason: MoveReasonCode.sourceEmpty);
    }

    if (target.layers.length >= state.bottleCapacity) {
      return const MoveValidationResult(legal: false, reason: MoveReasonCode.targetFull);
    }

    final String sourceColor = source.layers.last;
    if (!_isValidColorToken(sourceColor)) {
      return const MoveValidationResult(legal: false, reason: MoveReasonCode.invalidColor);
    }

    if (target.layers.isNotEmpty) {
      final String targetColor = target.layers.last;
      if (!_isValidColorToken(targetColor)) {
        return const MoveValidationResult(legal: false, reason: MoveReasonCode.invalidColor);
      }
      if (ruleSpec.requireColorMatch && targetColor != sourceColor) {
        return const MoveValidationResult(legal: false, reason: MoveReasonCode.colorMismatch);
      }
    } else if (!ruleSpec.allowEmptyTarget) {
      return const MoveValidationResult(legal: false, reason: MoveReasonCode.colorMismatch);
    }

    return const MoveValidationResult(legal: true, reason: MoveReasonCode.ok);
  }

  bool _isValidColorToken(String color) {
    final RegExp regExp = RegExp(r'^[A-Z][A-Z0-9_]{0,31}$');
    return regExp.hasMatch(color);
  }

  int pourAmount(GameState state, MoveCommand command) {
    final BottleState source = state.byId(command.fromBottle);
    final BottleState target = state.byId(command.toBottle);
    if (source.layers.isEmpty) {
      return 0;
    }

    final String top = source.layers.last;
    var run = 0;
    for (var i = source.layers.length - 1; i >= 0; i--) {
      if (source.layers[i] != top) {
        break;
      }
      run++;
    }

    final int space = state.bottleCapacity - target.layers.length;
    return run < space ? run : space;
  }
}
