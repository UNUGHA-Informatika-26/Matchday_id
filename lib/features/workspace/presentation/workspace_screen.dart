import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_colors.dart';
import '../../auth/domain/account_type.dart';
import '../../auth/data/auth_repository.dart';
import '../../activity/cubit/activity_cubit.dart';
import '../../competition/cubit/competition_cubits.dart';
import '../../competition/presentation/competition_screens.dart'
    show SignedMediaAvatar;
import '../cubit/workspace_cubit.dart';

class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({super.key, required this.accountType});
  final AccountType accountType;
  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  int _selectedTab = 0;
  String _organizerFilter = 'Semua';
  String _discoverQuery = '';
  final _tournamentsKey = GlobalKey();
  final _teamsKey = GlobalKey();
  final _discoverKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    context.read<WorkspaceCubit>().setMode(
      widget.accountType == AccountType.organizer
          ? ActivityMode.organizer
          : ActivityMode.teamManager,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.secondaryBackground,
    appBar: AppBar(
      titleSpacing: 24,
      title: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.green,
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Icons.sports_soccer,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 11),
          const Text(
            'MATCHDAY',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              letterSpacing: .5,
            ),
          ),
          const SizedBox(width: 5),
          const Text(
            'ID',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w500,
              color: AppColors.green,
            ),
          ),
        ],
      ),
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(1),
        child: Divider(height: 1, color: AppColors.border),
      ),
      actions: [
        IconButton(
          tooltip: 'Notifikasi',
          onPressed: () => context.push('/notifications'),
          icon: const Icon(Icons.notifications_outlined),
        ),
      ],
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _selectedTab,
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: AppColors.softSage,
      height: 72,
      onDestinationSelected: (index) {
        if (index == 3) {
          setState(() => _selectedTab = index);
          context.push('/profile-setup').whenComplete(() {
            if (mounted) setState(() => _selectedTab = 0);
          });
          return;
        }
        setState(() => _selectedTab = index);
      },
      destinations: widget.accountType == AccountType.organizer
          ? const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Beranda',
              ),
              NavigationDestination(
                icon: Icon(Icons.emoji_events_outlined),
                selectedIcon: Icon(Icons.emoji_events_rounded),
                label: 'Turnamen',
              ),
              NavigationDestination(
                icon: Icon(Icons.fact_check_outlined),
                selectedIcon: Icon(Icons.fact_check_rounded),
                label: 'Pendaftaran',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: 'Profil',
              ),
            ]
          : const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Beranda',
              ),
              NavigationDestination(
                icon: Icon(Icons.search_rounded),
                selectedIcon: Icon(Icons.search_rounded),
                label: 'Jelajahi',
              ),
              NavigationDestination(
                icon: Icon(Icons.groups_outlined),
                selectedIcon: Icon(Icons.groups_rounded),
                label: 'Tim Saya',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: 'Profil',
              ),
            ],
    ),
    body: BlocBuilder<WorkspaceCubit, WorkspaceState>(
      builder: (context, s) {
        final cubit = context.read<WorkspaceCubit>();
        return LayoutBuilder(
          builder: (context, constraints) => RefreshIndicator(
            onRefresh: cubit.load,
            child: ListView(
              padding: EdgeInsets.symmetric(
                horizontal: constraints.maxWidth < 600 ? 18 : 32,
                vertical: constraints.maxWidth < 600 ? 20 : 28,
              ),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1120),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (s.error != null)
                          _ErrorCard(
                            message: 'Data tidak dapat dimuat. Periksa koneksi lalu coba lagi.',
                            onRetry: cubit.load,
                          )
                        else if (s.loading)
                          const Center(
                            child: Padding(
                              padding: EdgeInsets.all(56),
                              child: CircularProgressIndicator(),
                            ),
                          )
                        else if (s.mode == ActivityMode.organizer)
                          _OrganizerDashboard(
                            state: s,
                            displayName: _displayName(context),
                            selectedTab: _selectedTab,
                            filter: _organizerFilter,
                            tournamentsKey: _tournamentsKey,
                            onFilterChanged: (value) =>
                                setState(() => _organizerFilter = value),
                          )
                        else
                          _ManagerDashboard(
                            state: s,
                            displayName: _displayName(context),
                            selectedTab: _selectedTab,
                            searchQuery: _discoverQuery,
                            teamsKey: _teamsKey,
                            discoverKey: _discoverKey,
                            onExplore: () => setState(() => _selectedTab = 1),
                            onCreateTeam: () => _createTeam(context),
                            onSearchChanged: (value) =>
                                setState(() => _discoverQuery = value),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _OrganizerDashboard extends StatelessWidget {
  const _OrganizerDashboard({
    required this.state,
    required this.displayName,
    required this.selectedTab,
    required this.filter,
    required this.tournamentsKey,
    required this.onFilterChanged,
  });
  final WorkspaceState state;
  final String displayName;
  final int selectedTab;
  final String filter;
  final ValueChanged<String> onFilterChanged;
  final GlobalKey tournamentsKey;
  @override
  Widget build(BuildContext context) {
    final pending = state.registrations
        .where((r) => r['status'] == 'pending')
        .length;
    final approved = state.registrations
        .where((r) => r['status'] == 'approved')
        .length;
    final visibleTournaments = state.tournaments.where((t) {
      final status = '${t['status']}';
      return switch (filter) {
        'Draft' => status == 'draft',
        'Pendaftaran' =>
          status == 'published' ||
              status == 'registration_open' ||
              status == 'registration_closed',
        'Berlangsung' => status == 'ongoing',
        'Selesai' => status == 'completed' || status == 'cancelled',
        _ => true,
      };
    }).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _DashboardIntro(
          displayName: displayName,
          roleLabel: selectedTab == 2
              ? 'PENDAFTARAN TURNAMEN'
              : 'RUANG KERJA PANITIA',
          subtitle: selectedTab == 1
              ? 'Kelola turnamen dan periksa pendaftaran.'
              : selectedTab == 2
              ? 'Periksa dan verifikasi pendaftaran tim.'
              : 'Kelola turnamen, peserta, dan pertandinganmu.',
        ),
        if (selectedTab == 0) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: () => _createTournament(context),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Buat turnamen'),
            ),
          ),
          const SizedBox(height: 18),
          _MetricGrid(
            items: [
              _MetricData(
                'Turnamen',
                '${state.tournaments.length}',
                Icons.emoji_events_outlined,
              ),
              _MetricData('Tim diterima', '$approved', Icons.groups_outlined),
              _MetricData(
                'Perlu ditinjau',
                '$pending',
                Icons.fact_check_outlined,
              ),
            ],
          ),
        ],
        if (selectedTab == 0 || selectedTab == 1) ...[
          const SizedBox(height: 22),
          if (selectedTab == 1)
            Wrap(
              spacing: 8,
              children:
                  ['Semua', 'Draft', 'Pendaftaran', 'Berlangsung', 'Selesai']
                      .map(
                        (item) => ChoiceChip(
                          label: Text(item),
                          selected: filter == item,
                          onSelected: (_) => onFilterChanged(item),
                        ),
                      )
                      .toList(),
            ),
          if (selectedTab == 1) const SizedBox(height: 10),
          KeyedSubtree(
            key: tournamentsKey,
            child: Text(
              'Turnamen saya',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          if (visibleTournaments.isEmpty)
            const _EmptyCard(text: 'Belum ada turnamen pada pilihan ini.'),
          ...visibleTournaments
              .take(selectedTab == 0 ? 3 : visibleTournaments.length)
              .map((t) {
                final status = '${t['status']}';
                final canEdit = status != 'completed' && status != 'cancelled';
                final hasRegistrations = state.registrations.any(
                  (registration) => registration['tournament_id'] == t['id'],
                );
                final hasMatches = state.matches.any(
                  (match) => match['tournament_id'] == t['id'],
                );
                final canDelete =
                    (status == 'draft' || status == 'cancelled') &&
                    !hasRegistrations &&
                    !hasMatches;
                return Card(
                  child: ListTile(
                    leading: SignedMediaAvatar(
                      bucket: 'tournament-posters',
                      path: t['poster_url'] as String?,
                      fallbackLabel: '${t['name'] ?? 'Turnamen'}',
                    ),
                    onTap: () => context.push(
                      '/tournaments/${t['id']}',
                      extra: {'organizer': true, 'tournament': t},
                    ),
                    title: Text('${t['name']}'),
                    subtitle: Text(
                      '${_statusLabel('${t['status']}')} | ${t['location'] ?? 'Lokasi belum diatur'} | ${state.registrations.where((r) => r['tournament_id'] == t['id']).length} pendaftar',
                    ),
                    trailing: canEdit || canDelete
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (canEdit)
                                IconButton(
                                  tooltip: 'Pengaturan turnamen',
                                  onPressed: () => _editTournament(context, t),
                                  icon: const Icon(Icons.settings_outlined),
                                ),
                              PopupMenuButton<String>(
                                tooltip: 'Aksi lainnya',
                                onSelected: (action) {
                                  if (action == 'edit') {
                                    _editTournament(context, t);
                                  } else if (action == 'cancel') {
                                    _cancelTournament(context, '${t['id']}');
                                  } else if (action == 'delete') {
                                    _deleteTournament(context, '${t['id']}');
                                  } else {
                                    _perform(
                                      context,
                                      () => context
                                          .read<WorkspaceCubit>()
                                          .setTournamentStatus(
                                            '${t['id']}',
                                            action,
                                          ),
                                    );
                                  }
                                },
                                itemBuilder: (_) => [
                                  if (canEdit)
                                    const PopupMenuItem(
                                      value: 'edit',
                                      child: Row(
                                        children: [
                                          Icon(Icons.edit_outlined),
                                          SizedBox(width: 12),
                                          Text('Edit turnamen'),
                                        ],
                                      ),
                                    ),
                                  if (status == 'draft' ||
                                      status == 'published' ||
                                      status == 'registration_closed')
                                    const PopupMenuItem(
                                      value: 'registration_open',
                                      child: Text('Buka pendaftaran'),
                                    ),
                                  if (status == 'registration_open')
                                    const PopupMenuItem(
                                      value: 'registration_closed',
                                      child: Text('Tutup pendaftaran'),
                                    ),
                                  if (canEdit)
                                    const PopupMenuItem(
                                      value: 'cancel',
                                      child: Text('Batalkan turnamen'),
                                    ),
                                  if (canDelete)
                                    const PopupMenuItem(
                                      value: 'delete',
                                      child: Text('Hapus turnamen'),
                                    ),
                                ],
                              ),
                            ],
                          )
                        : null,
                  ),
                );
              }),
        ],
        if (selectedTab == 2) ...[
          const SizedBox(height: 20),
          _OrganizerRegistrationList(
            registrations: state.registrations,
            tournaments: state.tournaments,
          ),
        ],
      ],
    );
  }
}

