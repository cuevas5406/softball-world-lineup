import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'swl_agenda_date.dart';
import 'swl_sports_photo.dart';
import 'swl_live_pitching_ranking.dart';

import 'swl_dominican_provinces.dart';

const swlNationalTopLimit = 100;

const swlAwardsHomeEnabled = bool.fromEnvironment('SWL_AWARDS_HOME_ENABLED');

enum SwlAwardKind {
  batting('BATTING', 'MVP de bateo'),
  pitching('PITCHING', 'Pitcher destacado');

  const SwlAwardKind(this.value, this.label);
  final String value, label;
}

enum SwlAwardPeriod {
  month('MONTH', 'Mes'),
  year('YEAR', 'Año');

  const SwlAwardPeriod(this.value, this.label);
  final String value, label;

  String start(DateTime day) {
    final month = this == SwlAwardPeriod.month ? day.month : 1;
    return '${day.year}-${month.toString().padLeft(2, '0')}-01';
  }
}

typedef SwlAwardLoad = Future<SwlPublishedAward?> Function(
  SwlAwardKind award,
  SwlAwardPeriod period,
  String start, {
  String? province,
  String? municipality,
});

class SwlPublishedAward {
  SwlPublishedAward.fromJson(Map<String, dynamic> data)
      : official = data['state'] == 'OFFICIAL',
        live = data['state'] == 'LIVE',
        revision = data['revision'] as int,
        pendingPlayers = data['pendingPlayers'] as int? ?? 0,
        pendingTeamGames = data['pendingTeamGames'] as int? ?? 0,
        rows = (data['positions'] as List).map((row) => SwlAwardPosition._(row as Map)).toList();

  final bool official, live;
  final int revision, pendingPlayers, pendingTeamGames;
  final List<SwlAwardPosition> rows;

  Iterable<SwlAwardPosition> get nationalTop =>
      rows.where((row) => row.place >= 1 && row.place <= swlNationalTopLimit);

  String get revisionLabel => live ? 'Acumulado de partidos oficiales' : '${official ? 'Oficial' : 'Provisional'} · Revisión $revision';
}

class SwlAwardPosition {
  SwlAwardPosition._(Map data)
      : place = data['place'] as int,
        playerId = data['playerId'] as String?,
        name = data['name'] as String,
        score = data['score'] as num,
        photoUrl = data['photoUrl'] as String?,
        stats = Map<String, dynamic>.from(data['stats'] as Map);

  final int place;
  final String? playerId;
  final String name;
  final num score;
  final String? photoUrl;
  final Map<String, dynamic> stats;

  String summary(SwlAwardKind kind) {
    final metrics = kind == SwlAwardKind.batting
        ? [('hits', 'H', 0), ('homeRuns', 'HR', 0), ('rbi', 'CI', 0), ('average', 'AVE', 3)]
        : [('era', 'EFE', 2), ('whip', 'WHIP', 2), ('earnedRuns', 'CL', 0), ('strikeouts', 'K', 0)];
    return [
      '${score.toStringAsFixed(1)} pts',
      for (final (key, label, decimals) in metrics)
        if (stats[key] case final num value) '${value.toStringAsFixed(decimals)} $label',
      if (kind == SwlAwardKind.pitching)
        if (stats['outs'] case final int outs when outs >= 0)
        '${outs ~/ 3}.${outs % 3} IP',
    ].join(' · ');
  }
}

Future<SwlPublishedAward?> swlReadAwardStandings(
  SwlAwardKind award, SwlAwardPeriod period, String start, {
  String? province, String? municipality,
}) async {
  final data = await Supabase.instance.client.rpc('swl_v59_award_standings', params: {
    'p_start': start,
    'p_period': period.value,
    'p_award': award.value,
    'p_province': province,
    'p_municipality': municipality,
  }).timeout(const Duration(seconds: 12));
  return _awardWithSportsPhotos(data);
}

Future<SwlPublishedAward?> swlReadNationalTop(SwlAwardKind kind, DateTime day) async {
  if (swlLiveBattingRankingEnabled && kind == SwlAwardKind.batting) {
    return swlReadLiveBatting(SwlAwardPeriod.year, SwlAwardPeriod.year.start(day), limit: 100);
  }
  if (swlLivePitchingRankingEnabled && kind == SwlAwardKind.pitching) {
    return swlReadLivePitching(SwlAwardPeriod.year, SwlAwardPeriod.year.start(day), limit: 100);
  }
  final data = await Supabase.instance.client.rpc('swl_v59_national_top_100', params: {
    'p_start': SwlAwardPeriod.year.start(day),
    'p_award': kind.value,
  }).timeout(const Duration(seconds: 12));
  return _awardWithSportsPhotos(data);
}

