import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'swl_award_standings.dart';
import 'swl_agenda_date.dart';
import 'swl_collapsible_section.dart';
import 'swl_share_message.dart';

const _homeRunRankingEnabled = bool.fromEnvironment('SWL_RANKING_HR_ENABLED');

const _rbiRankingEnabled = bool.fromEnvironment('SWL_RANKING_CI_ENABLED');

const _averageRankingEnabled = bool.fromEnvironment('SWL_RANKING_AVE_ENABLED');

const _rankingCardsEnabled = bool.fromEnvironment('SWL_RANKING_CARDS_ENABLED');

const _allProvinceCategoriesEnabled =
    bool.fromEnvironment('SWL_RANKING_ALL_PROVINCES_ENABLED');
const _provinceRankingEnabled = bool.fromEnvironment('SWL_RANKING_PROVINCE_ENABLED');

typedef SwlRankingRow = ({
  int place,
  String name,
  int hits,
  int homeRuns,
  int? rbi,
  num? average,
  String? playerId,
  String? photoUrl,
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
                  leading: leader.photoUrl == null
                      ? const Icon(Icons.emoji_events, color: Colors.amber)
                      : _RankingAvatar(photoUrl: leader.photoUrl),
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
        if (swlAwardsHomeEnabled) ...[
          const SwlAwardsHome(),
          for (final kind in SwlAwardKind.values)
            ListTile(
              title: Text('Top 100 nacional · ${_topDiscipline(kind)}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => _NationalTopPage(kind: kind),
              )),
            ),
        ],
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

Future<List<SwlRankingRow>> _loadRanking({
  _RankingCategory category = _RankingCategory.hits,
  String? province,
}) async {
  final rpc = switch ((category, province)) {
    (_RankingCategory.hits, String()) => 'swl_v59_player_hits_by_province',
    (_RankingCategory.homeRuns, String()) => 'swl_v59_player_home_runs_by_province',
    (_RankingCategory.rbi, String()) => 'swl_v59_player_rbi_by_province',
    (_RankingCategory.average, final String _) => 'swl_v59_player_average_by_province',
    (_RankingCategory.average, null) when _rankingCardsEnabled => 'swl_v59_player_average_cards',
    _ => category.rpc,
  };
  final response = await Supabase.instance.client
      .rpc(rpc, params: province == null ? null : {'p_province': province})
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
        playerId: row['player_id'] as String?,
        photoUrl: row['photo_url'] as String?,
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

  String? _province;
  late Future<List<String>> _provinces = _loadProvinces();

  Future<List<String>> _loadProvinces() async {
    final result = await Supabase.instance.client
        .rpc('swl_v59_ranking_provinces')
        .timeout(const Duration(seconds: 10));
    return [for (final row in result as List) row['province'] as String];
  }

  Future<void> _refresh() => _selectCategory(_category, province: _province);

  Future<void> _selectCategory(_RankingCategory category, {String? province}) async {
    final ranking = category == _RankingCategory.hits && province == null
        ? widget.load() : _loadRanking(category: category, province: province);
    setState(() {
      _category = category;
      _province = province;
      _ranking = ranking;
    });
    try {
      await ranking;
    } catch (_) {
      // The results show the retry action.
    }
  }

  Widget _buildProvinceSelector() => FutureBuilder<List<String>>(
    future: _provinces,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return TextButton(
          onPressed: () => setState(() {
            _provinces = _loadProvinces();
          }),
          child: const Text('Reintentar cargar provincias'),
        );
      }
      if (!snapshot.hasData) return const LinearProgressIndicator();
      return DropdownButton<String>(
        isExpanded: true,
        value: _province ?? '',
        items: [
          const DropdownMenuItem(value: '', child: Text('Nacional')),
          for (final province in snapshot.requireData)
            DropdownMenuItem(value: province, child: Text(province)),
        ],
        onChanged: (value) {
          if (value != null) {
            _selectCategory(_category, province: value.isEmpty ? null : value);
          }
        },
      );
    },
  );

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
                      if (selected && _category != category) {
                        _selectCategory(category,
                          province: _allProvinceCategoriesEnabled ? _province : null,
                        );
                      }
                    },
                  ),
              ],
            ),
          if (_allProvinceCategoriesEnabled ||
              (_provinceRankingEnabled && _category == _RankingCategory.average))
            _buildProvinceSelector(),
          Text(
            'Líderes en ${_category.stat} · año actual',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          _RankingResults(ranking: _ranking, retry: _refresh, showMedals: true, category: _category, province: _province),
        ],
      ),
    ),
  );
}

class _RankingResults extends StatelessWidget {
  const _RankingResults({required this.ranking, required this.retry, this.showMedals = false, this.category = _RankingCategory.hits, this.province});

  final Future<List<SwlRankingRow>> ranking;
  final VoidCallback retry;
  final bool showMedals;
  final _RankingCategory category;
  final String? province;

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
              onTap: category == _RankingCategory.average && row.playerId != null
                  ? () => _showRankingCard(context, row, province) : null,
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

class _RankingAvatar extends StatelessWidget {
  const _RankingAvatar({required this.photoUrl});

