enum AccountType {
  organizer('organizer'),
  teamManager('team_manager');

  const AccountType(this.databaseValue);
  final String databaseValue;

  static AccountType? parse(Object? value) => switch (value) {
    'organizer' => AccountType.organizer,
    'team_manager' => AccountType.teamManager,
    _ => null,
  };

  /// The database remains authoritative. Signup metadata is only a recovery
  /// source for older profiles whose account type is still NULL.
  static AccountType? resolve({
    required Object? profileValue,
    required Object? signupMetadataValue,
  }) {
    final stored = parse(profileValue);
    if (stored != null) return stored;
    if (profileValue != null) return null;
    return parse(signupMetadataValue);
  }

  bool canOpen(String location) {
    if (location == '/tournaments/new' || location.endsWith('/edit')) {
      return this == AccountType.organizer;
    }
    if (location.endsWith('/players') ||
        location.endsWith('/formations') ||
        location.endsWith('/members')) {
      return this == AccountType.teamManager;
    }
    return true;
  }
}
