import 'swl_agenda_date.dart';
import 'swl_collapsible_section.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'swl_stats_performance.dart';
import 'swl_accumulated_stats.dart';
import 'swl_game_detail_page.dart';
import 'swl_private_fielding.dart';
import 'swl_fielding_capture.dart' show swlFieldingCaptureEnabled;
import 'swl_game_box_data.dart';
import 'swl_roster_repository.dart';
import 'swl_team_lookup.dart';

SwlStatsFilter swlStatsCurrentYear() {
  final year = DateTime.now().year;
  return (from: DateTime(year), until: DateTime(year + 1), teamId: null);
}

class SwlStatsProfile {
  const SwlStatsProfile(this.games, this.teams, {this.playerId, this.complete = true});
  final List<SwlOfficialStatsGame> games;
  final Map<String, SwlRow> teams;
  final String? playerId;
  final bool complete;
}

class SwlStatsRepository {
  const SwlStatsRepository(this.client);
  final SupabaseClient client;

  static final _pending = Expando<Map<Object, Future<SwlStatsProfile>>>();

  Future<SwlStatsProfile> load({String? teamId, String? publicPlayerId, SwlStatsFilter? filter,
      bool requirePublicListing = false}) {
    final key = (client.auth.currentSession?.accessToken, teamId, publicPlayerId, filter, requirePublicListing);
    final pending = _pending[client] ??= {};
    return pending.putIfAbsent(key, () => _load(teamId: teamId,
      publicPlayerId: publicPlayerId, filter: filter, requirePublicListing: requirePublicListing,
    ).whenComplete(() { pending.remove(key); }));
  }

  Future<SwlStatsProfile> _load({String? teamId, String? publicPlayerId, SwlStatsFilter? filter,
      required bool requirePublicListing}) async {
    if (teamId != null && publicPlayerId != null) {
      throw ArgumentError('Selecciona equipo o pelotero, no ambos.');
    }
    final matches = <SwlOfficialStatsGame>[];
    final teams = <String, SwlRow>{};
    String? playerId, beforeId;
    String? beforeDate;
    for (;;) {
      final dynamic data;
      try {
        final rpc = publicPlayerId == null
            ? 'swl_v58_stats_page'
            : requirePublicListing ? 'swl_v59_public_player_stats_page' : 'swl_v58_public_player_stats_page';
        data = await client.rpc(rpc, params: {
          if (publicPlayerId == null) 'p_team_id': teamId,
          if (publicPlayerId != null) 'p_player_id': publicPlayerId,
          'p_before_date': beforeDate,
          'p_before_id': beforeId,
          'p_from': filter?.from?.toUtc().toIso8601String(),
          'p_until': filter?.until?.toUtc().toIso8601String(),
          'p_represented_team_id': filter?.teamId,
        }).timeout(const Duration(seconds: 20));
      } on PostgrestException catch (error) {
        if (teamId != null && matches.isEmpty &&
            (error.code == 'PGRST202' || error.code == '42883')) {
          return _existingTeamHistory(teamId);
        }
        rethrow;
      }
      final page = Map<String, dynamic>.from(data as Map);
      playerId = page['player_id'] as String?;
      if (publicPlayerId != null && playerId != publicPlayerId) {
        throw StateError('La identidad deportiva devuelta no coincide.');
      }
      for (final row in (page['teams'] as List).cast<Map>()) {
        teams[row['id'] as String] = SwlRow.from(row);
      }
      final games = (page['games'] as List).cast<Map>();
      for (var offset = 0; offset < games.length; offset += 4) {
        matches.addAll(await Future.wait([
          for (final row in games.skip(offset).take(4))
            _officialGame(SwlRow.from(row), privateTeam: publicPlayerId == null),
        ]));
      }
      final next = page['next'];
      if (next is! Map) {
        final ids = {...teams.keys, ...matches.expand((game) => game.teams)}.toList();
        try {
          for (var offset = 0; offset < ids.length; offset += 60) {
            final rows = await swlQueryTeams((columns) async => await client.from('teams')
                .select(columns).inFilter('id', ids.skip(offset).take(60).toList())
                .timeout(const Duration(seconds: 10)));
            for (final row in rows) {
              final id = row['id'] as String;
              teams[id] = {...?teams[id], ...row};
            }
          }
        } catch (_) {
          // Los datos visuales no deben impedir consultar estadísticas oficiales.
        }
        return SwlStatsProfile(matches, teams, playerId: playerId);
      }
      final nextDate = next['date'] as String;
      final nextId = next['id'] as String;
      if (nextDate == beforeDate && nextId == beforeId) {
        throw StateError('No avanzó el historial oficial.');
      }
      beforeDate = nextDate;
      beforeId = nextId;
    }
  }

