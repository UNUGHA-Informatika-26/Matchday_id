import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_colors.dart';
import '../cubit/competition_cubits.dart';
import '../data/competition_repository.dart';
import '../domain/tournament_navigation.dart';
import 'knockout_bracket_board.dart';

class TournamentOperationsScreen extends StatefulWidget {
  const TournamentOperationsScreen({
    super.key,
    required this.tournamentId,
    required this.organizer,
    this.currentUserId,
    this.tournament,
    this.managerTeams,
    this.allowRegistration = false,
  });
  final String tournamentId;
  final bool organizer;
  final String? currentUserId;
  final Map<String, dynamic>? tournament;
  final List<Map<String, dynamic>>? managerTeams;
  final bool allowRegistration;

  @override
  State<TournamentOperationsScreen> createState() =>
      _TournamentOperationsScreenState();
}

class _TournamentOperationsScreenState
    extends State<TournamentOperationsScreen> {
  Map<String, dynamic>? _tournament;

  @override
  void initState() {
    super.initState();
    _tournament = widget.tournament;
  }

  @override
  void didUpdateWidget(covariant TournamentOperationsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tournament != widget.tournament) {
      _tournament = widget.tournament;
    }
  }

  bool _canEditTournament(BuildContext context) {
    if (!widget.organizer ||
        _tournament == null ||
        const {'completed', 'cancelled'}.contains(_tournament?['status'])) {
      return false;
    }
    var userId = widget.currentUserId;
    if (userId == null) {
      try {
        userId = context.read<CompetitionRepository>().userId;
      } catch (_) {
        return false;
      }
    }
    return _tournament?['organizer_id'] == userId;
  }

  Future<void> _editTournament() async {
    final saved = await context.push<bool>(
      '/tournaments/${widget.tournamentId}/edit',
      extra: _tournament,
    );
    if (saved != true || !mounted) return;

    final cubit = context.read<TournamentCubit>();
    await cubit.load(tournamentId: widget.tournamentId);
    if (!mounted) return;
    if (cubit.state.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Turnamen tersimpan, tetapi detail belum termuat ulang: ${cubit.state.error}',
          ),
        ),
      );
      return;
    }

    if (cubit.state.items.isNotEmpty) {
      setState(() => _tournament = cubit.state.items.first);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Perubahan turnamen berhasil disimpan.')),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Turnamen tersimpan. Kembali lalu buka kembali detailnya.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canEditTournament = _canEditTournament(context);
    final format = '${_tournament?['competition_format'] ?? 'league'}';
    final hasGroups = format == 'group_knockout';
    final hasKnockout = format == 'knockout' || hasGroups;
    final hasStandings = format == 'league' || hasGroups;
    final tabs = TournamentNavigation.sections(
      organizer: widget.organizer,
      format: format,
    );
    final pages = <Widget>[
      _TournamentOverviewTab(
        tournamentId: widget.tournamentId,
        tournament: _tournament,
        organizer: widget.organizer,
        canEditTournament: canEditTournament,
        onEditTournament: canEditTournament ? _editTournament : null,
        managerTeams: widget.managerTeams,
        allowRegistration: widget.allowRegistration,
        matchesTabIndex: widget.organizer ? tabs.indexOf('Pertandingan') : null,
      ),
    ];
    if (widget.organizer) {
      pages.add(_TournamentRegistrationsTab(tournamentId: widget.tournamentId));
    }
    if (widget.organizer && hasGroups) {
      pages.add(_GroupsTab(tournamentId: widget.tournamentId));
    }
    pages.add(
      _MatchesTab(
        tournamentId: widget.tournamentId,
        organizer: widget.organizer,
      ),
    );
    if (hasKnockout) {
      pages.add(_BracketMatchesTab(tournamentId: widget.tournamentId));
    }
    if (hasStandings) {
      pages.add(_StandingsTab(tournamentId: widget.tournamentId));
    }
    pages.add(
      _AnnouncementsTab(
        tournamentId: widget.tournamentId,
        organizer: widget.organizer,
      ),
    );
    pages.add(
      _DisputesTab(
        tournamentId: widget.tournamentId,
        organizer: widget.organizer,
        managerTeamIds:
            widget.managerTeams?.map((team) => '${team['id']}').toSet() ??
            const <String>{},
      ),
    );
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _tournament?['name'] as String? ??
                (widget.organizer ? 'Kelola turnamen' : 'Detail turnamen'),
          ),
          actions: [
            if (canEditTournament)
              PopupMenuButton<String>(
                tooltip: 'Menu turnamen',
                onSelected: (value) {
                  if (value == 'edit') _editTournament();
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined),
                        SizedBox(width: 12),
                        Text('Edit turnamen'),
                      ],
                    ),
                  ),
                ],
                icon: const Icon(Icons.more_vert),
              ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabs: tabs.map((t) => Tab(text: t)).toList(),
          ),
        ),
        body: TabBarView(children: pages),
      ),
    );
  }
}

class _TournamentOverviewTab extends StatelessWidget {
  const _TournamentOverviewTab({
    required this.tournamentId,
    required this.tournament,
    required this.organizer,
    required this.canEditTournament,
    this.onEditTournament,
    this.managerTeams,
    this.allowRegistration = false,
    this.matchesTabIndex,
  });

  final String tournamentId;
  final Map<String, dynamic>? tournament;
  final bool organizer;
  final bool canEditTournament;
  final VoidCallback? onEditTournament;
  final List<Map<String, dynamic>>? managerTeams;
  final bool allowRegistration;
  final int? matchesTabIndex;

