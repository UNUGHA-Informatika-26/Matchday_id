import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app/theme/app_colors.dart';
import '../cubit/competition_cubits.dart';
import 'knockout_bracket_board.dart';

class TeamFormationScreen extends StatefulWidget {
  const TeamFormationScreen({
    super.key,
    required this.teamId,
    required this.teamName,
  });

  final String teamId;
  final String teamName;

  @override
  State<TeamFormationScreen> createState() => _TeamFormationScreenState();
}

class _TeamFormationScreenState extends State<TeamFormationScreen> {
  static const _shapes = <String, List<int>>{
    '4-3-3': [1, 4, 3, 3],
    '4-4-2': [1, 4, 4, 2],
    '4-2-3-1': [1, 4, 2, 3, 1],
    '3-5-2': [1, 3, 5, 2],
  };

  final _name = TextEditingController(text: 'Susunan utama');
  final Map<String, Map<String, dynamic>> _assigned = {};
  String _code = '4-3-3';
  String? _formationId;
  String? _selectedSlot;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<FormationCubit>().load(widget.teamId),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  List<MapEntry<String, Offset>> get _slots {
    final slots = <MapEntry<String, Offset>>[];
    final rows = _shapes[_code]!;
    for (var row = 0; row < rows.length; row++) {
      final count = rows[row];
      final y = row == 0 ? 90.0 : 82.0 - (row - 1) * 18;
      for (var col = 0; col < count; col++) {
        final x = count == 1 ? 50.0 : 12.0 + 76.0 * col / (count - 1);
        slots.add(MapEntry('r${row}p$col', Offset(x, y)));
      }
    }
    return slots;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Formasi Tim - ${widget.teamName}')),
    body: BlocConsumer<FormationCubit, FormationState>(
      listener: (context, state) {
        if (state.error != null) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Gagal: ${state.error}')));
        }
        if (state.savedId != null) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Susunan tersimpan.')));
        }
      },
      builder: (context, state) {
        final used = _assigned.values.map((p) => '${p['id']}').toSet();
        final bench = state.players
            .where((p) => !used.contains('${p['id']}'))
            .toList();
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (state.loading) const LinearProgressIndicator(),
            if (state.error != null)
              Card(
                child: ListTile(
                  title: const Text('Data formasi gagal dimuat'),
                  subtitle: Text(state.error!),
                  trailing: IconButton(
                    icon: const Icon(Icons.refresh),
                    onPressed: () =>
                        context.read<FormationCubit>().load(widget.teamId),
                  ),
                ),
              ),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                SizedBox(
                  width: 220,
                  child: TextField(
                    controller: _name,
                    decoration: const InputDecoration(
                      labelText: 'Nama susunan',
                    ),
                  ),
                ),
                DropdownButton<String>(
                  value: _code,
                  items: _shapes.keys
                      .map((x) => DropdownMenuItem(value: x, child: Text(x)))
                      .toList(),
                  onChanged: (value) => setState(() {
                    _code = value!;
                    _assigned.clear();
                    _formationId = null;
                  }),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _FormationPitch(
              slots: _slots,
              assigned: _assigned,
              selectedSlot: _selectedSlot,
              onSlotTap: (slot) => setState(() => _selectedSlot = slot),
            ),
            const SizedBox(height: 10),
            Text(
              _selectedSlot == null
                  ? 'Pilih slot lalu pilih pemain'
                  : 'Pemain cadangan - pilih untuk mengisi slot terpilih',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            if (state.players.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Roster masih kosong. Tambahkan pemain sebelum menyusun formasi.',
                ),
              )
            else
              Wrap(
                spacing: 6,
                children: bench
                    .map(
                      (player) => ActionChip(
                        label: Text(
                          '${player['jersey_number'] ?? '-'} - ${player['name']}',
                        ),
                        onPressed: _selectedSlot == null
                            ? null
                            : () => setState(() {
                                _assigned[_selectedSlot!] = player;
                                _selectedSlot = null;
                              }),
                      ),
                    )
                    .toList(),
              ),
            if (_assigned.isNotEmpty)
              TextButton.icon(
                onPressed: () => setState(_assigned.clear),
                icon: const Icon(Icons.clear),
                label: const Text('Kosongkan lapangan'),
              ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed:
                  state.loading ||
                      state.players.isEmpty ||
                      _assigned.length != _slots.length
                  ? null
                  : () => context.read<FormationCubit>().save(
                      id: _formationId,
                      teamId: widget.teamId,
                      name: _name.text,
                      code: _code,
                      assigned: _slots
                          .map(
                            (slot) => {
                              'player_id': _assigned[slot.key]!['id'],
                              'slot_code': slot.key,
                              'x': slot.value.dx,
                              'y': slot.value.dy,
                            },
                          )
                          .toList(),
                    ),
              icon: const Icon(Icons.save),
              label: Text(
                _assigned.length == _slots.length
                    ? 'Simpan susunan (11/11)'
                    : 'Lengkapi pemain (${_assigned.length}/11)',
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Susunan tersimpan',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (state.formations.isEmpty)
              const Padding(
                padding: EdgeInsets.all(10),
                child: Text('Belum ada susunan tersimpan.'),
              ),
            ...state.formations.map(
              (formation) => Card(
                child: ListTile(
                  title: Text('${formation['name']}'),
                  subtitle: Text(
                    '${formation['formation_code']} - '
                    '${(formation['team_formation_players'] as List? ?? const []).length} pemain',
                  ),
                  onTap: () => _openFormation(formation),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => context.read<FormationCubit>().delete(
                      '${formation['id']}',
                      widget.teamId,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );

  void _openFormation(Map<String, dynamic> formation) {
    setState(() {
      _formationId = '${formation['id']}';
      _code = '${formation['formation_code']}';
      _name.text = '${formation['name']}';
      _assigned.clear();
      for (final raw
          in (formation['team_formation_players'] as List? ?? const [])) {
        if (raw is Map && raw['players'] is Map) {
          _assigned['${raw['slot_code']}'] = Map<String, dynamic>.from(
            raw['players'] as Map,
          );
        }
      }
    });
  }
}

class _FormationPitch extends StatelessWidget {
  const _FormationPitch({
    required this.slots,
    required this.assigned,
    required this.selectedSlot,
    required this.onSlotTap,
  });

  final List<MapEntry<String, Offset>> slots;
  final Map<String, Map<String, dynamic>> assigned;
  final String? selectedSlot;
  final ValueChanged<String> onSlotTap;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: AspectRatio(
        // A portrait pitch gives each row of eleven players real spacing on phones.
        aspectRatio: .68,
        child: LayoutBuilder(
          builder: (context, constraints) => ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: CustomPaint(
              painter: const _FootballPitchPainter(),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  for (final slot in slots)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: constraints.maxHeight * slot.value.dy / 100 - 29,
                      child: Align(
                        alignment: Alignment((slot.value.dx - 50) / 50, 0),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(30),
                          onTap: () => onSlotTap(slot.key),
                          child: SizedBox(
                            width: 58,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 42,
                                  height: 42,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: selectedSlot == slot.key
                                        ? AppColors.gold
                                        : Colors.white,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: selectedSlot == slot.key
                                          ? Colors.white
                                          : AppColors.navy.withValues(
                                              alpha: .16,
                                            ),
                                      width: 2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppColors.navy.withValues(
                                          alpha: .16,
                                        ),
                                        blurRadius: 8,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  child: Text(
                                    assigned[slot.key]?['jersey_number']
                                            ?.toString() ??
                                        '+',
                                    style: const TextStyle(
                                      color: AppColors.navy,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.navy.withValues(
                                      alpha: .82,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    assigned[slot.key]?['name'] as String? ??
                                        'Pilih',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 8,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _FootballPitchPainter extends CustomPainter {
  const _FootballPitchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final field = Offset.zero & size;
    final fieldRadius = Radius.circular(size.width * .025);
    final clip = RRect.fromRectAndRadius(field, fieldRadius);
    canvas.save();
    canvas.clipRRect(clip);

    canvas.drawRect(field, Paint()..color = const Color(0xFF2E8057));
    final stripePaint = Paint()..color = Colors.white.withValues(alpha: .035);
    for (var i = 0; i < 10; i += 2) {
      canvas.drawRect(
        Rect.fromLTWH(0, size.height * i / 10, size.width, size.height / 10),
        stripePaint,
      );
    }

    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: .74)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final left = size.width * .065;
    final right = size.width * .935;
    final top = size.height * .025;
    final bottom = size.height * .975;
    final centerY = size.height / 2;
    final centerX = size.width / 2;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(left, top, right, bottom),
        fieldRadius,
      ),
      linePaint,
    );
    canvas.drawLine(Offset(left, centerY), Offset(right, centerY), linePaint);
    canvas.drawCircle(Offset(centerX, centerY), size.width * .14, linePaint);
    canvas.drawCircle(
      Offset(centerX, centerY),
      size.width * .009,
      Paint()..color = Colors.white.withValues(alpha: .8),
    );

    final boxWidth = size.width * .56;
    final goalBoxWidth = size.width * .34;
    final penaltyDepth = size.height * .15;
    final goalDepth = size.height * .055;
    for (final isTop in [true, false]) {
      final boxTop = isTop ? top : bottom - penaltyDepth;
      final goalTop = isTop ? top : bottom - goalDepth;
      canvas.drawRect(
        Rect.fromLTWH(centerX - boxWidth / 2, boxTop, boxWidth, penaltyDepth),
        linePaint,
      );
      canvas.drawRect(
        Rect.fromLTWH(
          centerX - goalBoxWidth / 2,
          goalTop,
          goalBoxWidth,
          goalDepth,
        ),
        linePaint,
      );
      canvas.drawCircle(
        Offset(
          centerX,
          isTop ? top + size.height * .105 : bottom - size.height * .105,
        ),
        size.width * .008,
        Paint()..color = Colors.white.withValues(alpha: .8),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FootballPitchPainter oldDelegate) => false;
}

class TournamentBracketScreen extends StatefulWidget {
  const TournamentBracketScreen({
    super.key,
    required this.tournamentId,
    required this.tournamentName,
  });

  final String tournamentId;
  final String tournamentName;

  @override
  State<TournamentBracketScreen> createState() =>
      _TournamentBracketScreenState();
}

class _TournamentBracketScreenState extends State<TournamentBracketScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<MatchCubit>().load(tournamentId: widget.tournamentId);
      context.read<StandingsCubit>().load(widget.tournamentId);
    });
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Bagan & Klasemen'),
        bottom: const TabBar(
          tabs: [
            Tab(text: 'Bagan'),
            Tab(text: 'Klasemen'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Perbarui data',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              context.read<MatchCubit>().load(
                tournamentId: widget.tournamentId,
              );
              context.read<StandingsCubit>().load(widget.tournamentId);
            },
          ),
        ],
      ),
      body: TabBarView(
        children: [
          _BracketMatches(tournamentId: widget.tournamentId),
          _StandingsTable(tournamentId: widget.tournamentId),
        ],
      ),
    ),
  );
}

class _BracketMatches extends StatelessWidget {
  const _BracketMatches({required this.tournamentId});
  final String tournamentId;

  @override
  Widget build(BuildContext context) => BlocBuilder<MatchCubit, FeatureState>(
    builder: (context, state) {
      if (state.loading && state.items.isEmpty) {
        return const Center(child: CircularProgressIndicator());
      }
      if (state.error != null) {
        return Center(child: Text('Gagal memuat bagan: ${state.error}'));
      }
      final matches = state.items.where((m) => m['group_id'] == null).toList();
      if (matches.isEmpty) {
        return const Center(
          child: Text('Belum ada pertandingan knockout terjadwal.'),
        );
      }
      return KnockoutBracketBoard(matches: matches);
    },
  );
}

class _StandingsTable extends StatelessWidget {
  const _StandingsTable({required this.tournamentId});
  final String tournamentId;

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<StandingsCubit, FeatureState>(
        builder: (context, state) {
          if (state.loading && state.items.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state.error != null) {
            return Center(child: Text('Gagal memuat klasemen: ${state.error}'));
          }
          if (state.items.isEmpty) {
            return const Center(child: Text('Klasemen belum tersedia.'));
          }
          return RefreshIndicator(
            onRefresh: () => context.read<StandingsCubit>().load(tournamentId),
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                const Text(
                  'Data klasemen dihitung oleh database - Menang 3, seri 1, kalah 0',
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('#')),
                      DataColumn(label: Text('Tim')),
                      DataColumn(label: Text('Main')),
                      DataColumn(label: Text('M')),
                      DataColumn(label: Text('S')),
                      DataColumn(label: Text('K')),
                      DataColumn(label: Text('GM')),
                      DataColumn(label: Text('GK')),
                      DataColumn(label: Text('SG')),
                      DataColumn(label: Text('Poin')),
                    ],
                    rows: state.items
                        .map(
                          (row) => DataRow(
                            cells: [
                              DataCell(Text('${row['position']}')),
                              DataCell(Text('${row['team_name']}')),
                              DataCell(Text('${row['played']}')),
                              DataCell(Text('${row['won']}')),
                              DataCell(Text('${row['drawn']}')),
                              DataCell(Text('${row['lost']}')),
                              DataCell(Text('${row['goals_for']}')),
                              DataCell(Text('${row['goals_against']}')),
                              DataCell(Text('${row['goal_difference']}')),
                              DataCell(Text('${row['points']}')),
                            ],
                          ),
                        )
                        .toList(),
                  ),
                ),
              ],
            ),
          );
        },
      );
}
