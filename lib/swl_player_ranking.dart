import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'swl_collapsible_section.dart';

const _homeRunRankingEnabled = bool.fromEnvironment('SWL_RANKING_HR_ENABLED');

typedef SwlRankingRow = ({int place, String name, int hits, int homeRuns});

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

  void _refresh() {
    final ranking = (widget.load ?? _loadRanking)();
    setState(() {
      _ranking = ranking;
    });
  }

  @override
  Widget build(BuildContext context) {
    return SwlCollapsibleSection(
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
    );
  }
}

Future<List<SwlRankingRow>> _loadRanking({bool homeRuns = false}) async {
  final response = await Supabase.instance.client
      .rpc(homeRuns ? 'swl_v59_player_home_run_leaders' : 'swl_v59_player_hit_leaders')
      .timeout(const Duration(seconds: 10));
  return [
    for (final row in response as List)
      (
        place: row['place'] as int,
        name: row['name'] as String,
        hits: row['hits'] as int,
        homeRuns: row['home_runs'] as int,
      ),
  ];
}


class _NationalRankingScreen extends StatefulWidget {
  const _NationalRankingScreen({this.initialRanking, required this.load});

  final Future<List<SwlRankingRow>>? initialRanking;
  final Future<List<SwlRankingRow>> Function() load;

  @override
  State<_NationalRankingScreen> createState() => _NationalRankingScreenState();
}

class _NationalRankingScreenState extends State<_NationalRankingScreen> {
  late Future<List<SwlRankingRow>> _ranking = widget.initialRanking ?? widget.load();

  bool _homeRuns = false;

  Future<void> _refresh() => _selectCategory(_homeRuns);

  Future<void> _selectCategory(bool homeRuns) async {
    final ranking = homeRuns ? _loadRanking(homeRuns: true) : widget.load();
    setState(() {
      _homeRuns = homeRuns;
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
          if (_homeRunRankingEnabled)
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Hits'),
                  selected: !_homeRuns,
                  onSelected: (selected) {
                    if (selected && _homeRuns) _selectCategory(false);
                  },
                ),
                ChoiceChip(
                  label: const Text('Jonrones'),
                  selected: _homeRuns,
                  onSelected: (selected) {
                    if (selected && !_homeRuns) _selectCategory(true);
                  },
                ),
              ],
            ),
          Text(
            _homeRuns ? 'Líderes en jonrones · año actual' : 'Líderes en hits · año actual',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          _RankingResults(ranking: _ranking, retry: _refresh, showMedals: true, homeRunFirst: _homeRuns),
        ],
      ),
    ),
  );
}

class _RankingResults extends StatelessWidget {
  const _RankingResults({required this.ranking, required this.retry, this.showMedals = false, this.homeRunFirst = false});

  final Future<List<SwlRankingRow>> ranking;
  final VoidCallback retry;
  final bool showMedals;
  final bool homeRunFirst;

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
              subtitle: Text(homeRunFirst ? '${row.hits} H' : '${row.homeRuns} HR'),
              trailing: Text(homeRunFirst ? '${row.homeRuns} HR' : '${row.hits} H'),
            ),
        ],
      );
    },
  );
}