  @override
  Widget build(BuildContext context) {
    final data = tournament ?? const <String, dynamic>{};
    final feeValue = num.tryParse('${data['registration_fee'] ?? 0}') ?? 0;
    final fee = feeValue == 0
        ? 'Gratis'
        : NumberFormat.currency(
            locale: 'id_ID',
            symbol: 'Rp ',
            decimalDigits: 0,
          ).format(feeValue);
    final posterPath = data['poster_url'] as String?;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (posterPath != null && posterPath.isNotEmpty)
                  FutureBuilder<String>(
                    future: context
                        .read<CompetitionRepository>()
                        .signedMediaUrl('tournament-posters', posterPath),
                    builder: (context, snapshot) => ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: SizedBox(
                        height: 190,
                        width: double.infinity,
                        child: snapshot.hasData
                            ? Image.network(
                                snapshot.data!,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    const _TournamentPosterFallback(),
                              )
                            : const _TournamentPosterFallback(),
                      ),
                    ),
                  )
                else
                  const _TournamentPosterFallback(),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _TournamentPill(
                      _tournamentStatus('${data['status'] ?? 'published'}'),
                    ),
                    _TournamentPill(
                      _tournamentFormat(
                        '${data['competition_format'] ?? 'league'}',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '${data['name'] ?? 'Detail turnamen'}',
                  style: const TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '⌖  ${data['location'] ?? 'Lokasi belum ditentukan'}',
                  style: const TextStyle(color: AppColors.secondaryText),
                ),
                if (organizer && canEditTournament) ...[
                  const SizedBox(height: 14),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.settings_outlined,
                            color: AppColors.green,
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Pengaturan turnamen',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                                SizedBox(height: 3),
                                Text(
                                  'Ubah foto, tanggal, kuota, biaya, format, dan informasi lainnya.',
                                  style: TextStyle(
                                    color: AppColors.secondaryText,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.tonalIcon(
                            onPressed: onEditTournament,
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('Ubah'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _TournamentStat(
                        label: 'Biaya pendaftaran',
                        value: fee,
                        icon: Icons.payments_outlined,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _TournamentStat(
                        label: 'Kuota tim',
                        value: data['max_teams']?.toString() ?? 'Terbuka',
                        icon: Icons.groups_2_outlined,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Jadwal penting',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 14),
                        _TournamentDateRow(
                          'Mulai turnamen',
                          data['start_date'],
                        ),
                        const SizedBox(height: 12),
                        _TournamentDateRow('Selesai', data['end_date']),
                        const SizedBox(height: 12),
                        _TournamentDateRow(
                          'Batas pendaftaran',
                          data['registration_deadline'],
                        ),
                      ],
                    ),
                  ),
                ),
                if ('${data['description'] ?? ''}'.trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Tentang turnamen',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${data['description']}',
                            style: const TextStyle(
                              color: AppColors.secondaryText,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (organizer) ...[
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: matchesTabIndex == null
                          ? null
                          : () =>
                                DefaultTabController.of(context)
                                    .animateTo(matchesTabIndex!),
                      icon: const Icon(Icons.calendar_month_outlined),
                      label: const Text('Kelola jadwal dan skor'),
                    ),
                  ),
                ] else if (allowRegistration &&
                    data['status'] == 'registration_open') ...[
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: managerTeams == null || managerTeams!.isEmpty
                          ? () => ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Buat tim terlebih dahulu melalui tab Tim Saya.',
                                ),
                              ),
                            )
                          : () => _registerTeam(context),
                      icon: const Icon(Icons.how_to_reg_outlined),
                      label: Text(
                        managerTeams == null || managerTeams!.isEmpty
                            ? 'Buat tim untuk mendaftar'
                            : 'Daftarkan tim',
                      ),
                    ),
                  ),
                  if (managerTeams == null || managerTeams!.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'Buat tim terlebih dahulu melalui tab Tim Saya.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.secondaryText),
                      ),
                    ),
                ] else if (allowRegistration &&
                    data['status'] == 'published') ...[
                  const SizedBox(height: 16),
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.schedule_outlined),
                      title: Text('Pendaftaran belum dibuka'),
                      subtitle: Text(
                        'Panitia sudah menerbitkan turnamen ini. Silakan coba lagi setelah pendaftaran dibuka.',
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _registerTeam(BuildContext context) async {
    final team = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          children: [
            const Padding(
              padding: EdgeInsets.all(10),
              child: Text(
                'Pilih tim yang akan didaftarkan',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
            ),
            ...(managerTeams ?? const []).map(
              (item) => Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.softSage,
                    child: Icon(Icons.shield_outlined, color: AppColors.green),
                  ),
                  title: Text('${item['name']}'),
                  subtitle: Text('${item['city'] ?? 'Komunitas'}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pop(sheetContext, item),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (team == null || !context.mounted) return;
    final cubit = context.read<RegistrationCubit>();
    final registrationId = await cubit.register(tournamentId, '${team['id']}');
    if (!context.mounted) return;
    if (cubit.state.error != null) {
      final raw = cubit.state.error!.replaceFirst('FormatException: ', '');
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Pendaftaran gagal: $raw')));
      return;
    }
    if (registrationId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pendaftaran belum dapat dibuka. Coba muat ulang.'),
        ),
      );
      return;
    }
    await context.push('/registrations/$registrationId/documents');
    if (context.mounted) context.pop(true);
  }
}

class _TournamentRegistrationsTab extends StatefulWidget {
  const _TournamentRegistrationsTab({required this.tournamentId});
  final String tournamentId;
  @override
  State<_TournamentRegistrationsTab> createState() =>
      _TournamentRegistrationsTabState();
}

class _TournamentRegistrationsTabState
    extends State<_TournamentRegistrationsTab> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<RegistrationCubit>().load(tournamentId: widget.tournamentId);
    });
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocConsumer<RegistrationCubit, FeatureState>(
    listener: (context, state) {
      if (state.message != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(state.message!)));
      } else if (state.error != null) {
        final error = state.error!.toLowerCase();
        final message =
            error.contains('verified') ||
                error.contains('identity card') ||
                error.contains('required player documents')
            ? 'Belum bisa disetujui. Periksa dan verifikasi semua dokumen wajib pemain terlebih dahulu.'
            : 'Pendaftaran tidak dapat diperbarui. Periksa koneksi dan hak akses, lalu coba lagi.';
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    },
    builder: (context, state) => _FeatureList(
      state: state,
      children: [
        const ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            'Pendaftaran peserta',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            'Tinjau status tim yang mengajukan diri ke turnamen ini.',
          ),
        ),
        if (state.items.isEmpty && !state.loading)
          const Card(
            child: ListTile(
              title: Text('Belum ada pendaftaran untuk turnamen ini.'),
            ),
          ),
        ...state.items.map((registration) {
          final team = (registration['teams'] as Map?) ?? const {};
          final status = '${registration['status'] ?? 'pending'}';
          final registeredAt = DateTime.tryParse(
            '${registration['created_at'] ?? ''}',
          );
          return Card(
            child: ExpansionTile(
              leading: SignedMediaAvatar(
                bucket: 'team-logos',
                path: team['logo_url'] as String?,
                fallbackLabel: '${team['name'] ?? 'Tim'}',
              ),
              title: Text('${team['name'] ?? 'Tim'}'),
              subtitle: Text(
                [
                  '${team['city'] ?? 'Lokasi tim belum diatur'}',
                  if (registeredAt != null)
                    DateFormat(
                      'd MMM yyyy, HH:mm',
                      'id_ID',
                    ).format(registeredAt.toLocal()),
                  if (status == 'rejected' &&
                      registration['rejection_reason'] != null)
                    'Alasan: ${registration['rejection_reason']}',
                ].join(' · '),
              ),
              trailing: status == 'pending'
                  ? Wrap(
                      children: [
                        IconButton(
                          tooltip: 'Setujui pendaftaran',
                          icon: const Icon(
                            Icons.check_circle_outline,
                            color: AppColors.success,
                          ),
                          onPressed: state.loading
                              ? null
                              : () => context.read<RegistrationCubit>().decide(
                                  '${registration['id']}',
                                  'approved',
                                ),
                        ),
                        IconButton(
                          tooltip: 'Tolak pendaftaran',
                          icon: const Icon(
                            Icons.cancel_outlined,
                            color: AppColors.error,
                          ),
                          onPressed: state.loading
                              ? null
                              : () => _rejectTournamentRegistration(
                                  context,
                                  '${registration['id']}',
                                ),
                        ),
                      ],
                    )
                  : _TournamentPill(_tournamentStatus(status)),
              onExpansionChanged: (expanded) {
                if (expanded) {
                  context.read<RegistrationRosterCubit>().load(
                    '${registration['id']}',
                  );
                }
              },
              children: [
                if (status == 'pending')
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: () => context.push(
                          '/registrations/${registration['id']}/documents',
                        ),
                        icon: const Icon(Icons.fact_check_outlined),
                        label: const Text('Periksa dokumen pemain'),
                      ),
                    ),
                  ),
                BlocBuilder<RegistrationRosterCubit, RegistrationRosterState>(
                  builder: (context, roster) {
                    final id = '${registration['id']}';
                    if (roster.registrationId != id) {
                      return const ListTile(
                        title: Text('Buka detail untuk memuat roster tim.'),
                      );
                    }
                    if (roster.loading) {
                      return const Padding(
                        padding: EdgeInsets.all(20),
                        child: CircularProgressIndicator(),
                      );
                    }
                    if (roster.error != null) {
                      return ListTile(
                        title: const Text('Roster tidak dapat dimuat'),
                        subtitle: Text(roster.error!),
                        trailing: IconButton(
                          tooltip: 'Coba lagi',
                          icon: const Icon(Icons.refresh),
                          onPressed: () =>
                              context.read<RegistrationRosterCubit>().load(id),
                        ),
                      );
                    }
                    if (roster.players.isEmpty) {
                      return const ListTile(
                        title: Text('Roster belum tersedia untuk tim ini.'),
                      );
                    }
                    return Column(
                      children: [
                        const ListTile(dense: true, title: Text('Roster tim')),
                        ...roster.players.map(
                          (player) => ListTile(
                            dense: true,
                            leading: Text('${player['jersey_number'] ?? '—'}'),
                            title: Text('${player['player_name']}'),
                            subtitle: Text(
                              _playerPosition(
                                '${player['player_position'] ?? ''}',
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                if (status == 'pending')
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: state.loading
                              ? null
                              : () => context.read<RegistrationCubit>().decide(
                                  '${registration['id']}',
                                  'approved',
                                ),
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('Setujui tim'),
                        ),
                        OutlinedButton.icon(
                          onPressed: state.loading
                              ? null
                              : () => _rejectTournamentRegistration(
                                  context,
                                  '${registration['id']}',
                                ),
                          icon: const Icon(Icons.cancel_outlined),
                          label: const Text('Tolak pendaftaran'),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          );
        }),
      ],
    ),
  );
}

class _BracketMatchesTab extends StatefulWidget {
  const _BracketMatchesTab({required this.tournamentId});
  final String tournamentId;
  @override
  State<_BracketMatchesTab> createState() => _BracketMatchesTabState();
}

class _BracketMatchesTabState extends State<_BracketMatchesTab> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<MatchCubit>().load(tournamentId: widget.tournamentId);
    });
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<MatchCubit, FeatureState>(
    builder: (context, state) {
      if (state.loading && state.items.isEmpty) {
        return const Center(child: CircularProgressIndicator());
      }
      if (state.error != null && state.items.isEmpty) {
        return Center(child: Text('Bagan gagal dimuat: ${state.error}'));
      }
      final matches = state.items.where((m) => m['group_id'] == null).toList();
      if (matches.isEmpty) {
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Bagan belum tersedia. Panitia perlu menjadwalkan pertandingan knockout terlebih dahulu.',
              textAlign: TextAlign.center,
            ),
          ),
        );
      }
      return KnockoutBracketBoard(matches: matches);
    },
  );
}

