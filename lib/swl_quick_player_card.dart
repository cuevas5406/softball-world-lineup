import 'package:flutter/material.dart';
import 'swl_accumulated_stats.dart';
import 'swl_stats_profiles.dart';

Future<void> swlShowQuickPlayerCard(
  BuildContext context, {
  required String name,
  required String matchStats,
  required Future<SwlStatsProfile> Function()? load,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _QuickPlayerCard(name: name, matchStats: matchStats, load: load),
  );
}

class _QuickPlayerCard extends StatefulWidget {
  const _QuickPlayerCard({required this.name, required this.matchStats, required this.load});
  final String name, matchStats;
  final Future<SwlStatsProfile> Function()? load;
  @override
  State<_QuickPlayerCard> createState() => _QuickPlayerCardState();
}

class _QuickPlayerCardState extends State<_QuickPlayerCard> {
  Future<SwlStatsProfile>? _history;
  int _discipline = 0;
  @override
  void initState() {
    super.initState();
    _history = widget.load == null ? null : Future.sync(widget.load!);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: FractionallySizedBox(
      heightFactor: .8,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(children: [
            const Icon(Icons.sports_baseball, color: Colors.amber),
            const SizedBox(width: 10),
            Expanded(child: Text(widget.name, style: Theme.of(context).textTheme.headlineSmall)),
            IconButton(tooltip: 'Cerrar ficha', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
          ]),
          const Text('FICHA DEPORTIVA · SOLO LECTURA', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          Card(child: ListTile(title: const Text('Este partido'), subtitle: Text(widget.matchStats))),
          const SizedBox(height: 12),
          Text('Temporada ${DateTime.now().year} · partidos oficiales', style: Theme.of(context).textTheme.titleMedium),
          if (_history == null)
            const ListTile(title: Text('Identidad deportiva no confirmada.'))
          else FutureBuilder<SwlStatsProfile>(
            future: _history,
            builder: (_, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()));
              }
              if (snapshot.hasError || !snapshot.hasData) {
                return ListTile(title: const Text('Estadísticas acumuladas no disponibles.'),
                  trailing: IconButton(tooltip: 'Reintentar', icon: const Icon(Icons.refresh),
                    onPressed: () => setState(() => _history = Future.sync(widget.load!))));
              }
              final profile = snapshot.data!;
              final stats = SwlAccumulatedStats(profile.games, playerId: profile.playerId, filter: swlStatsCurrentYear());
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Wrap(spacing: 8, children: [
                  for (final (index, label) in ['Bateo', 'Pitcheo', 'Defensa'].indexed)
                    ChoiceChip(label: Text(label), selected: _discipline == index,
                      selectedColor: Colors.amber,
                      labelStyle: TextStyle(color: _discipline == index ? Colors.black : null),
                      onSelected: (_) => setState(() => _discipline = index)),
                ]),
                Card(child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(switch (_discipline) {
                    0 => stats.battingLabel,
                    1 => stats.pitchingLabel,
                    _ => 'PO — · A — · E —\nSin estadísticas defensivas individuales verificadas.',
                  }, style: Theme.of(context).textTheme.titleMedium),
                )),
              ]);
            },
          ),
        ],
      ),
    ),
  );
}
