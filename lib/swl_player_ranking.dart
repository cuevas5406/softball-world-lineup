import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'swl_collapsible_section.dart';

typedef SwlRankingRow = ({int place, String name, int hits, int homeRuns});

class SwlPlayerRanking extends StatefulWidget {
  const SwlPlayerRanking({super.key, this.load});

  final Future<List<SwlRankingRow>> Function()? load;

  @override
  State<SwlPlayerRanking> createState() => _SwlPlayerRankingState();
}

class _SwlPlayerRankingState extends State<SwlPlayerRanking> {
  Future<List<SwlRankingRow>>? _ranking;

  Future<List<SwlRankingRow>> _load() async {
    final loader = widget.load;
    if (loader != null) return loader();
    final response = await Supabase.instance.client
        .rpc('swl_v59_player_hit_leaders')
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

  void _refresh() {
    final ranking = _load();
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
          FutureBuilder<List<SwlRankingRow>>(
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
                  trailing: TextButton(
                    onPressed: _refresh,
                    child: const Text('Reintentar'),
                  ),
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
                      leading: Text('${row.place}'),
                      title: Text(row.name),
                      subtitle: Text('${row.homeRuns} HR'),
                      trailing: Text('${row.hits} H'),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}