const swlLiveBattingRankingEnabled =
    bool.fromEnvironment('SWL_LIVE_BATTING_RANKING_ENABLED');

const swlLivePitchingRankingEnabled =
    bool.fromEnvironment('SWL_LIVE_PITCHING_RANKING_ENABLED');

bool swlLiveRankingEnabled(SwlAwardKind kind) => kind == SwlAwardKind.batting
    ? swlLiveBattingRankingEnabled : swlLivePitchingRankingEnabled;

typedef SwlLiveBattingLoad = Future<SwlPublishedAward?> Function(
  SwlAwardPeriod period, String start, {
  String? province, String? municipality, String? sector, required int limit,
});

Future<SwlPublishedAward?> swlReadLiveBatting(
  SwlAwardPeriod period, String start, {
  String? province, String? municipality, String? sector, required int limit,
}) async {
  final data = await Supabase.instance.client.rpc('swl_v59_live_batting_top', params: {
    'p_start': start, 'p_period': period.value,
    'p_province': province, 'p_municipality': municipality, 'p_limit': limit, 'p_sector': sector,
  }).timeout(const Duration(seconds: 12));
  return _awardWithSportsPhotos(data);
}

/// No cached publication and no privileged credentials in the client.
/// The server verifies the complete official-game snapshot on every page.
Future<SwlPublishedAward?> swlReadLivePitching(
  SwlAwardPeriod period, String start, {
  String? province, String? municipality, String? sector, required int limit,
}) async {
  final client = Supabase.instance.client;
  final account = client.auth.currentUser?.id;
  if (account == null) throw StateError('Sesión requerida');
  final ranking = SwlLivePitchingAccumulator();
  String? snapshot, beforeDate, beforeId;
  final cursors = <(String,String)>{};
  while (true) {
    final data = await client.rpc('swl_v59_live_pitching_page', params: {
      'p_start': start, 'p_period': period.value,
      'p_province': province, 'p_municipality': municipality,
      'p_before_date': beforeDate, 'p_before_id': beforeId, 'p_snapshot': snapshot, 'p_sector': sector,
    }).timeout(const Duration(seconds: 20));
    if (client.auth.currentUser?.id != account) throw StateError('Sesión cambió');
    final page = Map<String,dynamic>.from(data as Map);
    final token = page['snapshot'] as String;
    if (token.isEmpty || (snapshot != null && token != snapshot)) {
      throw StateError('La clasificación cambió; actualiza la consulta');
    }
    snapshot = token;
    for (final row in (page['players'] as List).cast<Map>()) {
      ranking.addPlayer(row['id'] as String, row['name'] as String);
    }
    final games = (page['games'] as List).cast<Map>();
    if (beforeId != null && games.isEmpty) throw StateError('Página vacía inesperada');
    for (final row in games) {
      ranking.addGame(Map<String,dynamic>.from(row['source'] as Map),
        (row['scope'] as List).cast<String>().toSet());
    }
    final next = page['next'];
    if (next == null) break;
    if (next is! Map || games.isEmpty) throw StateError('Página incompleta');
    beforeDate = next['date'] as String;
    beforeId = next['id'] as String;
    if (!cursors.add((beforeDate,beforeId))) throw StateError('Cursor repetido');
  }
  final result = await _awardWithSportsPhotos(ranking.result(limit: limit));
  if (client.auth.currentUser?.id != account) throw StateError('Sesión cambió');
  return result;
}

Future<SwlPublishedAward?> _awardWithSportsPhotos(dynamic data) async {
  if (data == null) return null;
  final item = Map<String, dynamic>.from(data as Map);
  if (swlSportsPhotoEnabled) {
    final positions = item['positions'] as List;
    final photos = await swlSportsPhotoUrls(Supabase.instance.client,
        positions.whereType<Map>().map((row) => row['playerId']).whereType<String>());
    item['positions'] = [
      for (final row in positions)
        {...(row as Map), if (photos[row['playerId']] case final String url) 'photoUrl': url},
    ];
  }
  return SwlPublishedAward.fromJson(item);
}