  Future<SwlOfficialStatsGame> _officialGame(SwlRow row, {required bool privateTeam}) async {
    final game = SwlOfficialStatsGame.fromJson(row);
    if (!privateTeam || !swlFieldingCaptureEnabled || client.auth.currentUser == null ||
        game.events.isEmpty || game.events.any((row) =>
          row['event_data'] is Map && row['event_data']['fielding_credits'] is List)) return game;
    final versions = game.events.map((row) => row['version']).whereType<int>();
    final version = game.game['version'] is int ? game.game['version'] as int
        : versions.fold<int>(0, (latest, current) => current > latest ? current : latest);
    if (version <= 0) return game;
    var unavailable = false;
    final events = await swlReadPrivateFielding(client, game.id, version, game.events,
      onUnavailable: () => unavailable = true);
    if (unavailable) return game;
    return SwlOfficialStatsGame.fromJson({...row, 'events': events});
  }

  Future<SwlStatsProfile> _existingTeamHistory(String id) async {
    final matches = <SwlOfficialStatsGame>[];
    const limit = 50;
    for (var offset = 0;; offset += limit) {
      final rows = await client.from('swl_live_games')
          .select('id,game_pin,status,created_at,home_team_id,away_team_id,home_runs,away_runs,home_errors,away_errors')
          .or('home_team_id.eq.$id,away_team_id.eq.$id')
          .eq('status', 'OFFICIAL')
          .order('created_at', ascending: false).order('id', ascending: false)
          .range(offset, offset + limit - 1)
          .timeout(const Duration(seconds: 12));
      for (final row in rows) {
        matches.add(SwlOfficialStatsGame.fromJson({'game': row}));
      }
      if (rows.length < limit) break;
    }
    final ids = matches.expand((game) => game.teams).toSet().toList();
    final teams = <String, SwlRow>{};
    for (var offset = 0; offset < ids.length; offset += limit) {
      final rows = await client.from('teams').select('id,name')
          .inFilter('id', ids.skip(offset).take(limit).toList())
          .timeout(const Duration(seconds: 12));
      for (final row in rows) {
        teams[row['id'] as String] = row;
      }
    }
    return SwlStatsProfile(matches, teams, complete: false);
  }
}

class SwlTeamStatsScreen extends StatefulWidget {
  const SwlTeamStatsScreen({super.key, required this.team, this.publicView = false});
  final SwlRow team;
  final bool publicView;

  @override
  State<SwlTeamStatsScreen> createState() => _SwlTeamStatsScreenState();
}

class _SwlTeamStatsScreenState extends State<SwlTeamStatsScreen> {
  late final _client = Supabase.instance.client;
  late final _roster = SwlRosterRepository(_client).activePlayers(widget.team['id'] as String)
      .timeout(const Duration(seconds: 12));
  late final _history = SwlStatsRepository(_client).load(
    teamId: widget.team['id'] as String, filter: swlStatsCurrentYear(),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Perfil del equipo')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ListTile(
          leading: SwlTeamBadge(url: swlTeamLogo(widget.team), size: 48),
          title: Text(widget.team['name']?.toString() ?? 'Equipo'),
          subtitle: Text([widget.team['team_code'], widget.team['province']].whereType<String>().join(' · ')),
        ),
        FutureBuilder<SwlStatsProfile>(
          future: _history,
          builder: (_, snapshot) {
            if (snapshot.hasError) return const ListTile(title: Text('No se pudo consultar el historial oficial.'));
            if (!snapshot.hasData) return const ListTile(subtitle: Text('Consultando historial oficial…'));
            return SwlAccumulatedPanel(profile: snapshot.data!, teamId: widget.team['id'] as String,
              loadFilter: snapshot.data!.complete ? (filter) =>
                SwlStatsRepository(_client).load(teamId: widget.team['id'] as String, filter: filter)
                : null,
            );
          },
        ),
        if (!widget.publicView)
          SwlCollapsibleSection(title: 'Roster activo', children: [
        FutureBuilder<List<SwlRosterPlayer>>(
          future: _roster,
          builder: (_, snapshot) {
            if (snapshot.hasError) return const ListTile(title: Text('Roster no disponible para esta cuenta.'));
            if (!snapshot.hasData) return const ListTile(subtitle: Text('Consultando roster…'));
            if (snapshot.data!.isEmpty) return const ListTile(title: Text('Sin jugadores visibles en el roster.'));
            return Column(children: [
              for (final player in snapshot.data!)
                ListTile(
                  title: Text(player.name),
                  subtitle: Text('#${player.number} · ${player.universalId} · ${player.positionLabel} · ${player.isRefuerzo ? 'Refuerzo' : 'Principal'}'),
                ),
            ]);
          },
        ),
        ]),
      ],
    ),
  );
}