class _OrganizerRegistrationList extends StatefulWidget {
  const _OrganizerRegistrationList({
    required this.registrations,
    required this.tournaments,
  });
  final List<Map<String, dynamic>> registrations;
  final List<Map<String, dynamic>> tournaments;
  @override
  State<_OrganizerRegistrationList> createState() =>
      _OrganizerRegistrationListState();
}

class _OrganizerRegistrationListState
    extends State<_OrganizerRegistrationList> {
  String _status = 'Semua';
  String _tournament = '*';

  @override
  Widget build(BuildContext context) {
    final tournamentNames = {
      for (final t in widget.tournaments) '${t['id']}': '${t['name']}',
    };
    final filtered = widget.registrations.where((registration) {
      final matchesStatus = switch (_status) {
        'Menunggu' => registration['status'] == 'pending',
        'Disetujui' => registration['status'] == 'approved',
        'Ditolak' => registration['status'] == 'rejected',
        'Dibatalkan' => registration['status'] == 'cancelled',
        _ => true,
      };
      return matchesStatus &&
          (_tournament == '*' || registration['tournament_id'] == _tournament);
    }).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Pendaftaran dari turnamen Anda',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            DropdownButton<String>(
              value: _status,
              items: ['Semua', 'Menunggu', 'Disetujui', 'Ditolak', 'Dibatalkan']
                  .map(
                    (value) =>
                        DropdownMenuItem(value: value, child: Text(value)),
                  )
                  .toList(),
              onChanged: (value) => setState(() => _status = value ?? 'Semua'),
            ),
            DropdownButton<String>(
              value: _tournament,
              items: [
                const DropdownMenuItem(
                  value: '*',
                  child: Text('Semua turnamen'),
                ),
                ...widget.tournaments.map(
                  (t) => DropdownMenuItem(
                    value: '${t['id']}',
                    child: Text('${t['name']}'),
                  ),
                ),
              ],
              onChanged: (value) => setState(() => _tournament = value ?? '*'),
            ),
          ],
        ),
        if (filtered.isEmpty)
          const _EmptyCard(text: 'Tidak ada pendaftaran pada filter ini.'),
        ...filtered.map((registration) {
          final team = (registration['teams'] as Map?) ?? const {};
          final date = DateTime.tryParse('${registration['created_at'] ?? ''}');
          final tournamentName =
              tournamentNames['${registration['tournament_id']}'] ?? 'Turnamen';
          return Card(
            child: ListTile(
              leading: SignedMediaAvatar(
                bucket: 'team-logos',
                path: team['logo_url'] as String?,
                fallbackLabel: '${team['name'] ?? 'Tim'}',
              ),
              title: Text('${team['name'] ?? 'Tim'}'),
              subtitle: Text(
                [
                  tournamentName,
                  if (date != null)
                    DateFormat(
                      'd MMM yyyy, HH:mm',
                      'id_ID',
                    ).format(date.toLocal()),
                  _statusLabel('${registration['status']}'),
                  if (registration['rejection_reason'] != null)
                    '${registration['rejection_reason']}',
                ].join(' | '),
              ),
              trailing: registration['status'] == 'pending'
                  ? Wrap(
                      children: [
                        IconButton(
                          tooltip: 'Periksa dokumen pemain',
                          icon: const Icon(Icons.fact_check_outlined),
                          onPressed: () => context.push(
                            '/registrations/${registration['id']}/documents',
                          ),
                        ),
                        IconButton(
                          tooltip: 'Setujui pendaftaran',
                          icon: const Icon(
                            Icons.check_circle_outline,
                            color: AppColors.success,
                          ),
                          onPressed: () => _perform(
                            context,
                            () => context.read<WorkspaceCubit>().decide(
                              '${registration['id']}',
                              'approved',
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Tolak pendaftaran',
                          icon: const Icon(
                            Icons.cancel_outlined,
                            color: AppColors.error,
                          ),
                          onPressed: () =>
                              _reject(context, '${registration['id']}'),
                        ),
                      ],
                    )
                  : null,
            ),
          );
        }),
      ],
    );
  }
}