Future<List<String>> swlReadRankingMunicipalities(String province) async {
  final data = await Supabase.instance.client.rpc('swl_v59_team_municipalities',
    params: {'p_province': province}).timeout(const Duration(seconds: 12));
  return [for (final row in data as List) row['municipality'] as String];
}

class SwlAwardsHome extends StatefulWidget {
  const SwlAwardsHome({
    super.key, this.load = swlReadAwardStandings, this.loadMunicipalities = swlReadRankingMunicipalities,
  });

  final SwlAwardLoad load;
  final Future<List<String>> Function(String) loadMunicipalities;

  @override
  State<SwlAwardsHome> createState() => _SwlAwardsHomeState();
}

class _SwlAwardsHomeState extends State<SwlAwardsHome> {
  final _today = swlVenueClock(DateTime.now());
  var _period = SwlAwardPeriod.month;
  late var _results = _read(_period);

  Future<List<SwlPublishedAward?>> _read(SwlAwardPeriod period) => Future.wait([
    for (final kind in SwlAwardKind.values) widget.load(kind, period, period.start(_today)),
  ]);

  @override
  Widget build(BuildContext context) => Card(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ListTile(leading: Icon(Icons.emoji_events_outlined), title: Text('Premios SWL')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: SegmentedButton<SwlAwardPeriod>(
            segments: [
              for (final period in SwlAwardPeriod.values)
                ButtonSegment(value: period, label: Text(period.label)),
            ],
            selected: {_period},
            onSelectionChanged: (selection) => setState(() {
              _period = selection.single;
              _results = _read(_period);
            }),
          ),
        ),
        FutureBuilder<List<SwlPublishedAward?>>(
          future: _results,
          builder: (context, snapshot) {
            final fresh = snapshot.connectionState == ConnectionState.done;
            final results = fresh ? snapshot.data : null;
            return Column(
              children: [
                for (final kind in SwlAwardKind.values)
                  ListTile(
                    title: Text(kind.label),
                    subtitle: Text(_leaderLabel(results == null ? null : results[kind.index],
                      waiting: !fresh, failed: fresh && snapshot.hasError)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => _AwardStandingsPage(
                        kind: kind, period: _period, start: _period.start(_today),
                        load: widget.load, loadMunicipalities: widget.loadMunicipalities,
                      ),
                    )),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
}

String _leaderLabel(SwlPublishedAward? award, {required bool waiting, required bool failed}) {
  if (waiting) return 'Consultando líderes…';
  if (failed) return 'Consulta pendiente';
  if (award == null) return 'Sin resultado publicado';
  final leaders = award.rows.where((row) => row.place == 1).map((row) => row.name).toList();
  if (leaders.isEmpty) return award.revisionLabel;
  final names = leaders.take(2).join(' y ');
  final more = leaders.length > 2 ? ' y ${leaders.length - 2} más' : '';
  return '$names$more\n${award.revisionLabel}';
}

class _AwardStandingsPage extends StatefulWidget {
  const _AwardStandingsPage({
    required this.kind, required this.period, required this.start, required this.load,
    required this.loadMunicipalities,
  });

  final SwlAwardKind kind;
  final SwlAwardPeriod period;
  final String start;
  final SwlAwardLoad load;
  final Future<List<String>> Function(String) loadMunicipalities;

  @override
  State<_AwardStandingsPage> createState() => _AwardStandingsPageState();
}

class _AwardStandingsPageState extends State<_AwardStandingsPage> {
  String? _province, _municipality;
  Future<List<String>>? _municipalities;
  late var _ranking = _read();

  Future<SwlPublishedAward?> _read() => widget.load(widget.kind, widget.period, widget.start,
    province: _province, municipality: _municipality);

  void _selectProvince(String? value) => setState(() {
    _province = value;
    _municipality = null;
    _municipalities = value == null ? null : widget.loadMunicipalities(value);
    _ranking = _read();
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.kind.label)),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(widget.period == SwlAwardPeriod.year ? widget.start.substring(0, 4)
            : widget.start.substring(0, 7)),
        DropdownButton<String>(
          key: const Key('award-province'),
          isExpanded: true,
          value: _province ?? '',
          items: [
            const DropdownMenuItem(value: '', child: Text('Nacional')),
            for (final province in swlDominicanProvinces)
              DropdownMenuItem(value: province, child: Text(province)),
          ],
          onChanged: (value) => _selectProvince(value == '' ? null : value),
        ),
        if (_municipalities case final municipalities?)
          FutureBuilder<List<String>>(
            future: municipalities,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Text('Consultando municipios…');
              }
              if (snapshot.hasError) {
                return TextButton(
                  onPressed: () => _selectProvince(_province),
                  child: const Text('Reintentar municipios'),
                );
              }
              return DropdownButton<String>(
                key: const Key('award-municipality'),
                isExpanded: true,
                value: _municipality ?? '',
                items: [
                  const DropdownMenuItem(value: '', child: Text('Todos los municipios')),
                  for (final municipality in snapshot.data ?? const <String>[])
                    DropdownMenuItem(value: municipality, child: Text(municipality)),
                ],
                onChanged: (value) => setState(() {
                  _municipality = value == '' ? null : value;
                  _ranking = _read();
                }),
              );
            },
          ),
        FutureBuilder<SwlPublishedAward?>(
          future: _ranking,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator();
            }
            if (snapshot.hasError) {
              return TextButton(
                onPressed: () => setState(() => _ranking = _read()),
                child: const Text('Reintentar consulta'),
              );
            }
            final award = snapshot.data;
            if (award == null || award.rows.isEmpty) return const Text('Sin resultado publicado');
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(award.revisionLabel),
                for (final row in award.rows)
                  ListTile(
                    leading: _AwardAvatar(row: row),
                    title: Text('${row.place}. ${row.name}'),
                    subtitle: Text(row.summary(widget.kind)),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
}

class _AwardAvatar extends StatelessWidget {
  const _AwardAvatar({required this.row});

  final SwlAwardPosition row;

  @override
  Widget build(BuildContext context) {
    final initials = row.name.split(RegExp(r'\s+')).where((part) => part.isNotEmpty)
        .take(2).map((part) => String.fromCharCode(part.runes.first)).join().toUpperCase();
    final fallback = CircleAvatar(child: initials.isEmpty ? const Icon(Icons.person) : Text(initials));
    final url = Uri.tryParse(row.photoUrl ?? '');
    if (url?.scheme != 'https' || !url!.hasAuthority) return fallback;
    return ClipOval(
      child: Image.network(url.toString(), width: 40, height: 40, fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback),
    );
  }
}

typedef SwlNationalTopLoad = Future<SwlPublishedAward?> Function(
    SwlAwardKind kind, DateTime day);

const swlNationalTopCardEnabled =
    bool.fromEnvironment('SWL_NATIONAL_TOP_CARD_ENABLED');

/// Resolve the exact sports identity in the authoritative national Top 100.
/// Missing, ambiguous or out-of-range positions never produce a badge.
SwlAwardPosition? swlNationalTopPosition(SwlPublishedAward? award, String playerId) {
  if (award == null || playerId.trim().isEmpty) return null;
  final matches = award.nationalTop.where((row) => row.playerId == playerId).toList();
  return matches.length == 1 ? matches.single : null;
}

/// A national year ranking uses the same authoritative accumulated or published
/// results as the ranking screen, never inferred from a name or partial history.
class SwlNationalTopCardRanks extends StatefulWidget {
  const SwlNationalTopCardRanks({
    super.key, required this.playerId, required this.day,
    this.load = swlReadNationalTop,
  });

  final String playerId;
  final DateTime day;
  final SwlNationalTopLoad load;

  @override
  State<SwlNationalTopCardRanks> createState() =>
      _SwlNationalTopCardRanksState();
}

class _SwlNationalTopCardRanksState extends State<SwlNationalTopCardRanks> {
  late Future<List<(SwlAwardKind, SwlPublishedAward, SwlAwardPosition)>> _ranks;

  @override
  void initState() {
    super.initState();
    _ranks = _read();
  }

  @override
  void didUpdateWidget(covariant SwlNationalTopCardRanks oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playerId != widget.playerId ||
        oldWidget.day.year != widget.day.year ||
        oldWidget.load != widget.load) {
      _ranks = _read();
    }
  }

  Future<(SwlAwardKind, SwlPublishedAward, SwlAwardPosition)?> _one(
      SwlAwardKind kind, String playerId, DateTime day) async {
    try {
      final award = await widget.load(kind, day);
      final rank = swlNationalTopPosition(award, playerId);
      if (award == null || rank == null) return null;
      return (kind, award, rank);
    } catch (_) {
      return null;
    }
  }

  Future<List<(SwlAwardKind, SwlPublishedAward, SwlAwardPosition)>> _read() async {
    final id = widget.playerId;
    final day = widget.day;
    if (id.trim().isEmpty) return [];
    final ranks = await Future.wait([
      for (final kind in SwlAwardKind.values) _one(kind, id, day),
    ]);
    return [for (final result in ranks) if (result != null) result];
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<
      List<(SwlAwardKind, SwlPublishedAward, SwlAwardPosition)>>(
    future: _ranks,
    builder: (context, snapshot) {
      // FutureBuilder may retain the previous data during a changed identity.
      if (snapshot.connectionState != ConnectionState.done ||
          snapshot.hasError || (snapshot.data?.isEmpty ?? true)) {
        return const SizedBox.shrink();
      }
      return Card(child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Top 100 nacional · ${widget.day.year}',
              style: Theme.of(context).textTheme.titleMedium),
          for (final (kind, award, rank) in snapshot.data!)
            Text('${kind == SwlAwardKind.batting ? 'Bateo' : 'Pitcheo'} · #${rank.place} · ${award.revisionLabel}'),
        ]),
      ));
    },
  );
}

