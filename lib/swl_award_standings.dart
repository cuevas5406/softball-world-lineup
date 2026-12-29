import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'swl_agenda_date.dart';
import 'swl_sports_photo.dart';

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
        revision = data['revision'] as int,
        rows = (data['positions'] as List).map((row) => SwlAwardPosition._(row as Map)).toList();

  final bool official;
  final int revision;
  final List<SwlAwardPosition> rows;

  Iterable<SwlAwardPosition> get nationalTop =>
      rows.where((row) => row.place >= 1 && row.place <= swlNationalTopLimit);

  String get revisionLabel => '${official ? 'Oficial' : 'Provisional'} · Revisión $revision';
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
  final data = await Supabase.instance.client.rpc('swl_v59_national_top_100', params: {
    'p_start': SwlAwardPeriod.year.start(day),
    'p_award': kind.value,
  }).timeout(const Duration(seconds: 12));
  return _awardWithSportsPhotos(data);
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

Future<List<String>> _readMunicipalities(String province) async {
  final data = await Supabase.instance.client.rpc('swl_v59_team_municipalities',
    params: {'p_province': province}).timeout(const Duration(seconds: 12));
  return [for (final row in data as List) row['municipality'] as String];
}

class SwlAwardsHome extends StatefulWidget {
  const SwlAwardsHome({
    super.key, this.load = swlReadAwardStandings, this.loadMunicipalities = _readMunicipalities,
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

/// A national year ranking is a published result, never calculated by the
/// client from a name, an incomplete history or another territorial scope.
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
      if (award == null) return null;
      final matches = award.nationalTop
          .where((row) => row.playerId == playerId).toList();
      // Duplicate/missing IDs are ambiguous; display nothing, not a guess.
      if (matches.length != 1) return null;
      return (kind, award, matches.single);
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
