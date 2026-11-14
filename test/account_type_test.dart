import 'package:flutter_test/flutter_test.dart';
import 'package:matchday_id/features/auth/domain/account_type.dart';

void main() {
  test('unknown or missing account type is never assigned a default', () {
    expect(AccountType.parse(null), isNull);
    expect(AccountType.parse('admin'), isNull);
    expect(
      AccountType.resolve(profileValue: null, signupMetadataValue: null),
      isNull,
    );
    expect(
      AccountType.resolve(
        profileValue: 'unexpected',
        signupMetadataValue: 'team_manager',
      ),
      isNull,
    );
  });

  test('a missing legacy profile type is recovered from signup choice', () {
    expect(
      AccountType.resolve(
        profileValue: null,
        signupMetadataValue: 'team_manager',
      ),
      AccountType.teamManager,
    );
    expect(
      AccountType.resolve(
        profileValue: 'organizer',
        signupMetadataValue: 'team_manager',
      ),
      AccountType.organizer,
    );
  });

  test('organizer and manager routes are isolated by account type', () {
    expect(AccountType.organizer.canOpen('/tournaments/new'), isTrue);
    expect(AccountType.teamManager.canOpen('/tournaments/new'), isFalse);
    expect(AccountType.teamManager.canOpen('/teams/id/players'), isTrue);
    expect(AccountType.organizer.canOpen('/teams/id/players'), isFalse);
    expect(AccountType.teamManager.canOpen('/tournaments/id'), isTrue);
  });
}