class SwlAccumulatedPanel extends StatefulWidget {
  const SwlAccumulatedPanel({super.key, required this.profile, this.teamId, this.now, this.loadFilter});
  final SwlStatsProfile profile;
  final String? teamId;
  final DateTime? now;
  final Future<SwlStatsProfile> Function(SwlStatsFilter)? loadFilter;

  @override
  State<SwlAccumulatedPanel> createState() => _SwlAccumulatedPanelState();
}

class _SwlAccumulatedPanelState extends State<SwlAccumulatedPanel> {
  late var _period = widget.loadFilter == null ? 'all' : 'year';
  final _knownTeams = <String, SwlRow>{};
  String? _team;
  SwlStatsProfile? _displayed;
  SwlStatsFilter? _displayedFilter, _lastFilter;
  bool _filterFailed = false;
  int _request = 0;
  SwlStatsFilter _filter(DateTime now) {
    final monday = DateTime(now.year, now.month, now.day - now.weekday + 1);
    return switch (_period) {
      'week' => (from: monday, until: DateTime(monday.year,monday.month,monday.day + 7), teamId: _team),
      'month' => (from: DateTime(now.year,now.month), until: DateTime(now.year,now.month+1), teamId: _team),
      'year' => (from: DateTime(now.year), until: DateTime(now.year+1), teamId: _team),
      _ => (from: null, until: null, teamId: _team),
    };
  }

  void _change(VoidCallback change) {
    setState(() {
      if (widget.loadFilter != null) {
        _displayedFilter ??= _filter(_reference ?? widget.now ?? DateTime.now());
      }
      change();
    });
    _readFilter();
  }

