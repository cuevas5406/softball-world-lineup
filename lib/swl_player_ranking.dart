import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'swl_collapsible_section.dart';

const _homeRunRankingEnabled = bool.fromEnvironment('SWL_RANKING_HR_ENABLED');

const _rbiRankingEnabled = bool.fromEnvironment('SWL_RANKING_CI_ENABLED');

const _averageRankingEnabled = bool.fromEnvironment('SWL_RANKING_AVE_ENABLED');

typedef SwlRankingRow = ({
  int place,
  String name,
  int hits,
  int homeRuns,
  int? rbi,
  num? average,
});

enum _RankingCategory {
  hits('Hits', 'hits', 'swl_v59_player_hit_leaders'),
  homeRuns('Jonrones', 'jonrones', 'swl_v59_player_home_run_leaders'),
  rbi('Impulsadas', 'impulsadas', 'swl_v59_player_rbi_leaders'),
  average('Promedio (AVE)', 'promedio de bateo', 'swl_v59_player_average_leaders');

  const _RankingCategory(this.label, this.stat, this.rpc);
  final String label, stat, rpc;
}

class SwlNationalRankingAction extends StatelessWidget {
  const SwlNationalRankingAction({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Ranking nacional',
    icon: const Icon(Icons.emoji_events_outlined, color: Colors.amber),
    onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => const _NationalRankingScreen(load: _loadRanking),
    )),
  );
}

class SwlPlayerRanking extends StatefulWidget {
  const SwlPlayerRanking({super.key, this.load});

  final Future<List<SwlRankingRow>> Function()? load;

  @override
  State<SwlPlayerRanking> createState() => _SwlPlayerRankingState();
}

class _SwlPlayerRankingState extends State<SwlPlayerRanking> {
  Future<List<SwlRankingRow>>? _ranking;
  late final _averageRanking = _loadRanking(category: _RankingCategory.average);

  void _refresh() {
    final ranking = (widget.load ?? _loadRanking)();
    setState(() {
      _ranking = ranking;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_averageRankingEnabled)
          FutureBuilder<List<SwlRankingRow>>(
            future: _averageRanking,
            builder: (context, snapshot) {
              final rows = snapshot.data;
              if (rows == null || rows.isEmpty) return const SizedBox.shrink();
              final leader = rows.first;
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.emoji_events, color: Colors.amber),
                  title: Text(rows.length > 1 && rows[1].place == leader.place
                      ? 'Líder nacional SWL · empate' : 'Líder nacional SWL'),
                  subtitle: Text('${leader.name}\n${formatSwlBattingAverage(leader.average)} AVE · ${leader.homeRuns} HR'),
                  isThreeLine: true,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => _NationalRankingScreen(
                      initialRanking: _averageRanking,
                      initialCategory: _RankingCategory.average,
                      load: widget.load ?? _loadRanking,
                    ),
                  )),
                ),
              );
            },
          ),
        SwlCollapsibleSection(
          title: 'Ranking de peloteros',
          subtitle: const Text('Líderes en hits · año actual'),
          onExpansionChanged: (open) {
            if (open) _refresh();
          },
          children: [
            if (_ranking case final ranking?)
              _RankingResults(ranking: ranking, retry: _refresh),
            if (_ranking case final ranking?)
              ListTile(
                leading: const Icon(Icons.emoji_events_outlined),
                title: const Text('Ver ranking nacional'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => _NationalRankingScreen(
                    initialRanking: ranking,
                    load: widget.load ?? _loadRanking,
                  ),
                )),
              ),
          ],
        ),
      ],
    );
  }
}

Future<List<SwlRankingRow>> _loadRanking({_RankingCategory category = _RankingCategory.hits}) async {
  final response = await Supabase.instance.client
      .rpc(category.rpc)
      .timeout(const Duration(seconds: 10));
  return [
    for (final row in response as List)
      (
        place: row['place'] as int,
        name: row['name'] as String,
        hits: row['hits'] as int,
        homeRuns: row['home_runs'] as int,
        rbi: row['rbi'] as int?,
        average: row['average'] as num?,
      ),
  ];
}


