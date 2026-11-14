import 'package:flutter_test/flutter_test.dart';
import 'package:matchday_id/features/competition/domain/formation_validation.dart';

void main() {
  List<Map<String, dynamic>> assignments({bool duplicatePlayer = false}) =>
      List.generate(
        11,
        (index) => {
          'player_id': duplicatePlayer && index == 10
              ? 'player-0'
              : 'player-$index',
          'slot_code': 'slot-$index',
        },
      );

  test('accepts eleven distinct players in eleven slots', () {
    expect(
      () => FormationValidation.validateAssignments(assignments()),
      returnsNormally,
    );
  });

  test('rejects incomplete lineups and duplicate players', () {
    expect(
      () => FormationValidation.validateAssignments(
        assignments().take(10).toList(),
      ),
      throwsFormatException,
    );
    expect(
      () => FormationValidation.validateAssignments(
        assignments(duplicatePlayer: true),
      ),
      throwsFormatException,
    );
  });
}
