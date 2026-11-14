class TournamentNavigation {
  static List<String> sections({
    required bool organizer,
    required String format,
  }) {
    final hasGroups = format == 'group_knockout';
    final hasKnockout = format == 'knockout' || hasGroups;
    final hasStandings = format == 'league' || hasGroups;
    final tabs = <String>['Ringkasan'];
    if (organizer) tabs.add('Pendaftaran');
    if (organizer && hasGroups) tabs.add('Grup');
    tabs.add(organizer ? 'Pertandingan' : 'Jadwal & hasil');
    if (hasKnockout) tabs.add('Bagan');
    if (hasStandings) tabs.add('Klasemen');
    tabs.addAll(['Pengumuman', organizer ? 'Laporan hasil' : 'Koreksi hasil']);
    return tabs;
  }
}