class _ManagerDashboard extends StatelessWidget {
  const _ManagerDashboard({
    required this.state,
    required this.displayName,
    required this.selectedTab,
    required this.searchQuery,
    required this.teamsKey,
    required this.discoverKey,
    required this.onExplore,
    required this.onCreateTeam,
    required this.onSearchChanged,
  });
  final WorkspaceState state;
  final String displayName;
  final int selectedTab;
  final String searchQuery;
  final VoidCallback onExplore;
  final VoidCallback onCreateTeam;
  final ValueChanged<String> onSearchChanged;
  final GlobalKey teamsKey;
  final GlobalKey discoverKey;
  @override
  Widget build(BuildContext context) {
    final activeRegistration = state.registrations
        .cast<Map<String, dynamic>?>()
        .firstWhere(
          (registration) =>
              registration?['status'] == 'approved' ||
              registration?['status'] == 'pending',
          orElse: () => null,
        );
    final activeTournament = activeRegistration?['tournaments'] is Map
        ? Map<String, dynamic>.from(activeRegistration!['tournaments'] as Map)
        : null;
    final activeTeam = activeRegistration?['teams'] is Map
        ? '${(activeRegistration!['teams'] as Map)['name'] ?? 'Tim kamu'}'
        : 'Tim kamu';
    final filteredDiscover = state.discover.where((t) {
      final query = searchQuery.trim().toLowerCase();
      return query.isEmpty ||
          '${t['name'] ?? ''}'.toLowerCase().contains(query) ||
          '${t['location'] ?? ''}'.toLowerCase().contains(query);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _DashboardIntro(
          displayName: displayName,
          roleLabel: selectedTab == 1
              ? 'JELAJAHI TURNAMEN'
              : selectedTab == 2
              ? 'TIM SAYA'
              : 'DASHBOARD MANAGER TIM',
          subtitle: selectedTab == 1
              ? 'Temukan turnamen yang menerima pendaftaran tim.'
              : selectedTab == 2
              ? 'Atur profil tim, daftar pemain, dan formasi.'
              : 'Lihat status pendaftaran, jadwal, skor, dan pengumuman timmu.',
        ),
        if (selectedTab == 0) ...[
          const SizedBox(height: 18),
          _ManagerSpotlight(
            tournament: activeTournament,
            teamName: activeTeam,
            registrationStatus: activeRegistration == null
                ? null
                : _statusLabel('${activeRegistration['status']}').toUpperCase(),
            onExplore: onExplore,
            onOpen: activeTournament == null
                ? null
                : () => context.push(
                    '/tournaments/${activeTournament['id']}',
                    extra: {
                      'organizer': false,
                      'tournament': activeTournament,
                      'teams': state.teams,
                      'allowRegistration': false,
                    },
                  ),
          ),
          const SizedBox(height: 18),
          _MetricGrid(
            items: [
              _MetricData(
                'Tim dikelola',
                '${state.teams.length}',
                Icons.groups_outlined,
              ),
              _MetricData(
                'Pendaftaran saya',
                '${state.registrations.where((r) => r['status'] == 'pending' || r['status'] == 'approved').length}',
                Icons.assignment_outlined,
              ),
            ],
          ),
        ],
        if (selectedTab == 0 || selectedTab == 2) ...[
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => _createTeam(context),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Buat tim baru'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.green,
                side: const BorderSide(color: AppColors.border),
                backgroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
            ),
          ),
        ],
        if (selectedTab == 2) ...[
          const SizedBox(height: 22),
          KeyedSubtree(
            key: teamsKey,
            child: Text(
              'Tim saya',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          if (state.teams.isEmpty)
            const _EmptyCard(text: 'Belum ada tim milik atau delegasi Anda.'),
          ...state.teams.map((t) {
            final isOwner =
                t['owner_id'] == context.read<AuthRepository>().currentUser?.id;
            return Card(
              child: ListTile(
                leading: SignedMediaAvatar(
                  bucket: 'team-logos',
                  path: t['logo_url'] as String?,
                  fallbackLabel: '${t['name'] ?? 'Tim'}',
                ),
                title: Text('${t['name']}'),
                subtitle: Text('${t['city'] ?? 'Kota belum diatur'}'),
                onTap: () => context.push(
                  '/teams/${t['id']}/players',
                  extra: '${t['name']}',
                ),
                trailing: PopupMenuButton<String>(
                  tooltip: 'Aksi tim',
                  onSelected: (action) {
                    if (action == 'edit') {
                      _editTeam(context, t);
                    } else if (action == 'delete') {
                      _deleteTeam(context, '${t['id']}', '${t['name']}');
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'edit', child: Text('Edit tim')),
                    if (isOwner)
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Hapus tim'),
                      ),
                  ],
                ),
              ),
            );
          }),
        ],
        if (selectedTab == 0) ...[
          const SizedBox(height: 20),
          Text(
            'Turnamen dan status pendaftaran',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (state.registrations.isEmpty)
            _ManagerEmptyActionCard(
              icon: Icons.emoji_events_outlined,
              title: state.teams.isEmpty
                  ? 'Siapkan tim sebelum ikut turnamen'
                  : 'Belum ada turnamen yang diikuti',
              message: state.teams.isEmpty
                  ? 'Buat profil tim dan roster pemain. Setelah itu, kamu bisa mendaftar ke turnamen yang tersedia.'
                  : 'Cari kompetisi yang sedang membuka pendaftaran, lalu daftarkan salah satu timmu.',
              actionLabel: state.teams.isEmpty ? 'Buat tim' : 'Jelajahi turnamen',
              onPressed: state.teams.isEmpty ? onCreateTeam : onExplore,
            ),
          ...state.registrations.map((r) {
            final t = (r['tournaments'] as Map?) ?? {};
            return Card(
              child: ListTile(
                title: Text('${t['name'] ?? 'Turnamen'}'),
                subtitle: Text(
                  '${(r['teams'] as Map?)?['name'] ?? 'Tim'} | ${_statusLabel('${r['status']}')}${r['rejection_reason'] == null ? '' : ' | ${r['rejection_reason']}'}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Status dokumen pemain',
                      icon: const Icon(Icons.description_outlined),
                      onPressed: () =>
                          context.push('/registrations/${r['id']}/documents'),
                    ),
                    if (r['status'] == 'pending' || r['status'] == 'approved')
                      IconButton(
                        tooltip: 'Batalkan pendaftaran',
                        icon: const Icon(Icons.cancel_outlined),
                        onPressed: () => _perform(
                          context,
                          () => context
                              .read<WorkspaceCubit>()
                              .cancelRegistration('${r['id']}'),
                        ),
                      ),
                  ],
                ),
                onTap: t['id'] == null
                    ? null
                    : () => context.push(
                        '/tournaments/${t['id']}',
                        extra: {
                          'organizer': false,
                          'tournament': t,
                          'teams': state.teams,
                          'allowRegistration': false,
                        },
                      ),
              ),
            );
          }),
          const SizedBox(height: 20),
          Text(
            'Jadwal dan hasil tim',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (state.matches.isEmpty)
            _ManagerEmptyActionCard(
              icon: Icons.sports_soccer_outlined,
              title: state.registrations.any((r) => r['status'] == 'approved')
                  ? 'Jadwal belum diterbitkan'
                  : 'Belum ada jadwal pertandingan',
              message: state.registrations.any((r) => r['status'] == 'approved')
                  ? 'Pendaftaran tim sudah diterima. Jadwal dan hasil akan muncul setelah panitia menerbitkannya.'
                  : 'Daftarkan tim ke turnamen terlebih dahulu. Jadwal dan skor akan terkumpul di sini.',
              actionLabel: activeTournament != null
                  ? 'Lihat turnamen'
                  : 'Jelajahi turnamen',
              onPressed: activeTournament != null
                  ? () => context.push(
                      '/tournaments/${activeTournament['id']}',
                      extra: {
                        'organizer': false,
                        'tournament': activeTournament,
                        'teams': state.teams,
                        'allowRegistration': false,
                      },
                    )
                  : onExplore,
            ),
          ...state.matches
              .take(6)
              .map(
                (m) => Card(
                  child: ListTile(
                    title: Text(
                      '${(m['home'] as Map?)?['name'] ?? 'Tim'} ${m['home_score'] ?? '-'} : ${m['away_score'] ?? '-'} ${(m['away'] as Map?)?['name'] ?? 'Tim'}',
                    ),
                    subtitle: Text(
                      '${m['tournaments'] is Map ? (m['tournaments'] as Map)['name'] : ''} | ${m['match_date'] ?? 'Jadwal belum ditentukan'} | ${_statusLabel('${m['status']}')}',
                    ),
                    onTap: () => context.push(
                      '/tournaments/${m['tournament_id']}',
                      extra: {
                        'organizer': false,
                        'tournament': m['tournaments'],
                        'teams': state.teams,
                        'allowRegistration': false,
                      },
                    ),
                  ),
                ),
              ),
          if (state.announcements.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              'Pengumuman terbaru',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            ...state.announcements
                .take(3)
                .map(
                  (a) => Card(
                    child: ListTile(
                      title: Text('${a['title']}'),
                    subtitle: Text(
                      '${(a['tournaments'] as Map?)?['name'] ?? 'Turnamen'} · ${a['content']}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    ),
                  ),
                ),
          ],
        ],
        if (selectedTab == 1) ...[
          const SizedBox(height: 20),
          if (state.teams.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Buat tim sebelum mendaftar',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Pendaftaran turnamen selalu dikaitkan ke satu tim milikmu.',
                      style: TextStyle(color: AppColors.secondaryText),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: () => _createTeam(context),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Buat tim'),
                    ),
                  ],
                ),
              ),
            ),
          TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              labelText: 'Cari turnamen atau lokasi',
            ),
            onChanged: onSearchChanged,
          ),
          const SizedBox(height: 10),
          KeyedSubtree(
            key: discoverKey,
            child: Text(
              'Turnamen tersedia',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          if (filteredDiscover.isEmpty)
            const _EmptyCard(
              text: 'Tidak ada turnamen yang cocok dengan pencarian ini.',
            ),
          ...filteredDiscover.map(
            (t) => Card(
              child: ListTile(
                onTap: () => context
                    .push(
                      '/tournaments/${t['id']}',
                      extra: {
                        'organizer': false,
                        'tournament': t,
                        'teams': state.teams,
                        'allowRegistration': true,
                      },
                    )
                    .then((registered) {
                      if (registered == true && context.mounted) {
                        context.read<WorkspaceCubit>().load();
                      }
                    }),
                title: Text('${t['name']}'),
                subtitle: Text(
                  '${_statusLabel('${t['status']}')} | ${t['location'] ?? 'Lokasi belum diatur'}',
                ),
                trailing:
                    '${t['status']}' == 'registration_open' &&
                        state.teams.isNotEmpty
                    ? PopupMenuButton<String>(
                        tooltip: 'Daftarkan tim',
                        icon: const Icon(Icons.how_to_reg),
                        itemBuilder: (_) => state.teams
                            .map(
                              (team) => PopupMenuItem(
                                value: '${team['id']}',
                                child: Text('${team['name']}'),
                              ),
                            )
                            .toList(),
                        onSelected: (teamId) =>
                            _register(context, '${t['id']}', teamId),
                      )
                    : Text(
                        '${t['status']}' == 'published'
                            ? 'Belum dibuka'
                            : '${t['status']}' == 'registration_open'
                            ? 'Buat tim dulu'
                            : 'Ditutup',
                        style: const TextStyle(
                          color: AppColors.secondaryText,
                          fontSize: 12,
                        ),
                      ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

String _displayName(BuildContext context) {
  final user = context.read<AuthRepository>().currentUser;
  final metadata = user?.userMetadata?['full_name'];
  if (metadata is String && metadata.trim().isNotEmpty) {
    return metadata.trim().split(RegExp(r'\s+')).first;
  }
  final email = user?.email;
  if (email != null && email.contains('@')) return email.split('@').first;
  return 'Teman';
}

class _DashboardIntro extends StatelessWidget {
  const _DashboardIntro({
    required this.displayName,
    required this.roleLabel,
    required this.subtitle,
  });

  final String displayName, roleLabel, subtitle;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(18, 17, 18, 17),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppColors.border),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.softBlue,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  roleLabel,
                  style: const TextStyle(
                    color: AppColors.primaryBlue,
                    fontSize: 9,
                    letterSpacing: .75,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Halo, $displayName',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 5),
              Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
        const SizedBox(width: 14),
        CircleAvatar(
          radius: 25,
          backgroundColor: AppColors.softBlue,
          child: Text(
            displayName.isEmpty ? 'M' : displayName[0].toUpperCase(),
            style: const TextStyle(
              color: AppColors.primaryBlue,
              fontWeight: FontWeight.w800,
              fontSize: 17,
            ),
          ),
        ),
      ],
    ),
  );
}

class _ManagerEmptyActionCard extends StatelessWidget {
  const _ManagerEmptyActionCard({
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: AppColors.softBlue,
                foregroundColor: AppColors.primaryBlue,
                child: Icon(icon),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      message,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.secondaryText,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: onPressed,
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            label: Text(actionLabel),
          ),
        ],
      ),
    ),
  );
}