  final String? photoUrl;

  @override
  Widget build(BuildContext context) {
    const fallback = CircleAvatar(child: Icon(Icons.person_outline));
    final photo = photoUrl;
    if (photo == null || photo.isEmpty) return fallback;
    return ClipOval(
      child: Image.network(
        photo,
        width: 40,
        height: 40,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}

void _showRankingCard(BuildContext context, SwlRankingRow row, String? province) {
  final scope = province == null ? 'Ranking nacional' : 'Ranking de $province';
  final summary = 'Puesto ${row.place} · ${formatSwlBattingAverage(row.average)} AVE · ${row.homeRuns} HR';
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          ListTile(
            leading: _RankingAvatar(photoUrl: row.photoUrl),
            title: Text(row.name),
            subtitle: Text('$scope · año actual\n$summary'),
            isThreeLine: true,
          ),
          if (swlAwardsHomeEnabled && row.playerId != null)
            _NationalTopBadges(playerId: row.playerId!),
          FilledButton.icon(
            icon: const Icon(Icons.share_outlined),
            label: const Text('Compartir puesto'),
            onPressed: () {
              Navigator.of(sheet).pop();
              swlShareMessage(
                context,
                subject: '$scope SWL',
                message: '$scope SWL · AVE del año\n${row.name}\n$summary',
              );
            },
          ),
        ],
      ),
    ),
  );
}

String _topDiscipline(SwlAwardKind kind) =>
    kind == SwlAwardKind.batting ? 'Bateo' : 'Pitcheo';

class _NationalTopPage extends StatefulWidget {
  const _NationalTopPage({required this.kind});

  final SwlAwardKind kind;

  @override
  State<_NationalTopPage> createState() => _NationalTopPageState();
}

class _NationalTopPageState extends State<_NationalTopPage> {
  final _today = swlVenueClock(DateTime.now());
  late var _standings = _read();

  Future<SwlPublishedAward?> _read() => swlReadAwardStandings(
    widget.kind, SwlAwardPeriod.year, SwlAwardPeriod.year.start(_today),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Top 100 · ${_topDiscipline(widget.kind)}')),
    body: FutureBuilder<SwlPublishedAward?>(
      future: _standings,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: TextButton(
            onPressed: () => setState(() => _standings = _read()),
            child: const Text('Reintentar consulta'),
          ));
        }
        final award = snapshot.data;
        if (award == null || award.nationalTop.isEmpty) {
          return Center(child: Text('Sin clasificación nacional publicada para ${_today.year}.'));
        }
        return ListView(
          children: [
            ListTile(title: Text('Nacional · ${_today.year}'), subtitle: Text(award.revisionLabel)),
            for (final row in award.nationalTop)
              ListTile(
                leading: _RankingAvatar(photoUrl: row.photoUrl),
                title: Text('${row.place}. ${row.name}'),
                subtitle: Text(row.summary(widget.kind)),
                onTap: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (_) => SafeArea(child: ListView(
                    shrinkWrap: true,
                    children: [
                      ListTile(
                        leading: _RankingAvatar(photoUrl: row.photoUrl),
                        title: Text(row.name),
                        subtitle: Text(row.summary(widget.kind)),
                      ),
                      if (row.playerId != null)
                        _NationalTopBadges(playerId: row.playerId!)
                      else
                        ListTile(title: Text(
                          '#${row.place} nacional · ${_topDiscipline(widget.kind)} · ${_today.year}',
                        )),
                    ],
                  )),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class _NationalTopBadges extends StatefulWidget {
  const _NationalTopBadges({required this.playerId});

  final String playerId;

  @override
  State<_NationalTopBadges> createState() => _NationalTopBadgesState();
}

class _NationalTopBadgesState extends State<_NationalTopBadges> {
  final _today = swlVenueClock(DateTime.now());

  Future<SwlPublishedAward?> _read(SwlAwardKind kind) async {
    try {
      return await swlReadAwardStandings(
        kind, SwlAwardPeriod.year, SwlAwardPeriod.year.start(_today),
      );
    } catch (_) {
      return null;
    }
  }

  late final _standings = Future.wait(SwlAwardKind.values.map(_read));

  @override
  Widget build(BuildContext context) => FutureBuilder<List<SwlPublishedAward?>>(
    future: _standings,
    builder: (context, snapshot) {
      final awards = snapshot.data;
      if (awards == null) return const SizedBox.shrink();
      return Column(
        children: [
          for (final kind in SwlAwardKind.values)
            for (final row in awards[kind.index]?.nationalTop ?? const <SwlAwardPosition>[])
              if (row.playerId == widget.playerId)
                ListTile(
                  title: Text('#${row.place} nacional · ${_topDiscipline(kind)} · ${_today.year}'),
                  subtitle: Text(awards[kind.index]!.revisionLabel),
                ),
        ],
      );
    },
  );
}
