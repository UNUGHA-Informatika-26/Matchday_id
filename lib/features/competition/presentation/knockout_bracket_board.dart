import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';

/// Mobile-friendly, horizontally scrollable knockout bracket with visible
/// connectors between each match and the following round.
class KnockoutBracketBoard extends StatelessWidget {
  const KnockoutBracketBoard({super.key, required this.matches});

  final List<Map<String, dynamic>> matches;

  static const double _columnWidth = 264;
  static const double _cardWidth = 224;
  static const double _cardHeight = 112;
  static const double _firstCenter = 84;
  static const double _matchPitch = 140;

  @override
  Widget build(BuildContext context) {
    final rounds = _orderedRounds(matches);
    if (rounds.isEmpty) return const SizedBox.shrink();

    final centers = <List<double>>[];
    centers.add(
      List<double>.generate(
        rounds.first.matches.length,
        (index) => _firstCenter + index * _matchPitch,
      ),
    );
    for (var roundIndex = 1; roundIndex < rounds.length; roundIndex++) {
      final previous = centers.last;
      final current = <double>[];
      for (var matchIndex = 0;
          matchIndex < rounds[roundIndex].matches.length;
          matchIndex++) {
        final first = matchIndex * 2;
        if (first + 1 < previous.length) {
          current.add((previous[first] + previous[first + 1]) / 2);
        } else if (first < previous.length) {
          current.add(previous[first]);
        } else {
          current.add(_firstCenter + matchIndex * _matchPitch);
        }
      }
      centers.add(current);
    }

    final maxCenter = centers.expand((round) => round).fold<double>(
      _firstCenter,
      (max, center) => center > max ? center : max,
    );
    final boardHeight = maxCenter + 32 + _cardHeight / 2 + 20;
    final boardWidth = 32 + rounds.length * _columnWidth;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 10),
          child: Text(
            'Geser ke samping untuk melihat babak berikutnya.',
            style: TextStyle(color: AppColors.secondaryText, fontSize: 13),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: boardWidth,
              child: SingleChildScrollView(
                child: SizedBox(
                  height: boardHeight,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _BracketConnectorPainter(
                            centers: centers,
                            columnWidth: _columnWidth,
                            cardWidth: _cardWidth,
                          ),
                        ),
                      ),
                      for (var roundIndex = 0;
                          roundIndex < rounds.length;
                          roundIndex++) ...[
                        Positioned(
                          left: 16 + roundIndex * _columnWidth,
                          top: 10,
                          width: _cardWidth,
                          child: Text(
                            rounds[roundIndex].name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                        for (var matchIndex = 0;
                            matchIndex < rounds[roundIndex].matches.length;
                            matchIndex++)
                          Positioned(
                            left: 16 + roundIndex * _columnWidth,
                            top: centers[roundIndex][matchIndex] -
                                _cardHeight / 2 +
                                32,
                            width: _cardWidth,
                            height: _cardHeight,
                            child: _BracketMatchCard(
                              match: rounds[roundIndex].matches[matchIndex],
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  static List<_BracketRound> _orderedRounds(
    List<Map<String, dynamic>> matches,
  ) {
    final byName = <String, List<Map<String, dynamic>>>{};
    for (final match in matches) {
      byName.putIfAbsent('${match['round_name'] ?? 'Babak'}', () => []).add(match);
    }
    final names = byName.keys.toList()
      ..sort((a, b) {
        final rank = _roundRank(a).compareTo(_roundRank(b));
        return rank != 0 ? rank : a.toLowerCase().compareTo(b.toLowerCase());
      });
    return names.map((name) {
      final rows = byName[name]!..sort((a, b) {
        final createdOrder = '${a['created_at'] ?? ''}'
            .compareTo('${b['created_at'] ?? ''}');
        if (createdOrder != 0) return createdOrder;
        final aDate = DateTime.tryParse('${a['match_date'] ?? ''}');
        final bDate = DateTime.tryParse('${b['match_date'] ?? ''}');
        final dateOrder = (aDate ?? DateTime(9999))
            .compareTo(bDate ?? DateTime(9999));
        return dateOrder;
      });
      return _BracketRound(name, rows);
    }).toList();
  }

  static int _roundRank(String value) {
    final name = value.toLowerCase();
    if (name.contains('32')) return 0;
    if (name.contains('16')) return 1;
    if (name.contains('perempat') || name.contains('quarter') || name.contains('8')) {
      return 2;
    }
    if (name.contains('semi') || name.contains('4')) return 3;
    if (name.contains('final')) return 4;
    return 3;
  }
}

class _BracketRound {
  const _BracketRound(this.name, this.matches);
  final String name;
  final List<Map<String, dynamic>> matches;
}

class _BracketMatchCard extends StatelessWidget {
  const _BracketMatchCard({required this.match});
  final Map<String, dynamic> match;

  @override
  Widget build(BuildContext context) {
    final home = (match['home'] as Map?)?['name'] as String? ??
        'Menunggu tim';
    final away = (match['away'] as Map?)?['name'] as String? ??
        'Menunggu tim';
    final done = match['status'] == 'completed';
    final homeScore = match['home_score'];
    final awayScore = match['away_score'];
    final homeWinner = done && homeScore != null && awayScore != null && homeScore > awayScore;
    final awayWinner = done && homeScore != null && awayScore != null && awayScore > homeScore;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _BracketTeamRow(
            name: home,
            score: homeScore,
            isWinner: homeWinner,
            isCompleted: done,
          ),
          const Divider(height: 1),
          _BracketTeamRow(
            name: away,
            score: awayScore,
            isWinner: awayWinner,
            isCompleted: done,
          ),
          const Spacer(),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            color: AppColors.softBlue,
            child: Text(
              _compactMatchDate(match['match_date']),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.secondaryText,
                fontSize: 10,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _compactMatchDate(Object? value) {
    final date = DateTime.tryParse('$value');
    if (date == null) return 'Jadwal belum ditentukan';
    final local = date.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}  '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }
}

class _BracketTeamRow extends StatelessWidget {
  const _BracketTeamRow({
    required this.name,
    required this.score,
    required this.isWinner,
    required this.isCompleted,
  });

  final String name;
  final Object? score;
  final bool isWinner;
  final bool isCompleted;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 35,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9),
      child: Row(
        children: [
          if (isWinner)
            const Icon(Icons.emoji_events, color: AppColors.gold, size: 15)
          else
            const SizedBox(width: 15),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isWinner ? FontWeight.w800 : FontWeight.w500,
                color: isCompleted && !isWinner
                    ? AppColors.secondaryText
                    : AppColors.primaryText,
              ),
            ),
          ),
          Text(
            isCompleted && score != null ? '$score' : '–',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: isWinner ? AppColors.green : AppColors.primaryText,
            ),
          ),
        ],
      ),
    ),
  );
}

class _BracketConnectorPainter extends CustomPainter {
  const _BracketConnectorPainter({
    required this.centers,
    required this.columnWidth,
    required this.cardWidth,
  });

  final List<List<double>> centers;
  final double columnWidth;
  final double cardWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.green.withValues(alpha: .65)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (var round = 0; round + 1 < centers.length; round++) {
      final sourceX = 16 + round * columnWidth + cardWidth;
      final targetX = 16 + (round + 1) * columnWidth;
      final middleX = sourceX + (targetX - sourceX) / 2;
      for (var index = 0; index < centers[round].length; index++) {
        final sourceY = centers[round][index] + 32;
        final targetIndex = index ~/ 2;
        if (targetIndex >= centers[round + 1].length) continue;
        final targetY = centers[round + 1][targetIndex] + 32;
        final path = Path()
          ..moveTo(sourceX, sourceY)
          ..lineTo(middleX, sourceY)
          ..lineTo(middleX, targetY)
          ..lineTo(targetX, targetY);
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BracketConnectorPainter oldDelegate) =>
      oldDelegate.centers != centers ||
      oldDelegate.columnWidth != columnWidth ||
      oldDelegate.cardWidth != cardWidth;
}