class _ManagerSpotlight extends StatelessWidget {
  const _ManagerSpotlight({
    required this.tournament,
    required this.teamName,
    required this.onExplore,
    this.registrationStatus,
    this.onOpen,
  });

  final Map<String, dynamic>? tournament;
  final String teamName;
  final VoidCallback onExplore;
  final String? registrationStatus;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final tournament = this.tournament;
    if (tournament == null) {
      return Container(
        padding: const EdgeInsets.all(21),
        decoration: BoxDecoration(
          color: AppColors.navy,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CARI KOMPETISI',
                    style: TextStyle(
                      color: Color(0xFFBDD2FF),
                      fontSize: 10,
                      letterSpacing: 1.1,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Perjalanan timmu\ndimulai di sini.',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Jelajahi turnamen komunitas terdekat.',
                    style: TextStyle(color: Color(0xFFD5DDF0), fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              onPressed: onExplore,
              icon: const Icon(Icons.arrow_forward_rounded),
              style: IconButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppColors.green,
              ),
              tooltip: 'Jelajahi turnamen',
            ),
          ],
        ),
      );
    }

    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.navy,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.emoji_events_rounded,
                  color: Color(0xFFD6B879),
                  size: 17,
                ),
                const SizedBox(width: 7),
                const Text(
                  'TURNAMEN YANG KAMU IKUTI',
                  style: TextStyle(
                    color: Color(0xFFBDD2FF),
                    fontSize: 10,
                    letterSpacing: .9,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x334CDAA1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    registrationStatus ?? 'TERDAFTAR',
                    style: TextStyle(
                      color: Color(0xFF9AF0C4),
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${tournament['name'] ?? 'Turnamen aktif'}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              '$teamName  |  ${tournament['location'] ?? 'Lokasi menyusul'}',
              style: const TextStyle(color: Color(0xFFD5DDF0), fontSize: 12),
            ),
            const SizedBox(height: 13),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onOpen,
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                label: const Text('Lihat turnamen'),
                style: TextButton.styleFrom(foregroundColor: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricData {
  const _MetricData(this.label, this.value, this.icon);
  final String label, value;
  final IconData icon;
}

class _MetricGrid extends StatelessWidget {
  const _MetricGrid({required this.items});
  final List<_MetricData> items;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 760
          ? 3
          : constraints.maxWidth >= 470
          ? 2
          : 1;
      const gap = 12.0;
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final item in items)
            SizedBox(
              width: width,
              child: Container(
                padding: const EdgeInsets.all(17),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AppColors.softBlue,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(item.icon, color: AppColors.green, size: 21),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.value,
                            style: const TextStyle(
                              color: AppColors.primaryText,
                              fontSize: 23,
                              height: 1.1,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.secondaryText,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 18),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.softBlue,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.inbox_outlined,
              color: AppColors.primaryBlue,
              size: 20,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AppColors.secondaryText),
            ),
          ),
        ],
      ),
    ),
  );
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onRetry});
  final String message;
  final Future<void> Function() onRetry;
  @override
  Widget build(BuildContext context) => Card(
    color: const Color(0xFFFFF5F4),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message, style: const TextStyle(color: AppColors.error)),
          TextButton(onPressed: onRetry, child: const Text('Coba lagi')),
        ],
      ),
    ),
  );
}

