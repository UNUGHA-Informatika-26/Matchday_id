import 'package:flutter_test/flutter_test.dart';
import 'package:matchday_id/features/competition/domain/tournament_navigation.dart';

void main() {
  test('organizer sections match league, knockout and group formats', () {
    final league = TournamentNavigation.sections(
      organizer: true,
      format: 'league',
    );
    final knockout = TournamentNavigation.sections(
      organizer: true,
      format: 'knockout',
    );
    final groups = TournamentNavigation.sections(
      organizer: true,
      format: 'group_knockout',
    );

    expect(league, containsAll(['Pendaftaran', 'Pertandingan', 'Klasemen']));
    expect(league, isNot(contains('Bagan')));
    expect(knockout, contains('Bagan'));
    expect(knockout, isNot(contains('Klasemen')));
    expect(knockout, isNot(contains('Grup')));
    expect(groups, containsAll(['Grup', 'Bagan', 'Klasemen']));
  });

  test(
    'manager sees read-only labels without organizer registration tools',
    () {
      final manager = TournamentNavigation.sections(
        organizer: false,
        format: 'league',
      );
      expect(manager, contains('Jadwal & hasil'));
      expect(manager, contains('Koreksi hasil'));
      expect(manager, isNot(contains('Keberatan')));
      expect(manager, isNot(contains('Pendaftaran')));
      expect(manager, isNot(contains('Pertandingan')));
    },
  );
}