class _TournamentPosterFallback extends StatelessWidget {
  const _TournamentPosterFallback();
  @override
  Widget build(BuildContext context) => Container(
    height: 190,
    decoration: BoxDecoration(
      color: AppColors.softSage,
      borderRadius: BorderRadius.circular(18),
    ),
    child: const Center(
      child: Icon(
        Icons.emoji_events_outlined,
        color: AppColors.green,
        size: 52,
      ),
    ),
  );
}

class _TournamentPill extends StatelessWidget {
  const _TournamentPill(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
    decoration: BoxDecoration(
      color: AppColors.softSage,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      style: const TextStyle(
        color: AppColors.green,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _TournamentStat extends StatelessWidget {
  const _TournamentStat({
    required this.label,
    required this.value,
    required this.icon,
  });
  final String label, value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(15),
      border: Border.all(color: AppColors.border),
    ),
    child: Row(
      children: [
        Icon(icon, color: AppColors.green, size: 19),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.secondaryText,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _TournamentDateRow extends StatelessWidget {
  const _TournamentDateRow(this.label, this.value);
  final String label;
  final dynamic value;
  @override
  Widget build(BuildContext context) {
    final parsed = value == null ? null : DateTime.tryParse('$value');
    final date = parsed == null
        ? 'Belum ditentukan'
        : DateFormat('d MMM yyyy').format(parsed);
    return Row(
      children: [
        const Icon(Icons.event_outlined, color: AppColors.green, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              color: AppColors.secondaryText,
              fontSize: 13,
            ),
          ),
        ),
        Text(
          date,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ],
    );
  }
}

String _tournamentStatus(String value) => switch (value) {
  'draft' => 'Draft',
  'published' => 'Dipublikasikan',
  'registration_open' => 'Pendaftaran dibuka',
  'registration_closed' => 'Pendaftaran ditutup',
  'pending' => 'Menunggu verifikasi',
  'approved' => 'Disetujui',
  'rejected' => 'Ditolak',
  'ongoing' => 'Berlangsung',
  'completed' => 'Selesai',
  'cancelled' => 'Dibatalkan',
  'scheduled' => 'Dijadwalkan',
  'live' => 'Sedang berlangsung',
  'postponed' => 'Ditunda',
  _ => value,
};

String _playerPosition(String value) => switch (value) {
  'goalkeeper' => 'Kiper',
  'defender' => 'Bek',
  'midfielder' => 'Gelandang',
  'forward' => 'Penyerang',
  '' => 'Posisi belum diatur',
  _ => value,
};

String _tournamentFormat(String value) => switch (value) {
  'league' => 'Liga',
  'knockout' => 'Sistem gugur',
  'group_knockout' => 'Grup + gugur',
  _ => value,
};

class PlayerRosterScreen extends StatefulWidget {
  const PlayerRosterScreen({
    super.key,
    required this.teamId,
    required this.teamName,
  });
  final String teamId, teamName;
  @override
  State<PlayerRosterScreen> createState() => _PlayerRosterScreenState();
}

class _PlayerRosterScreenState extends State<PlayerRosterScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<PlayerCubit>().load(widget.teamId),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.teamName),
      actions: [
        IconButton(
          tooltip: 'Formasi Tim',
          onPressed: () => context.push(
            '/teams/${widget.teamId}/formations',
            extra: widget.teamName,
          ),
          icon: const Icon(Icons.sports_soccer),
        ),
        IconButton(
          tooltip: 'Kelola manager',
          onPressed: () => context.push(
            '/teams/${widget.teamId}/members',
            extra: widget.teamName,
          ),
          icon: const Icon(Icons.manage_accounts_outlined),
        ),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => _playerDialog(context, widget.teamId),
      icon: const Icon(Icons.person_add_alt),
      label: const Text('Tambah pemain'),
    ),
    body: BlocBuilder<PlayerCubit, FeatureState>(
      builder: (context, state) => _FeatureList(
        state: state,
        children: [
          if (state.items.isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const CircleAvatar(
                      backgroundColor: AppColors.softSage,
                      child: Icon(Icons.groups_rounded, color: AppColors.green),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Roster tim',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            '${state.items.length} pemain terdaftar',
                            style: const TextStyle(
                              color: AppColors.secondaryText,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.verified_outlined, color: AppColors.green),
                  ],
                ),
              ),
            ),
          ...state.items.map(
            (player) => Card(
              child: ListTile(
                leading: SignedMediaAvatar(
                  bucket: 'player-photos',
                  path: player['photo_url'] as String?,
                  fallbackLabel: '${player['name'] ?? 'Pemain'}',
                ),
                title: Text('${player['name']}'),
                subtitle: Text(
                  'No. ${player['jersey_number'] ?? '-'} · ${_playerPosition('${player['position'] ?? ''}')}',
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (action) {
                    if (action == 'edit') {
                      _playerDialog(context, widget.teamId, player: player);
                    }
                    if (action == 'delete') {
                      _deletePlayer(context, widget.teamId, '${player['id']}');
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'delete', child: Text('Hapus')),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class TeamMembersScreen extends StatefulWidget {
  const TeamMembersScreen({
    super.key,
    required this.teamId,
    required this.teamName,
  });
  final String teamId, teamName;
  @override
  State<TeamMembersScreen> createState() => _TeamMembersScreenState();
}

class _TeamMembersScreenState extends State<TeamMembersScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<TeamMemberCubit>().load(widget.teamId),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Manager · ${widget.teamName}')),
    floatingActionButton: BlocBuilder<TeamMemberCubit, FeatureState>(
      builder: (context, state) => state.canManage
          ? FloatingActionButton.extended(
              onPressed: () => _addManagerDialog(context, widget.teamId),
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Delegasikan manager'),
            )
          : const SizedBox.shrink(),
    ),
    body: BlocBuilder<TeamMemberCubit, FeatureState>(
      builder: (context, state) => _FeatureList(
        state: state,
        children: [
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'Delegasi menggunakan UUID akun yang sudah terdaftar. Hanya pemilik tim yang dapat mengubah daftar manager.',
              style: TextStyle(color: Colors.black54),
            ),
          ),
          ...state.items.map(
            (m) => Card(
              child: ListTile(
                leading: const Icon(Icons.manage_accounts_outlined),
                title: Text('${m['member_role']}'),
                subtitle: SelectableText('${m['user_id']}'),
                trailing: state.canManage
                    ? IconButton(
                        tooltip: 'Hapus delegasi',
                        onPressed: () => _runFeature(
                          context,
                          context.read<TeamMemberCubit>(),
                          () => context.read<TeamMemberCubit>().remove(
                            '${m['id']}',
                          ),
                        ),
                        icon: const Icon(Icons.person_remove_alt_1),
                      )
                    : null,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _GroupsTab extends StatefulWidget {
  const _GroupsTab({required this.tournamentId});
  final String tournamentId;
  @override
  State<_GroupsTab> createState() => _GroupsTabState();
}

class _GroupsTabState extends State<_GroupsTab> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<GroupCubit>().load(widget.tournamentId);
      context.read<RegistrationCubit>().load(tournamentId: widget.tournamentId);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => _groupNameDialog(
        context,
        'Nama grup',
        tournamentId: widget.tournamentId,
      ),
      icon: const Icon(Icons.add),
      label: const Text('Buat grup'),
    ),
    body: BlocBuilder<GroupCubit, FeatureState>(
      builder: (context, state) => _FeatureList(
        state: state,
        children: state.items
            .map(
              (group) => Card(
                child: ExpansionTile(
                  title: Text('${group['name']}'),
                  leading: PopupMenuButton<String>(
                    tooltip: 'Aksi grup',
                    onSelected: (action) {
                      if (action == 'edit') {
                        _groupNameDialog(
                          context,
                          'Nama grup',
                          tournamentId: widget.tournamentId,
                          group: group,
                        );
                      } else if (action == 'delete') {
                        _deleteGroup(context, '${group['id']}');
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Ubah nama')),
                      PopupMenuItem(value: 'delete', child: Text('Hapus grup')),
                    ],
                  ),
                  children: [
                    ...(group['group_teams'] as List? ?? const []).map(
                      (entry) => ListTile(
                        title: Text(
                          '${(entry['teams'] as Map?)?['name'] ?? 'Tim'}',
                        ),
                        trailing: IconButton(
                          tooltip: 'Keluarkan dari grup',
                          icon: const Icon(Icons.remove_circle_outline),
                          onPressed: () => _unassignGroupTeam(
                            context,
                            '${group['id']}',
                            '${entry['team_id']}',
                          ),
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () =>
                            _assignDialog(context, widget.tournamentId, group),
                        icon: const Icon(Icons.group_add),
                        label: const Text('Tempatkan tim'),
                      ),
                    ),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    ),
  );
}

class _MatchesTab extends StatefulWidget {
  const _MatchesTab({required this.tournamentId, required this.organizer});
  final String tournamentId;
  final bool organizer;
  @override
  State<_MatchesTab> createState() => _MatchesTabState();
}

class _MatchesTabState extends State<_MatchesTab> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<MatchCubit>().load(tournamentId: widget.tournamentId);
      context.read<RegistrationCubit>().load(tournamentId: widget.tournamentId);
      context.read<GroupCubit>().load(widget.tournamentId);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    floatingActionButton: widget.organizer
        ? FloatingActionButton.extended(
            onPressed: () => _scheduleDialog(context, widget.tournamentId),
            icon: const Icon(Icons.event),
            label: const Text('Jadwalkan'),
          )
        : null,
    body: BlocBuilder<MatchCubit, FeatureState>(
      builder: (context, state) => _FeatureList(
        state: state,
        children: state.items.map((m) {
          final done = m['status'] == 'completed';
          final home = (m['home'] as Map?)?['name'] ?? 'Tim kandang';
          final away = (m['away'] as Map?)?['name'] ?? 'Tim tandang';
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      _TournamentPill(
                        done ? 'Selesai' : _tournamentStatus('${m['status']}'),
                      ),
                      const Spacer(),
                      if (widget.organizer)
                        PopupMenuButton<String>(
                          onSelected: (action) {
                            if (action == 'score') _scoreDialog(context, m);
                            if (action == 'schedule') {
                              _scheduleDialog(
                                context,
                                widget.tournamentId,
                                match: m,
                              );
                            }
                            if (action == 'delete') {
                              _deleteScheduledMatch(context, '${m['id']}');
                            }
                          },
                          itemBuilder: (_) => [
                            if (!done)
                              const PopupMenuItem(
                                value: 'schedule',
                                child: Text('Edit jadwal'),
                              ),
                            const PopupMenuItem(
                              value: 'score',
                              child: Text('Input/koreksi skor'),
                            ),
                            if (m['status'] == 'scheduled')
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text('Hapus jadwal'),
                              ),
                          ],
                        )
                      else if (done)
                        IconButton(
                          tooltip: 'Ajukan keberatan',
                          icon: const Icon(Icons.report_outlined),
                          onPressed: () =>
                              _disputeDialog(context, '${m['id']}'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '$home',
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 12),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.softSage,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          done
                              ? '${m['home_score'] ?? 0}  :  ${m['away_score'] ?? 0}'
                              : 'VS',
                          style: const TextStyle(
                            color: AppColors.green,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          '$away',
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(
                        Icons.event_outlined,
                        size: 16,
                        color: AppColors.secondaryText,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          '${m['match_date'] ?? 'Waktu belum ditentukan'}',
                          style: const TextStyle(
                            color: AppColors.secondaryText,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.location_on_outlined,
                        size: 16,
                        color: AppColors.secondaryText,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          '${m['location'] ?? 'Lokasi belum ditentukan'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.secondaryText,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    ),
  );
}

class _StandingsTab extends StatefulWidget {
  const _StandingsTab({required this.tournamentId});
  final String tournamentId;
  @override
  State<_StandingsTab> createState() => _StandingsTabState();
}

class _StandingsTabState extends State<_StandingsTab> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<StandingsCubit>().load(widget.tournamentId),
    );
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<StandingsCubit, FeatureState>(
    builder: (context, state) => _FeatureList(
      state: state,
      children: state.items
          .map(
            (r) => Card(
              child: Padding(
                padding: const EdgeInsets.all(15),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: (r['position'] as num? ?? 99) <= 3
                          ? AppColors.softSage
                          : AppColors.secondaryBackground,
                      foregroundColor: AppColors.green,
                      child: Text(
                        '${r['position']}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${r['team_name']}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'MP ${r['played']}   W ${r['won']}   D ${r['drawn']}   L ${r['lost']}',
                            style: const TextStyle(
                              color: AppColors.secondaryText,
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Gol ${r['goals_for'] ?? 0}:${r['goals_against'] ?? 0}  ·  GD ${r['goal_difference'] ?? 0}',
                            style: const TextStyle(
                              color: AppColors.secondaryText,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      children: [
                        Text(
                          '${r['points']}',
                          style: const TextStyle(
                            color: AppColors.green,
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Text(
                          'POIN',
                          style: TextStyle(
                            color: AppColors.secondaryText,
                            fontSize: 9,
                            letterSpacing: .5,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          )
          .toList(),
    ),
  );
}

class _AnnouncementsTab extends StatefulWidget {
  const _AnnouncementsTab({
    required this.tournamentId,
    required this.organizer,
  });
  final String tournamentId;
  final bool organizer;
  @override
  State<_AnnouncementsTab> createState() => _AnnouncementsTabState();
}

class _AnnouncementsTabState extends State<_AnnouncementsTab> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<AnnouncementCubit>().load(
        tournamentId: widget.tournamentId,
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<MatchCubit>().load(tournamentId: widget.tournamentId);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    floatingActionButton: widget.organizer
        ? FloatingActionButton.extended(
            onPressed: () => _announcementDialog(context, widget.tournamentId),
            icon: const Icon(Icons.campaign_outlined),
            label: const Text('Buat pengumuman'),
          )
        : null,
    body: BlocBuilder<AnnouncementCubit, FeatureState>(
      builder: (context, state) {
        if (state.loading && state.items.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (state.error != null && state.items.isEmpty) {
          return Center(child: Text('Pengumuman gagal dimuat: ${state.error}'));
        }
        if (state.items.isEmpty) {
          return BlocBuilder<MatchCubit, FeatureState>(
            builder: (context, matchState) {
              final finals = matchState.items.where((match) {
                final round = '${match['round_name'] ?? ''}'.toLowerCase();
                return match['group_id'] == null &&
                    round.contains('final') &&
                    !round.contains('semi') &&
                    match['status'] == 'completed' &&
                    match['home_score'] != null &&
                    match['away_score'] != null &&
                    match['home_score'] != match['away_score'];
              }).toList();
              final finalMatch = finals.isEmpty ? null : finals.first;
              final home = finalMatch?['home'];
              final away = finalMatch?['away'];
              final homeName = home is Map ? home['name'] : null;
              final awayName = away is Map ? away['name'] : null;
              final champion = finalMatch == null
                  ? null
                  : ((finalMatch['home_score'] as num) >
                            (finalMatch['away_score'] as num)
                        ? homeName
                        : awayName);
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircleAvatar(
                          radius: 32,
                          backgroundColor: AppColors.softSage,
                          child: Icon(
                            Icons.campaign_outlined,
                            color: AppColors.green,
                            size: 30,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          widget.organizer
                              ? 'Belum ada pengumuman'
                              : 'Panitia belum menerbitkan pengumuman',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          widget.organizer
                              ? 'Bagikan informasi penting turnamen kepada seluruh peserta lewat tombol Buat pengumuman.'
                              : 'Informasi jadwal, verifikasi, dan hasil akan tampil di sini setelah diumumkan panitia.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.secondaryText,
                            height: 1.4,
                          ),
                        ),
                        if (widget.organizer && champion != null) ...[
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: () async {
                              await context.read<AnnouncementCubit>().save(
                                widget.tournamentId,
                                'Juara Turnamen',
                                'Selamat kepada $champion yang menjadi juara turnamen ini. Terima kasih kepada seluruh tim yang telah berpartisipasi.',
                              );
                              if (!context.mounted) return;
                              final result = context
                                  .read<AnnouncementCubit>()
                                  .state;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    result.error == null
                                        ? 'Pengumuman juara berhasil diterbitkan.'
                                        : 'Pengumuman gagal diterbitkan: ${result.error}',
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.emoji_events_outlined),
                            label: Text('Umumkan juara: $champion'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        }
        return _FeatureList(
          state: state,
          children: state.items
              .map(
                (a) => Card(
                  child: ListTile(
                    title: Text('${a['title']}'),
                    subtitle: Text('${a['content']}'),
                    trailing: widget.organizer
                        ? PopupMenuButton<String>(
                            tooltip: 'Aksi pengumuman',
                            onSelected: (action) {
                              if (action == 'edit') {
                                _announcementDialog(
                                  context,
                                  widget.tournamentId,
                                  announcement: a,
                                );
                              } else if (action == 'delete') {
                                _deleteAnnouncement(context, '${a['id']}');
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'edit',
                                child: Text('Edit pengumuman'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Hapus pengumuman'),
                              ),
                            ],
                          )
                        : null,
                  ),
                ),
              )
              .toList(),
        );
      },
    ),
  );
}

class _DisputesTab extends StatefulWidget {
  const _DisputesTab({
    required this.tournamentId,
    required this.organizer,
    this.managerTeamIds = const {},
  });
  final String tournamentId;
  final bool organizer;
  final Set<String> managerTeamIds;
  @override
  State<_DisputesTab> createState() => _DisputesTabState();
}

class _DisputesTabState extends State<_DisputesTab> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ResultDisputeCubit>().load(
        tournamentId: widget.tournamentId,
      );
      if (!widget.organizer) {
        context.read<MatchCubit>().load(tournamentId: widget.tournamentId);
      }
    });
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<ResultDisputeCubit, FeatureState>(
    builder: (context, state) {
      final reports = state.items.map((report) {
        final match = (report['matches'] as Map?) ?? {};
        final status = '${report['status'] ?? 'pending'}';
        return Card(
          child: ListTile(
            leading: const Icon(Icons.fact_check_outlined),
            title: Text(
              'Laporan ${_disputeStatusLabel(status)} · '
              '${match['home_score'] ?? '?'}–${match['away_score'] ?? '?'}',
            ),
            subtitle: Text(
              '${report['reason'] ?? ''}'
              '${report['response'] == null ? '' : '\nTanggapan panitia: ${report['response']}'}',
            ),
            trailing: widget.organizer && status == 'pending'
                ? PopupMenuButton<String>(
                    tooltip: 'Tinjau laporan',
                    onSelected: (status) =>
                        _responseDialog(context, '${report['id']}', status),
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'accepted',
                        child: Text('Terima koreksi'),
                      ),
                      PopupMenuItem(
                        value: 'rejected',
                        child: Text('Tolak koreksi'),
                      ),
                    ],
                  )
                : null,
          ),
        );
      }).toList();

      final intro = Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                widget.organizer
                    ? Icons.fact_check_outlined
                    : Icons.info_outline_rounded,
                color: AppColors.green,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.organizer
                      ? 'Tinjau laporan manager jika skor akhir yang tercatat berbeda dari hasil di lapangan. Terima koreksi jika valid atau tolak dengan tanggapan.'
                      : 'Kirim laporan jika skor akhir yang tampil tidak sesuai hasil pertandingan. Panitia turnamen akan memeriksa alasan dan bukti yang kamu lampirkan.',
                  style: const TextStyle(color: AppColors.secondaryText),
                ),
              ),
            ],
          ),
        ),
      );

      if (widget.organizer) {
        return _FeatureList(
          state: state,
          children: [
            intro,
            if (reports.isEmpty)
              const _NoDisputeReports(
                text: 'Belum ada laporan hasil dari manager.',
              ),
            ...reports,
          ],
        );
      }

      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          intro,
          const SizedBox(height: 18),
          Text(
            'Pertandingan selesai',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          BlocBuilder<MatchCubit, FeatureState>(
            builder: (context, matchState) {
              if (matchState.loading && matchState.items.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (matchState.error != null && matchState.items.isEmpty) {
                return _NoDisputeReports(
                  text: 'Jadwal tidak dapat dimuat: ${matchState.error}',
                );
              }
              final completed = matchState.items.where((match) {
                if (match['status'] != 'completed') return false;
                final home = '${match['home_team_id'] ?? ''}';
                final away = '${match['away_team_id'] ?? ''}';
                return widget.managerTeamIds.contains(home) ||
                    widget.managerTeamIds.contains(away);
              }).toList();
              if (completed.isEmpty) {
                return const _NoDisputeReports(
                  text: 'Belum ada pertandingan timmu yang selesai dan bisa dilaporkan.',
                );
              }
              return Column(
                children: completed.map((match) {
                  final submitted = state.items.any(
                    (report) => report['match_id'] == match['id'],
                  );
                  final home =
                      (match['home'] as Map?)?['name'] ?? 'Tim kandang';
                  final away =
                      (match['away'] as Map?)?['name'] ?? 'Tim tandang';
                  return Card(
                    child: ListTile(
                      title: Text(
                        '$home  ${match['home_score'] ?? '-'}–${match['away_score'] ?? '-'}  $away',
                      ),
                      subtitle: Text(
                        match['round_name'] as String? ??
                            'Pertandingan selesai',
                      ),
                      trailing: submitted
                          ? const Chip(label: Text('Sudah dilaporkan'))
                          : TextButton.icon(
                              onPressed: () =>
                                  _disputeDialog(context, '${match['id']}'),
                              icon: const Icon(Icons.flag_outlined),
                              label: const Text('Laporkan skor'),
                            ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 18),
          Text(
            'Laporan saya',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          if (state.loading && state.items.isEmpty)
            const Center(child: CircularProgressIndicator())
          else if (state.error != null && state.items.isEmpty)
            _NoDisputeReports(
              text: 'Laporan tidak dapat dimuat: ${state.error}',
            )
          else if (reports.isEmpty)
            const _NoDisputeReports(
              text: 'Koreksi yang kamu ajukan akan muncul di sini.',
            )
          else
            ...reports,
        ],
      );
    },
  );
}

class _NoDisputeReports extends StatelessWidget {
  const _NoDisputeReports({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Text(text, style: const TextStyle(color: AppColors.secondaryText)),
    ),
  );
}

String _disputeStatusLabel(String status) => switch (status) {
  'pending' => 'menunggu ditinjau',
  'reviewed' => 'sedang ditinjau',
  'accepted' => 'koreksi diterima',
  'rejected' => 'koreksi ditolak',
  _ => status,
};

class _FeatureList extends StatelessWidget {
  const _FeatureList({required this.state, required this.children});
  final FeatureState state;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    if (state.loading && state.items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.error != null && state.items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(state.error!),
        ),
      );
    }
    if (children.isEmpty && state.error == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: const BoxDecoration(
                  color: AppColors.softSage,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.sports_soccer_outlined,
                  color: AppColors.green,
                  size: 30,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Belum ada data',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 5),
              const Text(
                'Data akan muncul di sini setelah ditambahkan.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.secondaryText),
              ),
            ],
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      children: [
        if (state.error != null)
          Card(
            color: Colors.red.shade50,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(state.error!),
            ),
          ),
        ...children,
      ],
    );
  }
}

class SignedMediaAvatar extends StatefulWidget {
  const SignedMediaAvatar({
    super.key,
    required this.bucket,
    required this.path,
    this.fallbackLabel,
  });
  final String bucket;
  final String? path;
  final String? fallbackLabel;
  @override
  State<SignedMediaAvatar> createState() => _SignedMediaAvatarState();
}

class _SignedMediaAvatarState extends State<SignedMediaAvatar> {
  Future<String>? _signed;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant SignedMediaAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path || oldWidget.bucket != widget.bucket) {
      _load();
    }
  }

  void _load() {
    final path = widget.path;
    _signed = path == null || path.isEmpty
        ? null
        : context.read<CompetitionRepository>().signedMediaUrl(
            widget.bucket,
            path,
          );
  }

  @override
  Widget build(BuildContext context) {
    if (_signed == null) {
      return _placeholder(context);
    }
    return FutureBuilder<String>(
      future: _signed,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _placeholder(context);
        }
        if (!snapshot.hasData) {
          return const CircleAvatar(
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        return CircleAvatar(
          backgroundColor: Theme.of(context)
              .colorScheme
              .surfaceContainerHighest,
          child: ClipOval(
            child: Image.network(
              snapshot.data!,
              width: 48,
              height: 48,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) =>
                  _placeholder(context, clip: true),
            ),
          ),
        );
      },
    );
  }

  Widget _placeholder(BuildContext context, {bool clip = false}) {
    final words = (widget.fallbackLabel ?? '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .take(2)
        .toList();
    final initials = words
        .map((word) => String.fromCharCode(word.runes.first).toUpperCase())
        .join();
    final content = initials.isEmpty
        ? Icon(
            widget.bucket == 'tournament-posters'
                ? Icons.emoji_events_outlined
                : Icons.sports_soccer_outlined,
            color: AppColors.primaryBlue,
            size: 20,
          )
        : Text(
            initials,
            style: const TextStyle(
              color: AppColors.primaryBlue,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          );
    return CircleAvatar(
      backgroundColor: AppColors.softBlue,
      child: clip ? Center(child: content) : content,
    );
  }
}

Future<void> _textDialog(
  BuildContext context,
  String title,
  Future<void> Function(String) save, {
  FeatureCubit? cubit,
}) async {
  final c = TextEditingController();
  final v = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        decoration: InputDecoration(labelText: title),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, c.text),
          child: const Text('Simpan'),
        ),
      ],
    ),
  );
  if (v != null && context.mounted) {
    if (cubit == null) {
      await _run(context, () => save(v));
    } else {
      await _runFeature(context, cubit, () => save(v));
    }
  }
}

Future<void> _rejectTournamentRegistration(
  BuildContext context,
  String id,
) async {
  final reason = TextEditingController();
  final value = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Alasan penolakan'),
      content: TextField(
        controller: reason,
        minLines: 2,
        maxLines: 4,
        decoration: const InputDecoration(labelText: 'Alasan (wajib)'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, reason.text.trim()),
          child: const Text('Tolak'),
        ),
      ],
    ),
  );
  if (value == null || value.trim().isEmpty || !context.mounted) return;
  final cubit = context.read<RegistrationCubit>();
  await cubit.decide(id, 'rejected', reason: value.trim());
  if (!context.mounted) return;
  if (cubit.state.error != null) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Gagal menolak: ${cubit.state.error}')),
    );
  } else {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Pendaftaran ditolak.')));
  }
}

Future<void> _addManagerDialog(BuildContext context, String teamId) =>
    _textDialog(
      context,
      'UUID akun manager',
      (userId) => context.read<TeamMemberCubit>().addManager(teamId, userId),
      cubit: context.read<TeamMemberCubit>(),
    );

Future<void> _playerDialog(
  BuildContext context,
  String teamId, {
  Map<String, dynamic>? player,
}) async {
  final playerCubit = context.read<PlayerCubit>();
  final storageCubit = context.read<StorageCubit>();
  final name = TextEditingController(text: player?['name'] as String?);
  final number = TextEditingController(
    text: player?['jersey_number']?.toString(),
  );
  String? position = player?['position'] as String?;
  XFile? photo;
  final result = await showDialog<List<String>>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(player == null ? 'Tambah pemain' : 'Edit pemain'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Nama'),
            ),
            TextField(
              controller: number,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Nomor punggung'),
            ),
            DropdownButtonFormField<String>(
              initialValue: position,
              items: const [
                DropdownMenuItem(value: 'goalkeeper', child: Text('Kiper')),
                DropdownMenuItem(value: 'defender', child: Text('Bek')),
                DropdownMenuItem(value: 'midfielder', child: Text('Gelandang')),
                DropdownMenuItem(value: 'forward', child: Text('Penyerang')),
              ],
              onChanged: (v) => setState(() => position = v),
              decoration: const InputDecoration(labelText: 'Posisi'),
            ),
            TextButton.icon(
              onPressed: () async {
                final file = await ImagePicker().pickImage(
                  source: ImageSource.gallery,
                  maxWidth: 1200,
                  maxHeight: 1600,
                  imageQuality: 82,
                );
                if (file != null) setState(() => photo = file);
              },
              icon: const Icon(Icons.image_outlined),
              label: Text(photo?.name ?? 'Foto pemain (opsional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(d, [name.text, number.text, position ?? '']),
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  );
  if (result == null || !context.mounted) return;
  final id = player?['id'] as String?;
  await playerCubit.save(teamId, {
    'name': result[0],
    'jersey_number': int.tryParse(result[1]),
    'position': result[2].isEmpty ? null : result[2],
  }, id: id);
  if (!context.mounted) return;
  if (playerCubit.state.error != null) {
    _snack(context, 'Gagal menyimpan pemain: ${playerCubit.state.error}');
    return;
  }
  if (photo != null) {
    final mediaPath = await storageCubit.upload(
      bucket: 'player-photos',
      pathPrefix: teamId,
      file: photo!,
    );
    if (!context.mounted) return;
    if (mediaPath == null) {
      _snack(context, storageCubit.state.error ?? 'Upload foto gagal.');
      return;
    }
    await playerCubit.save(teamId, {'photo_url': mediaPath}, id: id);
    if (playerCubit.state.error != null && context.mounted) {
      _snack(
        context,
        'Foto terunggah, tetapi gagal disimpan: ${playerCubit.state.error}',
      );
    }
  }
}

Future<void> _deletePlayer(
  BuildContext context,
  String teamId,
  String playerId,
) async {
  if (!await _confirmAction(
    context,
    title: 'Hapus pemain?',
    message: 'Data pemain ini akan dihapus dari roster tim.',
    confirmLabel: 'Hapus pemain',
  )) {
    return;
  }
  if (!context.mounted) return;
  final cubit = context.read<PlayerCubit>();
  await _runFeature(context, cubit, () => cubit.delete(teamId, playerId));
}

Future<void> _assignDialog(
  BuildContext context,
  String tournamentId,
  Map<String, dynamic> group,
) async {
  final groupCubit = context.read<GroupCubit>();
  final currentGroups = groupCubit.state.items;
  final alreadyAssigned = currentGroups
      .expand((item) => item['group_teams'] as List? ?? const [])
      .map((item) => '${item['team_id']}')
      .toSet();
  final registrations = context
      .read<RegistrationCubit>()
      .state
      .items
      .where(
        (r) =>
            r['status'] == 'approved' &&
            !alreadyAssigned.contains('${r['team_id']}'),
      )
      .toList();
  if (registrations.isEmpty) {
    _snack(
      context,
      'Semua tim disetujui sudah masuk grup atau belum ada peserta.',
    );
    return;
  }
  String? teamId;
  final picked = await showDialog<String>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text('Tempatkan tim · ${group['name']}'),
        content: DropdownButtonFormField<String>(
          items: registrations
              .map(
                (r) => DropdownMenuItem(
                  value: '${r['team_id']}',
                  child: Text('${(r['teams'] as Map?)?['name'] ?? 'Tim'}'),
                ),
              )
              .toList(),
          onChanged: (v) => setState(() => teamId = v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, teamId),
            child: const Text('Tempatkan'),
          ),
        ],
      ),
    ),
  );
  if (picked != null && context.mounted) {
    await _runFeature(
      context,
      groupCubit,
      () => groupCubit.assign(tournamentId, '${group['id']}', picked),
    );
  }
}

Future<void> _groupNameDialog(
  BuildContext context,
  String title, {
  required String tournamentId,
  Map<String, dynamic>? group,
}) async {
  final name = TextEditingController(text: group?['name'] as String? ?? '');
  final value = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(group == null ? title : 'Ubah nama grup'),
      content: TextField(
        controller: name,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Nama grup'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, name.text.trim()),
          child: const Text('Simpan'),
        ),
      ],
    ),
  );
  if (value == null || !context.mounted) return;
  final cubit = context.read<GroupCubit>();
  await _runFeature(
    context,
    cubit,
    () => cubit.save(tournamentId, value, id: group?['id'] as String?),
  );
}

Future<bool> _confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Kembali'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    ) ??
    false;

Future<void> _deleteGroup(BuildContext context, String id) async {
  if (!await _confirmAction(
    context,
    title: 'Hapus grup?',
    message:
        'Grup hanya dapat dihapus jika belum memiliki jadwal pertandingan.',
    confirmLabel: 'Hapus grup',
  )) {
    return;
  }
  if (!context.mounted) return;
  final cubit = context.read<GroupCubit>();
  await _runFeature(context, cubit, () => cubit.delete(id));
}

Future<void> _unassignGroupTeam(
  BuildContext context,
  String groupId,
  String teamId,
) async {
  if (!await _confirmAction(
    context,
    title: 'Keluarkan tim dari grup?',
    message: 'Tim yang sudah dipakai pada jadwal grup tidak dapat dikeluarkan.',
    confirmLabel: 'Keluarkan',
  )) {
    return;
  }
  if (!context.mounted) return;
  final cubit = context.read<GroupCubit>();
  await _runFeature(context, cubit, () => cubit.unassign(groupId, teamId));
}

Future<void> _deleteScheduledMatch(BuildContext context, String id) async {
  if (!await _confirmAction(
    context,
    title: 'Hapus jadwal?',
    message: 'Hanya pertandingan terjadwal yang belum dimainkan dapat dihapus.',
    confirmLabel: 'Hapus jadwal',
  )) {
    return;
  }
  if (!context.mounted) return;
  final cubit = context.read<MatchCubit>();
  await _runFeature(context, cubit, () => cubit.deleteScheduled(id));
}

Future<void> _deleteAnnouncement(BuildContext context, String id) async {
  if (!await _confirmAction(
    context,
    title: 'Hapus pengumuman?',
    message: 'Pengumuman ini tidak akan lagi terlihat oleh peserta turnamen.',
    confirmLabel: 'Hapus',
  )) {
    return;
  }
  if (!context.mounted) return;
  final cubit = context.read<AnnouncementCubit>();
  await _runFeature(context, cubit, () => cubit.delete(id));
}

Future<void> _runFeature(
  BuildContext context,
  FeatureCubit cubit,
  Future<void> Function() action,
) async {
  await action();
  if (!context.mounted) return;
  final error = cubit.state.error;
  _snack(
    context,
    error == null ? 'Perubahan berhasil disimpan.' : 'Gagal: $error',
  );
}

Future<void> _scheduleDialog(
  BuildContext context,
  String tournamentId, {
  Map<String, dynamic>? match,
}) async {
  final registrations = context
      .read<RegistrationCubit>()
      .state
      .items
      .where((r) => r['status'] == 'approved')
      .toList();
  final groups = context.read<GroupCubit>().state.items;
  if (registrations.length < 2) {
    _snack(context, 'Setujui minimal dua tim sebelum membuat jadwal.');
    return;
  }

  String? home = match?['home_team_id'] as String?;
  String? away = match?['away_team_id'] as String?;
  String? groupId = match?['group_id'] as String?;
  final date = TextEditingController(text: match?['match_date']?.toString());
  final venue = TextEditingController(text: match?['location']?.toString());
  final round = TextEditingController(text: match?['round_name']?.toString());
  final result = await showDialog<List<String>>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(match == null ? 'Jadwalkan pertandingan' : 'Edit jadwal'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: home,
                items: registrations
                    .map(
                      (r) => DropdownMenuItem(
                        value: '${r['team_id']}',
                        child: Text(
                          '${(r['teams'] as Map?)?['name'] ?? 'Tim'}',
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setState(() => home = value),
                decoration: const InputDecoration(labelText: 'Tim kandang'),
              ),
              DropdownButtonFormField<String>(
                initialValue: away,
                items: registrations
                    .map(
                      (r) => DropdownMenuItem(
                        value: '${r['team_id']}',
                        child: Text(
                          '${(r['teams'] as Map?)?['name'] ?? 'Tim'}',
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setState(() => away = value),
                decoration: const InputDecoration(labelText: 'Tim tandang'),
              ),
              if (groups.isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: groupId,
                  items: groups
                      .map(
                        (g) => DropdownMenuItem(
                          value: '${g['id']}',
                          child: Text('${g['name']}'),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setState(() => groupId = value),
                  decoration: const InputDecoration(
                    labelText: 'Grup (opsional)',
                  ),
                ),
              TextField(
                controller: date,
                decoration: const InputDecoration(
                  labelText: 'Tanggal & waktu (ISO, opsional)',
                ),
              ),
              TextField(
                controller: venue,
                decoration: const InputDecoration(labelText: 'Lokasi'),
              ),
              TextField(
                controller: round,
                decoration: const InputDecoration(
                  labelText: 'Babak (opsional)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, [
              home ?? '',
              away ?? '',
              date.text,
              venue.text,
              round.text,
              groupId ?? '',
            ]),
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  );
  if (result == null || !context.mounted) return;
  final dateText = result[2].trim();
  final parsedDate = dateText.isEmpty ? null : DateTime.tryParse(dateText);
  if (result[0].isEmpty || result[1].isEmpty || result[0] == result[1]) {
    _snack(context, 'Pilih dua tim yang berbeda.');
    return;
  }
  if (dateText.isNotEmpty && parsedDate == null) {
    _snack(context, 'Gunakan tanggal ISO, misalnya 2026-11-15T15:30:00+07:00.');
    return;
  }
  final cubit = context.read<MatchCubit>();
  await _runFeature(
    context,
    cubit,
    () => cubit.schedule({
      'tournament_id': tournamentId,
      'home_team_id': result[0],
      'away_team_id': result[1],
      'status': match?['status'] ?? 'scheduled',
      'group_id': result[5].isEmpty ? null : result[5],
      'match_date': parsedDate?.toIso8601String(),
      'location': result[3].trim().isEmpty ? null : result[3].trim(),
      'round_name': result[4].trim().isEmpty ? null : result[4].trim(),
    }, id: match?['id'] as String?),
  );
}

Future<void> _scoreDialog(
  BuildContext context,
  Map<String, dynamic> match,
) async {
  final home = TextEditingController(text: match['home_score']?.toString()),
      away = TextEditingController(text: match['away_score']?.toString());
  final result = await showDialog<List<String>>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Input/koreksi skor'),
      content: Row(
        children: [
          Expanded(
            child: TextField(
              controller: home,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Kandang'),
            ),
          ),
          const Padding(padding: EdgeInsets.all(8), child: Text('–')),
          Expanded(
            child: TextField(
              controller: away,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Tandang'),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, [home.text, away.text]),
          child: const Text('Simpan hasil'),
        ),
      ],
    ),
  );
  if (result == null || !context.mounted) return;
  final h = int.tryParse(result[0]), a = int.tryParse(result[1]);
  if (h == null || a == null || h < 0 || a < 0) {
    _snack(context, 'Masukkan skor bilangan bulat nol atau lebih.');
    return;
  }
  final cubit = context.read<MatchCubit>();
  await _runFeature(
    context,
    cubit,
    () => cubit.saveScore('${match['id']}', h, a),
  );
}

Future<void> _announcementDialog(
  BuildContext context,
  String tournamentId, {
  Map<String, dynamic>? announcement,
}) async {
  final title = TextEditingController(text: announcement?['title'] as String?);
  final content = TextEditingController(
    text: announcement?['content'] as String?,
  );
  final result = await showDialog<List<String>>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(announcement == null ? 'Buat pengumuman' : 'Edit pengumuman'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: title,
            decoration: const InputDecoration(labelText: 'Judul'),
          ),
          TextField(
            controller: content,
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(labelText: 'Isi'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, [title.text, content.text]),
          child: Text(announcement == null ? 'Terbitkan' : 'Simpan'),
        ),
      ],
    ),
  );
  if (result != null && context.mounted) {
    final cubit = context.read<AnnouncementCubit>();
    await _runFeature(
      context,
      cubit,
      () => cubit.save(
        tournamentId,
        result[0],
        result[1],
        id: announcement?['id'] as String?,
      ),
    );
  }
}

Future<void> _responseDialog(
  BuildContext context,
  String disputeId,
  String status,
) async {
  final response = TextEditingController();
  final value = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(
        status == 'accepted' ? 'Terima koreksi skor' : 'Tolak koreksi skor',
      ),
      content: TextField(
        controller: response,
        minLines: 2,
        maxLines: 4,
        decoration: const InputDecoration(
          labelText: 'Catatan untuk manager',
          hintText: 'Jelaskan hasil pemeriksaan panitia',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, response.text),
          child: const Text('Kirim keputusan'),
        ),
      ],
    ),
  );
  if (value != null && context.mounted) {
    final cubit = context.read<ResultDisputeCubit>();
    await _runFeature(
      context,
      cubit,
      () => cubit.decide(disputeId, status, value),
    );
  }
}

Future<void> _disputeDialog(BuildContext context, String matchId) async {
  final reason = TextEditingController();
  XFile? evidence;
  final result = await showDialog<String>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Laporkan hasil yang tidak sesuai'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Gunakan fitur ini jika skor akhir di aplikasi berbeda dari hasil di lapangan. Panitia akan meninjau laporanmu.',
              style: TextStyle(color: AppColors.secondaryText),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reason,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Jelaskan perbedaan skor',
                hintText: 'Contoh: skor akhir seharusnya 2–1, bukan 1–1.',
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final file = await ImagePicker().pickImage(
                  source: ImageSource.gallery,
                  maxWidth: 1800,
                  maxHeight: 1800,
                  imageQuality: 82,
                );
                if (file != null) setState(() => evidence = file);
              },
              icon: const Icon(Icons.attach_file),
              label: Text(evidence?.name ?? 'Tambah foto bukti (opsional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, reason.text),
            child: const Text('Kirim laporan'),
          ),
        ],
      ),
    ),
  );
  if (result == null || !context.mounted) return;
  final cubit = context.read<ResultDisputeCubit>();
  await _runFeature(
    context,
    cubit,
    () => cubit.submit(matchId, result, evidenceFile: evidence),
  );
}

Future<void> _run(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
  } catch (error) {
    if (context.mounted) _snack(context, 'Gagal: $error');
  }
}

void _snack(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}
