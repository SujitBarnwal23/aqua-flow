import 'dart:convert';
import 'dart:io';

import 'package:aquaflow_mobile_core/aquaflow_mobile_core.dart';
import 'package:test/test.dart';

import 'test_support.dart';

void main() {
  test('validator parity corpus matches expected legal/reason outputs', () {
    final String fixture = File('test/fixtures/validator_corpus.json').readAsStringSync();
    final List<dynamic> cases = jsonDecode(fixture) as List<dynamic>;

    final MoveValidator validator = MoveValidator(fixtureSpec());
    final GameState state = buildFixtureState();

    for (final dynamic entry in cases) {
      final Map<String, dynamic> testCase = entry as Map<String, dynamic>;
      final MoveValidationResult result = validator.validate(
        state,
        MoveCommand(
          fromBottle: testCase['from'] as String,
          toBottle: testCase['to'] as String,
        ),
        expectedChecksum: stateChecksum(state),
        actualChecksum: stateChecksum(state),
      );

      final Map<String, dynamic> expected = testCase['expected'] as Map<String, dynamic>;
      expect(result.legal, expected['legal'], reason: 'Case: ${testCase['name']}');
      expect(result.reason.name, expected['reason'], reason: 'Case: ${testCase['name']}');
    }
  });
}