/// Candidate live batting ranking. The release flag is deliberately disabled
/// until the server query and the remaining ranking disciplines are validated.
typedef SwlRankingSector = ({String key, String label});
Future<List<SwlRankingSector>> swlReadRankingSectors(String province, String municipality) async {
  final data = await Supabase.instance.client.rpc('swl_v59_ranking_sectors', params: {
    'p_province':province, 'p_municipality':municipality,
  }).timeout(const Duration(seconds: 12));
  return [for (final row in data as List)
    (key:row['sector_key'] as String, label:row['sector'] as String)];
}

class SwlLiveBattingRankingPage extends StatefulWidget {
  const SwlLiveBattingRankingPage({
    super.key,
    this.load,
    this.kind = SwlAwardKind.batting,
    this.loadSectors = swlReadRankingSectors,
    this.loadMunicipalities = swlReadRankingMunicipalities,
    this.day,
  });
  final SwlLiveBattingLoad? load;
  final SwlAwardKind kind;
  final Future<List<SwlRankingSector>> Function(String,String) loadSectors;
  final Future<List<String>> Function(String) loadMunicipalities;
  final DateTime? day;

  @override
  State<SwlLiveBattingRankingPage> createState() => _SwlLiveBattingRankingPageState();
}

class _SwlLiveBattingRankingPageState extends State<SwlLiveBattingRankingPage> {
  late final _today = widget.day ?? swlVenueClock(DateTime.now());
  late int _year = _today.year;
  late int _month = _today.month;
  var _period = SwlAwardPeriod.year;
  var _limit = 100;
  String? _province, _municipality, _sector;
  Future<List<SwlRankingSector>>? _sectors;
  Future<List<String>>? _municipalities;
  late Future<SwlPublishedAward?> _rows = _read();

