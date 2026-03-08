import 'package:aquaflow_mobile_core/aquaflow_mobile_core.dart';
import 'package:test/test.dart';

import 'test_support.dart';

void main() {
  test('undo/redo maintains deterministic checksum and invalidates redo on branch', () {
    final MoveValidator validator = MoveValidator(fixtureSpec());
    final GameReducer reducer = GameReducer(validator);
    final HistoryEngine history = HistoryEngine(capacity: 5);

    GameState state = buildFixtureState();
    final String initialChecksum = stateChecksum(state);

    final ReducerResult first = reducer.applyMove(
      state,
      const MoveCommand(fromBottle: 'B1', toBottle: 'B3'),
      expectedChecksum: stateChecksum(state),
    );
    expect(first.legal, isTrue);
    history.push(state);
    state = first.state;

    final HistorySnapshot? undoSnapshot = history.undo(state);
    expect(undoSnapshot, isNotNull);
    state = undoSnapshot!.state;
    expect(stateChecksum(state), initialChecksum);

    final HistorySnapshot? redoSnapshot = history.redo(state);
    expect(redoSnapshot, isNotNull);
    state = redoSnapshot!.state;
    expect(state.moveIndex, 1);

    final ReducerResult secondBranch = reducer.applyMove(
      state,
      const MoveCommand(fromBottle: 'B2', toBottle: 'B4'),
      expectedChecksum: stateChecksum(state),
    );
    expect(secondBranch.legal, isTrue);
    history.push(state);
    state = secondBranch.state;

    expect(history.redoDepth, 0);
  });
}
