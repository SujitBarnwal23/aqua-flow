import 'package:aquaflow_mobile_core/aquaflow_mobile_core.dart';
import 'package:test/test.dart';

import 'test_support.dart';

void main() {
  test('modifier adapter maps all 5 modifiers without crash', () {
    const ModifierRenderAdapter adapter = ModifierRenderAdapter();
    final GameState state = buildFixtureState();

    final ModifierRenderFrame frame = adapter.buildFrame(
      state: state,
      moveIndex: 7,
      modifiers: const <ModifierPayload>[
        ModifierPayload(type: 'HIDDEN', data: <String, dynamic>{'bottle_ids': <String>['B1']}),
        ModifierPayload(type: 'OIL'),
        ModifierPayload(type: 'FROZEN', data: <String, dynamic>{'bottle_ids': <String>['B2']}),
        ModifierPayload(
          type: 'CHAMELEON',
          data: <String, dynamic>{
            'bottle_id': 'B3',
            'cycle': <String>['RED', 'BLUE', 'GREEN'],
            'period_moves': 2,
          },
        ),
        ModifierPayload(
          type: 'OVERFLOW',
          data: <String, dynamic>{
            'pairs': <List<String>>[
              <String>['B1', 'B2'],
            ],
          },
        ),
      ],
    );

    expect(frame.applied.toSet().length, 5);
    expect(frame.visualByBottleId['B1']!.maskedLayers, greaterThanOrEqualTo(0));
    expect(frame.visualByBottleId['B2']!.frozen, isTrue);
    expect(frame.visualByBottleId['B3']!.chameleonColor, isNotNull);
    expect(frame.visualByBottleId['B1']!.linkedBottleId, 'B2');
  });

  test('unknown modifier payload is ignored safely', () {
    const ModifierRenderAdapter adapter = ModifierRenderAdapter();
    final ModifierRenderFrame frame = adapter.buildFrame(
      state: buildFixtureState(),
      moveIndex: 0,
      modifiers: const <ModifierPayload>[
        ModifierPayload(type: 'UNKNOWN_NEW_MOD'),
      ],
    );

    expect(frame.applied, isEmpty);
    expect(frame.ignored, <String>['UNKNOWN_NEW_MOD']);
  });
}