  Future<void> _readFilter() async {
    final load = widget.loadFilter;
    if (load == null) return;
    final filter = _filter(_reference ?? widget.now ?? DateTime.now());
    if (filter == _lastFilter && !_filterFailed) return;
    final request = ++_request;
    setState(() {
      _lastFilter = filter;
      _filterFailed = false;
    });
    try {
      final data = await load(filter);
      if (!mounted || request != _request) return;
      setState(() {
        _displayed = data;
        _displayedFilter = filter;
        _rememberRepresentedTeams(data);
      });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() => _filterFailed = true);
    }
  }

  void _rememberRepresentedTeams(SwlStatsProfile data) {
    if (data.playerId case final String id) {
      for (final game in data.games) {
        for (final team in game.playerTeams(id)) {
          _knownTeams[team] = data.teams[team] ?? {};
        }
      }
    }
  }
  DateTime? _reference;

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final now = _reference ?? widget.now ?? DateTime.now();
    final filter = _filter(now);
    _rememberRepresentedTeams(profile);
    final represented = _knownTeams.keys;
    String teamName(String id) => _knownTeams[id]?['name']?.toString() ?? 'Equipo';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ListTile(title: Text('Estadísticas oficiales acumuladas')),
        DropdownButton<String>(
          value: _period, isExpanded: true,
          items: const [
            DropdownMenuItem(value: 'all', child: Text('Histórico general')),
            DropdownMenuItem(value: 'year', child: Text('Año')),
            DropdownMenuItem(value: 'month', child: Text('Mes')),
            DropdownMenuItem(value: 'week', child: Text('Semana')),
          ],
          onChanged: (value) { if (value != null) _change(() => _period = value); },
        ),
        if (_period != 'all')
          OutlinedButton.icon(
            icon: const Icon(Icons.calendar_today_outlined),
            label: Text(DateFormat('dd/MM/yyyy').format(now)),
            onPressed: () async {
              final selected = await showDatePicker(context: context,
                initialDate: now, firstDate: DateTime(2000), lastDate: DateTime(2100));
              if (mounted && selected != null) _change(() => _reference = selected);
            },
          ),
        if (widget.teamId == null && represented.isNotEmpty)
          DropdownButton<String>(
            value: represented.contains(_team) ? _team : '', isExpanded: true,
            items: [
              const DropdownMenuItem(value: '', child: Text('Todos los equipos representados')),
              for (final id in represented) DropdownMenuItem(value: id, child: Text(teamName(id))),
            ],
            onChanged: (value) => _change(() => _team = value == '' ? null : value),
          ),
        if (_filterFailed)
          ListTile(
            title: const Text('No se pudo consultar este filtro. Se conserva la vista anterior.'),
            trailing: TextButton(onPressed: _readFilter, child: const Text('Reintentar')),
          ),
        _summary(context, _displayed ?? profile, _displayedFilter ?? filter),
      ],
    );
  }

  Widget _summary(BuildContext context, SwlStatsProfile profile, SwlStatsFilter filter) {
    final stats = SwlAccumulatedStats(profile.games, playerId: profile.playerId,
      teamId: widget.teamId, filter: filter);
    String teamName(String id) => profile.teams[id]?['name']?.toString() ?? 'Equipo';
    return Column(children: [
        if (stats.ambiguousParticipation)
          const ListTile(title: Text('Hay partidos con representación ambigua. Las estadísticas afectadas quedan indeterminadas.')),
        if (widget.teamId != null)
          SwlCollapsibleSection(title: 'Resultados oficiales', children: [
            ListTile(subtitle: Text('${stats.wins} V · ${stats.losses} D · ${stats.ties} E · ${stats.winRate} de victorias')),
          ]),
        if (profile.complete) ...[
          SwlCollapsibleSection(title: 'Bateo', children: [
            ListTile(subtitle: Text(stats.battingLabel)),
          ]),
          SwlCollapsibleSection(title: 'Pitcheo', children: [
            ListTile(subtitle: Text(stats.pitchingLabel)),
          ]),
          SwlStatsPerformance(stats: stats, playerId: profile.playerId, pitching: false),
          SwlStatsPerformance(stats: stats, playerId: profile.playerId, pitching: true),
        ] else
          const ListTile(title: Text('El detalle acumulado requiere habilitación en el servidor.')),
        SwlCollapsibleSection(title: 'Defensa', children: [
          ListTile(subtitle: Text(widget.teamId == null
            ? '${stats.fieldingAppearances} partidos con posición registrada'
            : '${stats.teamErrors} errores oficiales del equipo')),
          ListTile(title: const Text('Créditos individuales disponibles'),
            subtitle: Text(stats.fieldingCreditLabel)),
          ListTile(title: const Text('Porcentaje defensivo'),
            subtitle: Text(stats.fieldingPercentageLabel)),
          ListTile(subtitle: Text('${stats.fieldingGamesWithCredits} de '
            '${stats.history.length} partidos con créditos disponibles')),
          if (widget.teamId != null && stats.gamesWithUnreconciledFielding > 0)
            ListTile(subtitle: Text('${stats.gamesWithUnreconciledFielding} partidos '
              'con outs o errores sin conciliar')),
          const ListTile(subtitle: Text('≥ Mínimo confirmado. — Sin dato confirmado.')),
        ]),
        SwlCollapsibleSection(title: 'Historial de partidos oficiales', children: [
        if (stats.history.isEmpty) const ListTile(subtitle: Text('Sin partidos oficiales para este filtro.')),
        for (final (game, representedTeam) in stats.history)
          ListTile(
            title: Text(game.code),
            subtitle: Text([
              '${teamName(game.teams.first)} ${game.game['away_runs'] ?? '—'} – ${game.game['home_runs'] ?? '—'} ${teamName(game.teams.last)}',
              if (profile.playerId != null) 'Representó a ${teamName(representedTeam)}',
              if (game.date case final DateTime date) swlVenueDate(date, withTime: false),
            ].join('\n')),
            onTap: () => _openHistoryGame(context, game, profile, boxScore: false),
            trailing: IconButton(
              tooltip: 'Ver Box Score',
              icon: const Icon(Icons.table_chart_outlined),
              onPressed: () => _openHistoryGame(context, game, profile, boxScore: true),
            ),
          ),
        ]),
    ]);
  }

  void _openHistoryGame(BuildContext context, SwlOfficialStatsGame game,
      SwlStatsProfile profile, {required bool boxScore}) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SwlGameDetailPage(
      gameId: game.id,
      boxScore: boxScore,
      spectator: true,
      teamName: (id) => profile.teams[id]?['name']?.toString() ?? 'Equipo',
      teamLogo: (id) => swlTeamLogo(profile.teams[id]),
    )));
  }

}
