import 'package:aquaflow_mobile_core/aquaflow_mobile_core.dart';
import 'package:test/test.dart';

import 'test_support.dart';

void main() {
  test('reducer applies legal move and updates checksum deterministically', () {
    final MoveValidator validator = MoveValidator(fixtureSpec());
    final GameReducer reducer = GameReducer(validator);
    final GameState initial = buildFixtureState();

    final String initialChecksum = stateChecksum(initial);
    final ReducerResult result = reducer.applyMove(
      initial,
      const MoveCommand(fromBottle: 'B1', toBottle: 'B3'),
      expectedChecksum: initialChecksum,
    );

    expect(result.legal, isTrue);
    expect(result.reason, MoveReasonCode.ok);
    expect(result.state.moveIndex, 1);
    expect(result.state.byId('B1').layers, <String>[]);
    expect(result.state.byId('B3').layers, <String>['RED', 'RED']);
    expect(result.checksum, stateChecksum(result.state));
  });

  test('reducer rejects stale checksum', () {
    final MoveValidator validator = MoveValidator(fixtureSpec());
    final GameReducer reducer = GameReducer(validator);
    final GameState initial = buildFixtureState();

    final ReducerResult result = reducer.applyMove(
      initial,
      const MoveCommand(fromBottle: 'B1', toBottle: 'B3'),
      expectedChecksum: 'bad-checksum',
    );

    expect(result.legal, isFalse);
    expect(result.reason, MoveReasonCode.staleChecksum);
    expect(result.state.moveIndex, 0);
  });
}
