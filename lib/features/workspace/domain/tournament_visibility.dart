abstract final class TournamentVisibility {
  static const managerStatuses = <String>[
    'published',
    'registration_open',
    'registration_closed',
    'ongoing',
    'completed',
  ];

  static bool visibleToManager(String? status) =>
      status != null && managerStatuses.contains(status);
}
