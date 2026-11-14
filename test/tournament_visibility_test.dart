import 'package:flutter_test/flutter_test.dart';
import 'package:matchday_id/features/workspace/domain/tournament_visibility.dart';

void main() {
  test('draft and cancelled tournaments stay out of manager discovery', () {
    expect(TournamentVisibility.visibleToManager('draft'), isFalse);
    expect(TournamentVisibility.visibleToManager('cancelled'), isFalse);
  });

  test(
    'published, open, and later public tournament states are discoverable',
    () {
      for (final status in TournamentVisibility.managerStatuses) {
        expect(TournamentVisibility.visibleToManager(status), isTrue);
      }
    },
  );
}
