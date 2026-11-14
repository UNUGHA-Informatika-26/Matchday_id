import 'package:flutter_test/flutter_test.dart';
import 'package:matchday_id/features/competition/domain/competition_validation.dart';

void main() {
  group('required input validation', () {
    test('validates tournament fields before the database request', () {
      expect(
        () => CompetitionValidation.validateTournament({
          'name': 'Cup',
          'max_teams': 8,
          'registration_fee': 25000,
          'competition_format': 'league',
          'status': 'registration_open',
          'start_date': '2026-11-10',
          'end_date': '2026-11-12',
          'registration_deadline': '2026-11-09T20:00:00',
        }),
        returnsNormally,
      );
      expect(
        () => CompetitionValidation.validateTournament({
          'name': 'Cup',
          'max_teams': 1,
        }),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => CompetitionValidation.validateTournament({
          'name': 'Cup',
          'start_date': '2026-11-10',
          'registration_deadline': '2026-11-11T00:00:00',
        }),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => CompetitionValidation.validateTournament({
          'name': 'Cup',
          'registration_fee': -1,
        }),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => CompetitionValidation.validateTournament({
          'name': 'Cup',
          'start_date': '2026-12-10',
          'end_date': '2026-12-01',
        }),
        throwsA(isA<FormatException>()),
      );
    });
    test('trims valid required names', () {
      expect(
        CompetitionValidation.requiredText('  Matchday Cup ', 'required'),
        'Matchday Cup',
      );
    });

    test('rejects blank required values', () {
      expect(
        () => CompetitionValidation.requiredText('  ', 'Nama wajib diisi.'),
        throwsA(isA<FormatException>()),
      );
    });

    test('accepts an optional capacity or requires a minimum of two', () {
      expect(CompetitionValidation.parseCapacity(''), isNull);
      expect(CompetitionValidation.parseCapacity('12'), 12);
      expect(
        () => CompetitionValidation.parseCapacity('1'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => CompetitionValidation.parseCapacity('abc'),
        throwsA(isA<FormatException>()),
      );
    });

    test('scores are non-negative integers', () {
      expect(CompetitionValidation.parseScore('0'), 0);
      expect(CompetitionValidation.parseScore(' 4 '), 4);
      expect(
        () => CompetitionValidation.parseScore('-1'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => CompetitionValidation.parseScore('1.5'),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('registration decision validation', () {
    test('allows approved and cancelled without a rejection reason', () {
      expect(
        () => CompetitionValidation.validateRegistrationDecision('approved'),
        returnsNormally,
      );
      expect(
        () => CompetitionValidation.validateRegistrationDecision('cancelled'),
        returnsNormally,
      );
    });

    test('requires a reason for rejection and rejects unsupported status', () {
      expect(
        () => CompetitionValidation.validateRegistrationDecision('rejected'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => CompetitionValidation.validateRegistrationDecision(
          'rejected',
          reason: 'Roster tidak sesuai',
        ),
        returnsNormally,
      );
      expect(
        () => CompetitionValidation.validateRegistrationDecision('pending'),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