  Future<SwlPublishedAward?> _read() => (widget.load ?? (widget.kind == SwlAwardKind.batting
      ? swlReadLiveBatting : swlReadLivePitching))(
    _period, _period.start(DateTime(_year, _month)),
    province: _province, municipality: _municipality, sector: _sector, limit: _limit,
  );

  void _change(VoidCallback update) => setState(() {
    update();
    _rows = _read();
  });

  void _selectProvince(String? value) => _change(() {
    _province = value;
    _municipality = null;
    _sector = null;
    _sectors = null;
    _municipalities = value == null ? null : widget.loadMunicipalities(value);
  });

  void _selectMunicipality(String? value) => _change(() {
    _municipality = value;
    _sector = null;
    _sectors = value == null || _province == null ? null : widget.loadSectors(_province!,value);
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Top $_limit · ${widget.kind == SwlAwardKind.batting ? 'Bateo' : 'Pitcheo'}'), actions: [
      IconButton(tooltip: 'Actualizar ranking', icon: const Icon(Icons.refresh),
        onPressed: () => _change(() {})),
    ]),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      DropdownButton<SwlAwardPeriod>(
        isExpanded: true, value: _period,
        items: const [
          DropdownMenuItem(value: SwlAwardPeriod.month, child: Text('Mensual')),
          DropdownMenuItem(value: SwlAwardPeriod.year, child: Text('Anual acumulado')),
        ],
        onChanged: (value) { if (value != null) _change(() => _period = value); },
      ),
      DropdownButton<int>(
        isExpanded: true, value: _year,
        items: [for (var y = _today.year; y >= _today.year - 4; y--)
          DropdownMenuItem(value: y, child: Text('$y'))],
        onChanged: (value) { if (value != null) _change(() {
          _year = value;
          if (_year == _today.year && _month > _today.month) _month = _today.month;
        }); },
      ),
      if (_period == SwlAwardPeriod.month)
        DropdownButton<int>(
          isExpanded: true, value: _month,
          items: [for (var m = 1; m <= (_year == _today.year ? _today.month : 12); m++)
            DropdownMenuItem(value: m, child: Text(const [
              'Enero','Febrero','Marzo','Abril','Mayo','Junio','Julio',
              'Agosto','Septiembre','Octubre','Noviembre','Diciembre',
            ][m - 1]))],
          onChanged: (value) { if (value != null) _change(() => _month = value); },
        ),
      DropdownButton<String>(
        key: const Key('live-ranking-province'), isExpanded: true, value: _province ?? '',
        items: [
          const DropdownMenuItem(value: '', child: Text('Nacional')),
          for (final province in swlDominicanProvinces)
            DropdownMenuItem(value: province, child: Text(province)),
        ],
        onChanged: (value) => _selectProvince(value == '' ? null : value),
      ),
      if (_municipalities case final municipalities?)
        FutureBuilder<List<String>>(
          future: municipalities,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) return const LinearProgressIndicator();
            if (snapshot.hasError) return TextButton(
              onPressed: () => _selectProvince(_province), child: const Text('Reintentar municipios'));
            return DropdownButton<String>(
              key: const Key('live-ranking-municipality'), isExpanded: true, value: _municipality ?? '',
              items: [
                const DropdownMenuItem(value: '', child: Text('Todos los municipios')),
                for (final m in (snapshot.data ?? const <String>[]).toSet())
                  DropdownMenuItem(value: m, child: Text(m)),
              ],
              onChanged: (value) => _selectMunicipality(value == '' ? null : value),
            );
          },
        ),
      if (_sectors case final sectors?)
        FutureBuilder<List<SwlRankingSector>>(
          future: sectors,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) return const LinearProgressIndicator();
            if (snapshot.hasError) return TextButton(
              onPressed: () => _selectMunicipality(_municipality), child: const Text('Reintentar sectores'));
            final items = snapshot.data ?? const <SwlRankingSector>[];
            return DropdownButton<String>(
              key: const Key('live-ranking-sector'), isExpanded: true, value: _sector ?? '',
              items: [
                DropdownMenuItem(value: '', child: Text(items.isEmpty ? 'Sin sectores registrados' : 'Todos los sectores')),
                for (final s in items) DropdownMenuItem(value:s.key, child:Text(s.label)),
              ],
              onChanged: items.isEmpty ? null : (value) => _change(() => _sector = value == '' ? null : value),
            );
          },
        ),
      DropdownButton<int>(
        key: const Key('live-ranking-limit'), isExpanded: true, value: _limit,
        items: [for (final n in const [5,10,20,50,100])
          DropdownMenuItem(value: n, child: Text('Top $n jugadores'))],
        onChanged: (value) { if (value != null) _change(() => _limit = value); },
      ),
      FutureBuilder<SwlPublishedAward?>(
        future: _rows,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) return const LinearProgressIndicator();
          if (snapshot.hasError) return TextButton(
            onPressed: () => _change(() {}), child: const Text('Reintentar consulta'));
          final award = snapshot.data;
          final rows = award?.rows.where((r) => r.place >= 1 && r.place <= _limit).toList() ?? const <SwlAwardPosition>[];
          return Column(children: [
            const ListTile(subtitle: Text('Acumulado de partidos oficiales')),
            if (award != null && (award.pendingPlayers > 0 || award.pendingTeamGames > 0))
              const ListTile(title: Text('Hay estadísticas pendientes de confirmar que no se incluyeron.')),
            if (rows.isEmpty) const ListTile(title: Text('Sin jugadores elegibles en este período.')),
            for (final row in rows)
              ListTile(leading: _AwardAvatar(row: row), title: Text('${row.place}. ${row.name}'),
                subtitle: Text(row.summary(widget.kind))),
          ]);
        },
      ),
    ]),
  );
}