Future<void> _createTournament(BuildContext context) async {
  final created = await context.push<bool>('/tournaments/new');
  if (created == true && context.mounted) {
    await context.read<WorkspaceCubit>().load();
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Turnamen berhasil dibuat.')));
  }
}

Future<void> _editTournament(
  BuildContext context,
  Map<String, dynamic> tournament,
) async {
  final id = '${tournament['id']}';
  final saved = await context.push<bool>(
    '/tournaments/$id/edit',
    extra: tournament,
  );
  if (saved == true && context.mounted) {
    await context.read<WorkspaceCubit>().load();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Perubahan turnamen berhasil disimpan.')),
    );
  }
}

Future<void> _cancelTournament(BuildContext context, String id) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Batalkan turnamen?'),
      content: const Text(
        'Pendaftaran dan informasi turnamen akan ditandai sebagai dibatalkan.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Kembali'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Batalkan turnamen'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  await _perform(
    context,
    () => context.read<WorkspaceCubit>().setTournamentStatus(id, 'cancelled'),
  );
}

Future<void> _deleteTournament(BuildContext context, String id) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Hapus turnamen?'),
      content: const Text(
        'Penghapusan hanya diizinkan untuk turnamen draft atau batal yang belum memiliki pendaftaran maupun pertandingan.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Kembali'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Hapus'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  final cubit = context.read<TournamentCubit>();
  await cubit.delete(id);
  if (!context.mounted) return;
  if (cubit.state.error != null) {
    _showWorkspaceMessage(context, 'Gagal menghapus: ${cubit.state.error}');
    return;
  }
  await context.read<WorkspaceCubit>().load();
  if (context.mounted) _showWorkspaceMessage(context, 'Turnamen dihapus.');
}

