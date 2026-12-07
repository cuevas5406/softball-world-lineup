import 'package:flutter/material.dart';

import 'swl_accumulated_stats.dart';
import 'swl_collapsible_section.dart';

List<(String, double)> swlPerformancePoints(
  SwlAccumulatedStats stats, {String? playerId, required bool pitching},
) {
  if (stats.ambiguousParticipation) return const [];
  final metric = pitching ? 'ERA' : 'AVE';
  final points = <(String, double)>[];
  for (final (game, team) in stats.history) {
    final single = SwlAccumulatedStats([game], playerId: playerId, teamId: team,
      filter: (from: null, until: null, teamId: null));
    final label = pitching ? single.pitchingLabel : single.battingLabel;
    final cell = label.split(' · ').where((value) => value.startsWith('$metric ')).firstOrNull;
    final value = cell == null ? null : double.tryParse(cell.substring(metric.length + 1));
    if (value != null && value.isFinite && value >= 0) {
      points.add((game.code, value));
      if (points.length == 6) break;
    }
  }
  return points.reversed.toList();
}

class SwlStatsPerformance extends StatelessWidget {
  const SwlStatsPerformance({super.key, required this.stats, this.playerId,
    required this.pitching});

  final SwlAccumulatedStats stats;
  final String? playerId;
  final bool pitching;

  @override
  Widget build(BuildContext context) {
    final metric = pitching ? 'ERA' : 'AVE';
    final points = swlPerformancePoints(stats, playerId: playerId, pitching: pitching);
    if (points.isEmpty) return const SizedBox.shrink();
    return SwlCollapsibleSection(title: 'Evolución de $metric', children: [
      _PerformanceChart(metric: metric, points: points),
    ]);
  }
}

class _PerformanceChart extends StatelessWidget {
  const _PerformanceChart({required this.metric, required this.points});
  final String metric;
  final List<(String, double)> points;

  @override
  Widget build(BuildContext context) {
    final ceiling = points.fold<double>(0, (max, point) => point.$2 > max ? point.$2 : max);
    return Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('$metric por partido', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        for (final (code, value) in points)
          Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(children: [
            SizedBox(width: 83, child: Text(code, style: const TextStyle(fontSize: 11, color: Colors.white70))),
            Expanded(child: LinearProgressIndicator(
              value: ceiling == 0 ? 0 : value / ceiling,
              minHeight: 7, color: Colors.amber, backgroundColor: Colors.white24,
              borderRadius: BorderRadius.circular(5),
              semanticsLabel: '$metric en $code',
              semanticsValue: value.toStringAsFixed(metric == 'AVE' ? 3 : 2),
            )),
            SizedBox(width: 54, child: Text(value.toStringAsFixed(metric == 'AVE' ? 3 : 2),
              textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.bold))),
          ])),
      ],
    )));
  }
}