class _NationalRankingScreen extends StatefulWidget {
  const _NationalRankingScreen({
    this.initialRanking,
    this.initialCategory = _RankingCategory.hits,
    required this.load,
  });

  final Future<List<SwlRankingRow>>? initialRanking;
  final _RankingCategory initialCategory;
  final Future<List<SwlRankingRow>> Function() load;

  @override
  State<_NationalRankingScreen> createState() => _NationalRankingScreenState();
}

class _NationalRankingScreenState extends State<_NationalRankingScreen> {
  late Future<List<SwlRankingRow>> _ranking = widget.initialRanking ?? widget.load();

  late _RankingCategory _category = widget.initialCategory;

  Future<void> _refresh() => _selectCategory(_category);

  Future<void> _selectCategory(_RankingCategory category) async {
    final ranking = category == _RankingCategory.hits
        ? widget.load() : _loadRanking(category: category);
    setState(() {
      _category = category;
      _ranking = ranking;
    });
    try {
      await ranking;
    } catch (_) {
      // The results show the retry action.
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ranking nacional')),
    body: RefreshIndicator.noSpinner(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (_homeRunRankingEnabled || _rbiRankingEnabled || _averageRankingEnabled)
            Wrap(
              spacing: 8,
              children: [
                for (final category in [
                  _RankingCategory.hits,
                  if (_homeRunRankingEnabled) _RankingCategory.homeRuns,
                  if (_rbiRankingEnabled) _RankingCategory.rbi,
                  if (_averageRankingEnabled) _RankingCategory.average,
                ])
                  ChoiceChip(
                    label: Text(category.label),
                    selected: _category == category,
                    onSelected: (selected) {
                      if (selected && _category != category) _selectCategory(category);
                    },
                  ),
              ],
            ),
          Text(
            'Líderes en ${_category.stat} · año actual',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          _RankingResults(ranking: _ranking, retry: _refresh, showMedals: true, category: _category),
        ],
      ),
    ),
  );
}

class _RankingResults extends StatelessWidget {
  const _RankingResults({required this.ranking, required this.retry, this.showMedals = false, this.category = _RankingCategory.hits});

  final Future<List<SwlRankingRow>> ranking;
  final VoidCallback retry;
  final bool showMedals;
  final _RankingCategory category;

  @override
  Widget build(BuildContext context) => FutureBuilder<List<SwlRankingRow>>(
    future: ranking,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.all(16),
          child: LinearProgressIndicator(),
        );
      }
      if (snapshot.hasError) {
        return ListTile(
          title: const Text('Ranking no disponible.'),
          trailing: TextButton(onPressed: retry, child: const Text('Reintentar')),
        );
      }
      final rows = snapshot.requireData;
      if (rows.isEmpty) {
        return const ListTile(title: Text('Aún no hay líderes oficiales.'));
      }
      return Column(
        children: [
          for (final row in rows)
            ListTile(
              leading: Text(
                showMedals ? switch (row.place) {
                  1 => '🥇',
                  2 => '🥈',
                  3 => '🥉',
                  _ => '${row.place}',
                } : '${row.place}',
                semanticsLabel: 'Puesto ${row.place}',
              ),
              title: Text(row.name),
              subtitle: Text(category == _RankingCategory.hits ? '${row.homeRuns} HR' : '${row.hits} H'),
              trailing: Text(switch (category) {
                _RankingCategory.hits => '${row.hits} H',
                _RankingCategory.homeRuns => '${row.homeRuns} HR',
                _RankingCategory.rbi => '${row.rbi ?? '—'} CI',
                _RankingCategory.average => '${formatSwlBattingAverage(row.average)} AVE',
              }),
            ),
        ],
      );
    },
  );
}

String formatSwlBattingAverage(num? average) {
  if (average == null) return '—';
  final result = average.toStringAsFixed(3);
  return result.startsWith('0.') ? result.substring(1) : result;
}