Future<void> _deleteTeam(
  BuildContext context,
  String id,
  String teamName,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Hapus tim?'),
      content: Text(
        'Tim "$teamName" hanya dapat dihapus jika belum digunakan pada pendaftaran turnamen.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Kembali'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Hapus tim'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  final cubit = context.read<TeamCubit>();
  await cubit.delete(id);
  if (!context.mounted) return;
  if (cubit.state.error != null) {
    _showWorkspaceMessage(context, 'Gagal menghapus tim: ${cubit.state.error}');
    return;
  }
  await context.read<WorkspaceCubit>().load();
  if (context.mounted) _showWorkspaceMessage(context, 'Tim dihapus.');
}

void _showWorkspaceMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<void> _createTeam(BuildContext context) async {
  final name = TextEditingController(), city = TextEditingController();
  final teamCubit = context.read<TeamCubit>();
  final workspaceCubit = context.read<WorkspaceCubit>();
  XFile? logo;
  final values = await showDialog<List<String>>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Buat tim'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Nama tim *'),
            ),
            TextField(
              controller: city,
              decoration: const InputDecoration(labelText: 'Kota'),
            ),
            TextButton.icon(
              onPressed: () async {
                final file = await ImagePicker().pickImage(
                  source: ImageSource.gallery,
                  maxWidth: 1200,
                  maxHeight: 1200,
                  imageQuality: 82,
                );
                if (file != null) setState(() => logo = file);
              },
              icon: const Icon(Icons.image_outlined),
              label: Text(logo?.name ?? 'Logo tim (opsional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, [name.text, city.text]),
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  );
  if (values == null || !context.mounted) return;
  await _perform(context, () async {
    await teamCubit.create({'name': values[0], 'city': values[1]}, logo: logo);
    if (teamCubit.state.error != null) throw StateError(teamCubit.state.error!);
    await workspaceCubit.load();
  });
}

Future<void> _editTeam(BuildContext context, Map<String, dynamic> team) async {
  final name = TextEditingController(text: '${team['name'] ?? ''}');
  final city = TextEditingController(text: '${team['city'] ?? ''}');
  final teamCubit = context.read<TeamCubit>();
  final storageCubit = context.read<StorageCubit>();
  final workspaceCubit = context.read<WorkspaceCubit>();
  XFile? logo;
  final values = await showDialog<List<String>>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text('Edit ${team['name']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Nama tim'),
            ),
            TextField(
              controller: city,
              decoration: const InputDecoration(labelText: 'Kota'),
            ),
            TextButton.icon(
              onPressed: () async {
                final file = await ImagePicker().pickImage(
                  source: ImageSource.gallery,
                  maxWidth: 1200,
                  maxHeight: 1200,
                  imageQuality: 82,
                );
                if (file != null) setState(() => logo = file);
              },
              icon: const Icon(Icons.image_outlined),
              label: Text(logo?.name ?? 'Ganti logo (opsional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, [name.text, city.text]),
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  );
  if (values == null || !context.mounted) return;
  await _perform(context, () async {
    final id = '${team['id']}';
    await teamCubit.save({'name': values[0], 'city': values[1]}, id: id);
    if (teamCubit.state.error != null) throw StateError(teamCubit.state.error!);
    if (logo != null) {
      final path = await storageCubit.upload(
        bucket: 'team-logos',
        pathPrefix: id,
        file: logo!,
      );
      if (path == null) {
        throw StateError(storageCubit.state.error ?? 'Upload logo gagal.');
      }
      await teamCubit.save({'logo_url': path}, id: id);
      if (teamCubit.state.error != null) {
        throw StateError(teamCubit.state.error!);
      }
    }
    await workspaceCubit.load();
  });
}

Future<void> _reject(BuildContext context, String id) async {
  final reason = TextEditingController();
  final value = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Alasan penolakan'),
      content: TextField(
        controller: reason,
        minLines: 2,
        maxLines: 4,
        decoration: const InputDecoration(labelText: 'Alasan (wajib)'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, reason.text),
          child: const Text('Tolak'),
        ),
      ],
    ),
  );
  if ((value ?? '').trim().isEmpty || !context.mounted) return;
  await _perform(
    context,
    () => context.read<WorkspaceCubit>().decide(
      id,
      'rejected',
      reason: value!.trim(),
    ),
  );
}

Future<void> _register(
  BuildContext context,
  String tournament,
  String team,
) async {
  try {
    final registrationId = await context.read<WorkspaceCubit>().register(
      tournament,
      team,
    );
    if (!context.mounted) return;
    await context.push('/registrations/$registrationId/documents');
  } catch (error) {
    if (context.mounted) {
      final raw = error.toString().replaceFirst('FormatException: ', '');
      final lower = raw.toLowerCase();
      final message = lower.contains('registration is not open')
          ? 'Pendaftaran belum dibuka atau sudah ditutup oleh panitia.'
          : lower.contains('reopen_team_registration') &&
                lower.contains('does not exist')
          ? 'Jalankan migration SQL nomor 22 di Supabase, lalu coba lagi.'
          : lower.contains('duplicate key')
          ? 'Tim ini sudah terdaftar di turnamen tersebut.'
          : raw;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }
}

Future<void> _perform(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Perubahan berhasil disimpan.')),
      );
    }
  } catch (error) {
    if (context.mounted) {
      final details = error.toString().toLowerCase();
      final message = details.contains('identity')
          ? 'Belum bisa menyetujui: periksa dan verifikasi kartu identitas semua pemain terlebih dahulu.'
          : 'Perubahan gagal disimpan. Coba lagi.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }
}

String _statusLabel(String status) => switch (status) {
  'draft' => 'Draft',
  'published' => 'Terbit',
  'registration_open' => 'Pendaftaran dibuka',
  'registration_closed' => 'Pendaftaran ditutup',
  'pending' => 'Menunggu verifikasi',
  'approved' => 'Disetujui',
  'rejected' => 'Ditolak',
  'cancelled' => 'Dibatalkan',
  _ => status,
};
