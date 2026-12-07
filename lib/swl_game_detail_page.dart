import 'swl_stadium_directory.dart';
import 'swl_private_fielding.dart';
import 'swl_fielding_stats.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'swl_game_box_data.dart';
import 'swl_finish_label.dart';
import 'swl_cl_evidence.dart';
import 'swl_errorless_half.dart';
import 'swl_lineup_identity.dart';
import 'swl_lineup_draft.dart';
import 'swl_official_box_score.dart';
import 'swl_substitution_rules.dart';
import 'swl_team_lookup.dart';

class SwlGameDetailPage extends StatefulWidget {
  const SwlGameDetailPage({
    super.key,
    required this.gameId,
    required this.boxScore,
    required this.teamName,
    required this.teamLogo,
    this.teamColor,
    this.spectator = false,
    this.substitute,
    this.changePitcher,
  });

  final String gameId;
  final bool boxScore;
  final bool spectator;
  final String Function(String) teamName;
  final String? Function(String) teamLogo;
  final String? Function(String)? teamColor;
  final Future<void> Function(BuildContext, String)? substitute;
  final Future<void> Function(String)? changePitcher;

  @override
  State<SwlGameDetailPage> createState() => _SwlGameDetailPageState();
}

class _SwlGameDetailPageState extends State<SwlGameDetailPage> {
  final _client = Supabase.instance.client;
  final _offsets = <String, double>{};
  final _players = <String, SwlRow>{};
  SwlRow? _game;
  List<SwlRow> _lineups = [], _events = [], _changes = [], _turns = [];
  SwlGameBoxData? _stats;
  Timer? _timer;
  RealtimeChannel? _channel;
  bool _showLandscapeScore = false;
  bool _fieldingUnavailable = false;
  int _failedReads = 0;
  bool _loading = false, _queued = false, _failed = false, _changing = false;

  @override
  void initState() {
    super.initState();
    final channel = _client.channel(
      'swl-detail-${widget.gameId}-${identityHashCode(this)}',
    );
    for (final table in ['swl_live_games', 'swl_game_lineups']) {
      channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: table == 'swl_live_games' ? 'id' : 'game_id',
          value: widget.gameId,
        ),
        callback: (_) => unawaited(_read()),
      );
    }
    _channel = channel.subscribe();
    _timer = Timer.periodic(
      const Duration(seconds: 6),
      (_) => unawaited(_read()),
    );
    unawaited(_read());
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_channel case final channel?) unawaited(_client.removeChannel(channel));
    super.dispose();
  }

  Future<List<SwlRow>> _versionedRows(
    String table,
    int version,
    String tie,
  ) async {
    const size = 250;
    final rows = <SwlRow>[];
    for (var start = 0; ; start += size) {
      final page = await _client
          .from(table)
          .select()
          .eq('game_id', widget.gameId)
          .lte('version', version)
          .order('version')
          .order(tie)
          .range(start, start + size - 1)
          .timeout(const Duration(seconds: 10));
      rows.addAll(page);
      if (page.length < size) return rows;
    }
  }

  Future<void> _read() async {
    if (_loading) {
      _queued = true;
      return;
    }
    _loading = true;
    final failuresBefore = _failedReads;
    try {
      final SwlRow game;
      final List<List<SwlRow>> rows;
      final SwlRow? publicSnapshot;
      if (widget.spectator) {
        final snapshot = await _client
            .rpc(
              'swl_v57_spectator_box_source',
              params: {'p_game_id': widget.gameId},
            )
            .timeout(const Duration(seconds: 10));
        if (snapshot is! Map || snapshot['game'] is! Map) {
          throw StateError('El Box Score no está disponible.');
        }
        publicSnapshot = Map<String, dynamic>.from(snapshot);
        game = Map<String, dynamic>.from(snapshot['game'] as Map);
        rows = [
          for (final key in ['lineups', 'events', 'changes', 'pitches'])
            swlRows(snapshot[key]),
        ];
      } else {
        publicSnapshot = null;
        game = await _client
            .from('swl_live_games')
            .select()
            .eq('id', widget.gameId)
            .single()
            .timeout(const Duration(seconds: 10));
        final version = swlStat(game['version']);
        rows = await Future.wait<List<SwlRow>>([
          _client
              .from('swl_game_lineups')
              .select()
              .eq('game_id', widget.gameId)
              .timeout(const Duration(seconds: 10)),
          _versionedRows('swl_game_events', version, 'id'),
          _versionedRows('swl_v56_pitcher_changes', version, 'team_id'),
          if (widget.boxScore)
            _versionedRows('swl_v56_pitching_events', version, 'pitcher_id')
          else
            _client
                .from('swl_game_batting_turns')
                .select()
                .eq('game_id', widget.gameId)
                .timeout(const Duration(seconds: 10)),
        ]);
      }
      var fieldingUnavailable = false;
      if (widget.boxScore) {
        rows[1] = await swlReadPrivateFielding(
          _client, widget.gameId, swlStat(game['version']), rows[1],
          onUnavailable: () => fieldingUnavailable = true,
        );
      }
      if (widget.boxScore && game['swl_cl_capture_enabled'] == true) {
        // The evidence is only used for CL. A failed read leaves the normal
        // event stream available and the next refresh retries the evidence.
        try {
          final evidence = swlRows(await _client.rpc(
            'swl_v57_cl_box_evidence',
            params: {'p_game_id': widget.gameId, 'p_version': game['version']},
          ).timeout(const Duration(seconds: 4)));
          final byVersion = {for (final row in evidence) row['version']: row};
          rows[1] = [
            for (final event in rows[1])
              if (byVersion[event['version']] case final SwlRow captured)
                {
                  ...event,
                  'event_data': {
                    if (event['event_data'] case final Map data) ...data,
                    'cl_evidence': captured,
                    if (captured['cl_errorless'] case final Map alternative)
                      'cl_errorless': alternative,
                  },
                }
              else
                event,
          ];
        } catch (_) {
          // A sidecar outage must not turn an unknown run into a certified one.
        }
      }
      final stats = widget.boxScore
          ? SwlGameBoxData(
              game,
              rows[1],
              rows[3],
              changes: rows[2],
              lineups: rows[0],
            )
          : null;
      if (publicSnapshot != null) {
        for (final player in swlRows(publicSnapshot['players'])) {
          _players[player['id'] as String] = player;
        }
      } else {
        final ids = <String>{
          for (final row in rows[0]) ...swlLineupParticipantIds(row),
          for (final row in rows[1])
            if (row['event_data'] case final Map event)
              ...[
                event['incoming_player_id'],
                event['outgoing_player_id'],
              ].whereType<String>(),
          for (final row in rows[2])
            ...[
              row['old_pitcher_id'],
              row['new_pitcher_id'],
            ].whereType<String>(),
          for (final team
              in stats?.batting.values ?? <Map<String, List<int>>>[])
            ...team.keys,
          for (final team
              in stats?.pitching.values ?? <Map<String, List<int>>>[])
            ...team.keys,
          if (stats != null)
            for (final credits in stats.fielding.values)
              for (final (id, _) in credits.keys) id,
        }.where((id) => !_players.containsKey(id)).toList();
        for (var start = 0; start < ids.length; start += 50) {
          final people = await _client
              .from('players')
              .select('id,first_name,last_name,jersey_number,universal_id')
              .inFilter('id', ids.skip(start).take(50).toList())
              .timeout(const Duration(seconds: 10));
          for (final person in people) {
            _players[person['id'] as String] = person;
          }
        }
        final latest = await _client
            .from('swl_live_games')
            .select('version')
            .eq('id', widget.gameId)
            .single()
            .timeout(const Duration(seconds: 10));
        if (latest['version'] != game['version']) {
          _queued = true;
          return;
        }
      }
      if (!mounted) return;
      _failedReads = 0;
      setState(() {
        _game = game;
        _lineups = rows[0];
        _events = rows[1];
        _changes = rows[2];
        _turns = widget.boxScore ? [] : rows[3];
        _stats = stats;
        _fieldingUnavailable = fieldingUnavailable;
        _failed = false;
      });
    } catch (_) {
      _failedReads++;
      if (mounted && !_failed && (_game == null || failuresBefore > 0)) {
        setState(() => _failed = true);
      }
    } finally {
      _loading = false;
      if (mounted && _queued) {
        _queued = false;
        unawaited(_read());
      }
    }
  }

  String _name(String id, {String? suffix}) {
    final player = _players[id];
    final name = [
      player?['first_name'],
      player?['last_name'],
    ].whereType<String>().join(' ');
    final jersey = player?['jersey_number'];
    return '${name.isEmpty ? "Pelotero" : name}'
        '${suffix == null ? "" : " · $suffix"}'
        '${jersey == null ? "" : " · #$jersey"}';
  }

  List<SwlRow> _substitutions(String team) => _events
      .where(
        (e) =>
            e['batting_team_id'] == team &&
            e['event_type'] == 'SUBSTITUTION' &&
            e['event_data'] is Map,
      )
      .map((e) => Map<String, dynamic>.from(e['event_data'] as Map))
      .toList();

  Set<String> _byId(Iterable<SwlRow> rows, String key) =>
      rows.map((r) => r[key]).whereType<String>().toSet();

  SwlRow _lineup(String team) =>
      _lineups.firstWhere((l) => l['team_id'] == team, orElse: () => {});

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(
      title,
      style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold),
    ),
  );

  Future<void> _change(Future<void> Function() action) async {
    setState(() => _changing = true);
    try {
      await action();
      await _read();
    } finally {
      if (mounted) setState(() => _changing = false);
    }
  }

  Widget _alignment(SwlRow game, String team) {
    final lineup = _lineup(team);
    final slots = swlConfirmedBattingSlots(lineup['lineup']);
    final substitutions = _substitutions(team);
    final changes = _changes.where((row) => row['team_id'] == team);
    final active = swlLineupParticipantIds(lineup);
    final entrants = {
      ..._byId(substitutions, 'incoming_player_id'),
      ..._byId(changes, 'new_pitcher_id'),
    };
    final retired = {
      ..._byId(substitutions, 'outgoing_player_id'),
      ..._byId(changes, 'old_pitcher_id'),
    }.difference(active);
    final pitcher = lineup['pitcher_id'];
    final dh = lineup['designated_hitter_id'];
    final defense = lineup['defensive_positions'];
    final defenseRows = defense is Map ? defense : const {};
    final defenders = <String, List<String>>{};
    for (final entry in defenseRows.entries) {
      if (entry.key is String && entry.value is String) {
        (defenders[entry.value as String] ??= []).add(entry.key as String);
      }
    }
    final cursor = _turns.where((row) => row['team_id'] == team).firstOrNull;
    final turn = swlResolveBattingTurn(lineup['lineup'], cursor)?.order;
    final live = game['status'] == 'IN_PROGRESS';
    final battingTeam =
        game[game['is_top'] == true ? 'away_team_id' : 'home_team_id'];
    final own = _client.auth.currentUser?.id;
    final manager =
        game[team == game['home_team_id']
            ? 'home_manager_id'
            : 'away_manager_id'];
    final canManage = live && own != null && own == manager;
    return ListView(
      key: PageStorageKey('lineup-$team'),
      padding: const EdgeInsets.all(16),
      children: [
        if (pitcher is String) Text('Pitcher actual · ${_name(pitcher)}'),
        if (dh is String) Text('DH · ${_name(dh)}'),
        _section('Orden al bate'),
        if (slots.isEmpty) const Text('Alineación pendiente'),
        for (var i = 0; i < slots.length; i++)
          ListTile(
            dense: true,
            minTileHeight: 38,
            minVerticalPadding: 0,
            visualDensity: VisualDensity.compact,
            leading: CircleAvatar(radius: 12, child: Text('${i + 1}')),
            title: Text(_name(slots[i]['player_id'] as String)),
            subtitle: Text(
              [
                if (slots[i]['player_id'] == dh)
                  'DH'
                else if (defenseRows[slots[i]['player_id']]
                    case final String role)
                  role
                else
                  'Sin posición defensiva',
                entrants.contains(slots[i]['player_id'])
                    ? 'Sustituto'
                    : 'Titular',
                if (live && turn != null)
                  if (i + 1 == turn)
                    team == battingTeam ? 'Bateador actual' : 'Próximo turno'
                  else if (i == turn % slots.length)
                    'En espera'
                  else if (i == (turn + 1) % slots.length)
                    'En el círculo siguiente',
              ].join(' · '),
            ),
          ),
        _section('Defensa'),
        for (final role in {...swlDefensivePositions, ...defenders.keys})
          if (defenders[role] case final List<String> players)
            for (final id in players)
              Text(
                '$role · ${_name(id)} · ${entrants.contains(id) ? "Sustituto" : "Titular"}',
              )
          else if (role == 'C' && lineup.isNotEmpty)
            const Text('C · Sin receptor asignado'),
        if (retired.isNotEmpty) _section('Jugadores retirados'),
        for (final id in retired) Text(_name(id)),
        if (canManage && widget.substitute != null)
          TextButton(
            onPressed: _changing
                ? null
                : () => _change(() => widget.substitute!(context, team)),
            child: const Text('Sustituir bateador'),
          ),
        if (canManage &&
            widget.changePitcher != null &&
            battingTeam != team &&
            game['balls'] == 0 &&
            game['strikes'] == 0)
          TextButton(
            onPressed: _changing
                ? null
                : () => _change(() => widget.changePitcher!(team)),
            child: const Text('Cambiar pitcher'),
          ),
      ],
    );
  }

  String _jerseyFirst(String name) {
    final split = name.lastIndexOf(' · #');
    return split < 0
        ? name
        : '${name.substring(split + 3)} · ${name.substring(0, split)}';
  }

  Widget _statRow(
    String team,
    String name,
    List<String> values, {
    required List<String> labels,
    bool header = false,
  }) {
    final hasTurn = labels.firstOrNull == 'Turno';
    final visibleLabels = hasTurn ? labels.skip(1) : labels;
    final visibleValues = hasTurn ? values.skip(1).toList() : values;
    final widths = [for (final label in visibleLabels)
      label == 'Participación' ? 104.0 : label == 'Rol' ? 80.0 : 44.0];
    final tableWidth = widths.fold(0.0, (sum, width) => sum + width);
    final style = header
        ? const TextStyle(
            color: Colors.amber,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          )
        : const TextStyle(fontSize: 12);
    return ColoredBox(
      color: header ? const Color(0xFF172334) : const Color(0xFF080D14),
      child: SizedBox(
        height: header ? 31 : 27,
        child: Row(
          children: [
            if (hasTurn)
              SizedBox(width: 44, child: Text(values.first,
                textAlign: TextAlign.center, style: style)),
            Expanded(
              flex: MediaQuery.sizeOf(context).width >= 600 ? 1 : 2,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Tooltip(
                  message: name,
                  child: Text(
                    _jerseyFirst(name),
                    style: style,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
            Expanded(
              flex: MediaQuery.sizeOf(context).width >= 600 ? 2 : 3,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final maximum =
                      (tableWidth - constraints.maxWidth)
                          .clamp(0.0, double.infinity)
                          .toDouble();
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragUpdate: maximum == 0
                        ? null
                        : (event) {
                            setState(
                              () => _offsets[team] =
                                  ((_offsets[team] ?? 0).clamp(0.0, maximum) -
                                          event.delta.dx)
                                      .clamp(0.0, maximum)
                                      .toDouble(),
                            );
                          },
                    child: ClipRect(
                      child: Stack(
                        children: [
                          Positioned(
                            left: -(_offsets[team] ?? 0)
                                .clamp(0.0, maximum)
                                .toDouble(),
                            top: 0,
                            bottom: 0,
                            child: Row(
                              children: [
                                for (final (index, value) in visibleValues.indexed)
                                  SizedBox(
                                    width: widths[index],
                                    child: Center(
                                      child: Text(value, style: style),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<SwlReportTable> _reportTables(SwlRow game, String team) {
    final stats = _stats!;
    final lineup = _lineup(team);
    final bats = stats.batting[team] ?? {};
    final throws = stats.pitching[team] ?? {};
    final substitutions = _substitutions(team);
    final batters = swlBoxBattingOrder(lineup['lineup'], substitutions, bats.keys);
    final changes = _changes.where((row) => row['team_id'] == team);
    final pitchers = {
      for (final change in changes)
        ...[
          change['old_pitcher_id'],
          change['new_pitcher_id'],
        ].whereType<String>(),
      ...throws.keys,
      if (lineup['pitcher_id'] case final String id) id,
    };
    final firstAppearance = <String, int>{...stats.runCredit.firstPitchVersion};
    for (final change in changes) {
      final version = swlStat(change['version']);
      if (change['old_pitcher_id'] case final String id) {
        firstAppearance.putIfAbsent(id, () => version - 1);
      }
      if (change['new_pitcher_id'] case final String id) {
        firstAppearance.update(
          id,
          (old) => old < version ? old : version,
          ifAbsent: () => version,
        );
      }
    }
    final firstChange = changes.where((row) => row['old_pitcher_id'] is String).toList()
      ..sort((a, b) => swlStat(a['version']).compareTo(swlStat(b['version'])));
    final starter = firstChange.firstOrNull?['old_pitcher_id'] ??
        (changes.isEmpty ? lineup['pitcher_id'] : null);
    final orderedPitchers = pitchers.toList()
      ..sort(
        (a, b) => (firstAppearance[a] ?? 0x7fffffff).compareTo(
          firstAppearance[b] ?? 0x7fffffff,
        ),
      );
    final isHome = team == game['home_team_id'];
    final runsAllowed = swlStat(game[isHome ? 'away_runs' : 'home_runs']);
    final positions = lineup['defensive_positions'];
    final fielding = stats.fielding[team];
    final defensiveTotal = fielding?.values.fold(
      const SwlFieldingLine(), (sum, line) => sum + line,
    );
    final entrants = _byId(substitutions, 'incoming_player_id');
    final departed = _byId(substitutions, 'outgoing_player_id');
    String role(String id) =>
        departed.contains(id) && !swlLineupParticipantIds(lineup).contains(id)
        ? 'Retirado'
        : entrants.contains(id)
        ? 'Sustituto'
        : 'Titular';
    return [
      (
        title: 'Bateo',
        labels: const ['Turno', ...SwlGameBoxData.battingLabels],
        rows: [
          for (final batter in batters)
            (_name(batter.playerId,
              suffix: entrants.contains(batter.playerId) ? 'Sustituto' : null), [
              batter.order?.toString() ?? '—',
              ...stats.battingReportLine(game, team, player: batter.playerId),
            ]),
          ('Total', ['—', ...stats.battingReportLine(game, team)]),
        ],
      ),
      (
        title: 'Pitcheo',
        labels: const ['Rol', ...SwlGameBoxData.pitchingLabels],
        rows: [
          for (final id in orderedPitchers)
            (
              _name(id),
              [starter == null ? '—' : id == starter ? 'Abridor' : 'Relevista',
                ...stats.pitchingLine(team, pitcher: id, runsAllowed: runsAllowed)],
            ),
          ('Total', ['—', ...stats.pitchingLine(team, runsAllowed: runsAllowed)]),
        ],
      ),
      if (fielding != null && fielding.isNotEmpty && defensiveTotal != null)
        (
          title: 'Créditos defensivos confirmados',
          labels: const ['POS', 'PO', 'A', 'E', 'DP'],
          rows: [
            for (final entry in fielding.entries)
              (_name(entry.key.$1), [
                entry.key.$2,
                SwlFieldingLine.minimumLabel(entry.value.putouts),
                SwlFieldingLine.minimumLabel(entry.value.assists),
                SwlFieldingLine.minimumLabel(entry.value.errors),
                SwlFieldingLine.minimumLabel(entry.value.doublePlays),
              ]),
            ('Total', [
              '—',
              for (final total in [
                defensiveTotal.putouts,
                defensiveTotal.assists,
                defensiveTotal.errors,
                defensiveTotal.doublePlays,
              ]) SwlFieldingLine.minimumLabel(total),
            ]),
          ],
        ),
      (
        title: 'Defensa registrada',
        labels: const ['POS', 'Participación'],
        rows: [
          if (positions is Map)
            for (final entry in positions.entries)
              (
                _name(entry.key.toString()),
                [entry.value.toString(), role(entry.key.toString())],
              ),
          for (final id in departed.difference(swlLineupParticipantIds(lineup)))
            (_name(id), ['—', 'Retirado']),
          (
            'Equipo',
            ['—', 'E: ${game[isHome ? 'home_errors' : 'away_errors'] ?? '—'}'],
          ),
        ],
      ),
    ];
  }

  SwlOfficialBoxScore _export(SwlRow game) {
    SwlRow side(String side) {
      final id = game['${side}_team_id'] as String;
      return {
        'id': id,
        'name': widget.teamName(id),
        'logo_url': widget.teamLogo(id),
        'primary_color': widget.teamColor?.call(id),
        'innings': _stats!.innings[id],
        for (final field in ['runs', 'hits', 'errors'])
          field: game['${side}_$field'],
      };
    }

    return SwlOfficialBoxScore(
      {
        'code': game['game_pin'],
        'date': game['created_at'],
        'status': game['status'],
        'finish': game['swl_finish_reason'],
        'inning': game['inning'],
        'regulation_innings': game['swl_regulation_innings'],
        'away': side('away'),
        'home': side('home'),
      },
      reports: {
        for (final id in [
          game['away_team_id'] as String,
          game['home_team_id'] as String,
        ])
          id: _reportTables(game, id),
      },
    );
  }

  Widget _box(SwlRow game, String team) {
    final stats = _stats!;
    final reports = _reportTables(game, team);
    final uid = _client.auth.currentUser?.id;
    final ownTeam = widget.spectator || uid == null
        ? null
        : uid == game['home_manager_id']
        ? game['home_team_id'] as String
        : uid == game['away_manager_id']
        ? game['away_team_id'] as String
        : null;
    Widget table(
      String title,
      List<String> labels,
      List<(String, List<String>)> rows,
    ) => SliverMainAxisGroup(
      slivers: [
        PinnedHeaderSliver(
          child: _statRow(team, '$title · Pelotero', labels, labels: labels, header: true),
        ),
        SliverList.list(
          children: [
            for (final (name, stats) in rows) _statRow(team, name, stats, labels: labels),
          ],
        ),
      ],
    );
    return CustomScrollView(
      key: PageStorageKey('box-$team'),
      slivers: [
        if (stats.incompleteRuns.contains(team) ||
            stats.incompleteRbi.contains(team) ||
            !stats.hasCompleteBattingHits(game, team))
          const SliverToBoxAdapter(
            child: Text(
              'El historial no permite atribuir todos los resultados a peloteros individuales.',
            ),
          ),
        table(reports.first.title, reports.first.labels, reports.first.rows),
        if (stats.incompletePitching.contains(team))
          const SliverToBoxAdapter(
            child: Text('Conteo parcial · hay jugadas sin pitcher acreditado.'),
          ),
        if (stats.runCredit.cleanTotal(team) == null ||
            (stats.pitching[team]?.keys ?? const <String>[]).any(
              (id) => stats.runCredit.cleanRuns(team, id) == null,
            ))
          const SliverToBoxAdapter(
            child: Text(
              'CL parcial · ≥ indica el mínimo confirmado por el historial.',
            ),
          ),
        if (_fieldingUnavailable)
          const SliverToBoxAdapter(
            child: Text('Créditos defensivos sin confirmar. Actualiza el Box Score.'),
          ),
        for (final report in reports.skip(1))
          table(report.title, report.labels, report.rows),
        if (game['status'] == 'OFFICIAL')
          SliverToBoxAdapter(
            child: SwlShareBoxScoreButton(
              gameId: widget.gameId,
              loadScore: () async => _export(game),
              ownTeam: ownTeam,
            ),
          ),
      ],
    );
  }

  Widget _score(SwlRow game, List<String> teams) {
    final innings = _stats!.innings;
    final regulation = (game['swl_regulation_innings'] as int?) ?? 6;
    final count = [
      regulation,
      ...teams.map((team) => innings[team]?.length ?? 0),
    ].reduce((a, b) => a > b ? a : b);
    String entry(String team, int i, int side) {
      final cells = innings[team] ?? const [];
      if (i >= cells.length) return '·';
      final value = cells[i];
      if (value == null) return '?';
      final activeHalf =
          game['status'] == 'IN_PROGRESS' &&
          i + 1 == game['inning'] &&
          (game['is_top'] == true ? side == 0 : side == 1);
      return activeHalf && value == 0 ? '0*' : '$value';
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        horizontalMargin: 12,
        columnSpacing: 12,
        headingRowHeight: 34,
        dataRowMinHeight: 32,
        dataRowMaxHeight: 36,
        columns: [
          const DataColumn(label: Text('Equipo')),
          for (var n = 1; n <= count; n++) DataColumn(label: Text('$n')),
          for (final label in ['C', 'H', 'E']) DataColumn(label: Text(label)),
        ],
        rows: [
          for (final (index, team) in teams.indexed)
            DataRow(
              cells: [
                DataCell(ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: Text(widget.teamName(team), maxLines: 1, overflow: TextOverflow.ellipsis),
                )),
                for (var i = 0; i < count; i++)
                  DataCell(Text(entry(team, i, index))),
                for (final field in ['runs', 'hits', 'errors'])
                  DataCell(
                    Text(
                      '${game['${index == 0 ? "away" : "home"}_$field'] ?? "—"}',
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _reviewAlternativeDestinations(SwlRow game) async {
    final uid = _client.auth.currentUser?.id;
    final visiting = uid != null && uid == game['away_manager_id'];
    if (!visiting && (uid == null || uid != game['home_manager_id'])) return;
    final undone = {
      for (final event in _events)
        if (event['event_type'] == 'UNDO_OUT' && event['event_data'] is Map)
          event['event_data']['reverts_version'],
    };
    final halves = <Object?, List<SwlRow>>{};
    final targets = <(SwlRow, Map<String, int>)>[];
    for (final event in _events) {
      if (event['is_top'] != visiting || undone.contains(event['version'])) continue;
      final history = halves.putIfAbsent(event['inning'], () => []);
      final data = event['event_data'];
      if (event['event_type'] == 'HIT' && data is Map &&
          data['batter_base'] != 4 && data['batter_id'] is String &&
          history.any((e) => e['event_data'] is Map &&
              e['event_data']['cl_evidence'] is Map)) {
        final bases = swlReplayErrorlessHalf(history).knownBases;
        if (bases != null && bases.isNotEmpty && !bases.containsKey(data['batter_id'])) {
          targets.add((event, bases));
        }
      }
      history.add(event);
    }
    final selected = await showModalBottomSheet<(SwlRow, Map<String, int>)>(
      context: context,
      builder: (sheet) => SafeArea(child: ListView(shrinkWrap: true, children: [
        const ListTile(title: Text('Destinos en la entrada reconstruida')),
        if (targets.isEmpty)
          const ListTile(title: Text('No hay batazos con bases alternativas verificables.')),
        for (final target in targets)
          ListTile(
            title: Text('Entrada ${target.$1['inning']} · jugada ${target.$1['version']}'),
            onTap: () => Navigator.pop(sheet, target),
          ),
      ])),
    );
    if (!mounted || selected == null) return;
    final (event, bases) = selected;
    final data = event['event_data'] as Map;
    final old = data['cl_errorless'] as Map?;
    final ids = [...bases.keys, data['batter_id'] as String];
    final recorded = old?['destinations'];
    final sameRunners = recorded is Map && recorded.length == ids.length &&
        ids.every(recorded.containsKey);
    final values = sameRunners
        ? Map<String, int>.from(recorded)
        : <String, int>{};
    final order = sameRunners && old?['order'] is List
        ? List<String>.from(old!['order'] as List) : [...ids];
    bool? force = sameRunners ? (old!['force_third_out'] as bool?) : null;
    final accept = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (_, update) => AlertDialog(
          title: const Text('Revisar destinos alternativos'),
          content: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Ordena los retiros y cruces tal como habrían ocurrido.'),
              for (var i = 0; i < order.length; i++)
                Row(children: [
                  Expanded(child: DropdownButtonFormField<int>(
                    key: ValueKey(order[i]),
                    initialValue: values[order[i]],
                    isExpanded: true,
                    decoration: InputDecoration(labelText: _name(order[i])),
                    items: [
                      for (final (n, label) in const [(0,'Out'),(1,'Primera'),(2,'Segunda'),(3,'Tercera'),(4,'Anota')])
                        if (n == 0 || n >= (bases[order[i]] ?? 1))
                          DropdownMenuItem(value: n, child: Text(label)),
                    ],
                    onChanged: (value) => update(() {
                      if (value != null) values[order[i]] = value;
                    }),
                  )),
                  IconButton(
                    tooltip: 'Subir en el orden',
                    icon: const Icon(Icons.arrow_upward),
                    onPressed: i == 0 ? null : () => update(() {
                      order.insert(i - 1, order.removeAt(i));
                    }),
                  ),
                ]),
              if (values.values.contains(0) && values.values.contains(4))
                DropdownButtonFormField<bool>(
                  initialValue: force,
                  decoration: const InputDecoration(labelText: 'Tercer out alternativo'),
                  items: const [
                    DropdownMenuItem(value: true, child: Text('Forzado o bateador antes de primera')),
                    DropdownMenuItem(value: false, child: Text('Jugada de tiempo')),
                  ],
                  onChanged: (value) => update(() => force = value),
                ),
            ],
          )),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancelar')),
            FilledButton(
              onPressed: ids.every(values.containsKey) ? () => Navigator.pop(dialog, true) : null,
              child: const Text('Guardar evidencia'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || accept != true) return;
    await _client.rpc('swl_v57_review_cl_destinations', params: {
      'p_game_id': widget.gameId,
      'p_game_version': game['version'],
      'p_play_version': event['version'],
      'p_expected_revision': old?['revision'] ?? 0,
      'p_destinations': values,
      'p_order': order,
      'p_force_third': force,
    }).timeout(const Duration(seconds: 10));
    if (mounted) await _read();
  }

  bool _reviewingCl = false;

  Future<void> _reviewCleanRuns(SwlRow game) async {
    if (_reviewingCl) return;
    _reviewingCl = true;
    try {
      final result = await _client.rpc(
        'swl_v57_cl_evidence',
        params: {'p_game_id': widget.gameId},
      ).timeout(const Duration(seconds: 10));
      if (!mounted) return;
      final rows = swlRows(result);
      final candidate = await showModalBottomSheet<SwlRow>(
        context: context,
        builder: (sheet) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              const ListTile(title: Text('Revisar evidencia de carreras limpias')),
              ListTile(
                title: const Text('Revisar destino en un batazo posterior'),
                onTap: () => Navigator.pop(sheet, {'later': true}),
              ),
              if (rows.isEmpty)
                const ListTile(title: Text('No hay jugadas disponibles para revisar.')),
              for (final row in rows)
                ListTile(
                  title: Text('Entrada ${row['inning']} · jugada ${row['play_version']}'),
                  subtitle: Text(row['stale'] == true
                      ? 'Revisar de nuevo tras una corrección'
                      : 'Ver avance sin el error'),
                  onTap: () => Navigator.pop(sheet, row),
                ),
            ],
          ),
        ),
      );
      if (!mounted || candidate == null) return;
      if (candidate['later'] == true) {
        await _reviewAlternativeDestinations(game);
        return;
      }
      final sources = candidate['sources'] as Map;
      final values = Map<String, String>.from(candidate['facts'] as Map);
      final accepted = await showDialog<bool>(
        context: context,
        builder: (dialog) => StatefulBuilder(
          builder: (_, update) => AlertDialog(
            title: const Text('Revisar jugada sin el error'),
            content: SingleChildScrollView(
              child: SwlClEvidenceFields(
                sources: [for (final n in [1, 2, 3]) if (sources.containsKey('$n')) n],
                values: values,
                onChanged: (key, value) => update(() {
                  if (value == null) {
                    values.remove(key);
                  } else {
                    values[key] = value;
                  }
                }),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialog, false),
                child: const Text('Cancelar')),
              FilledButton(onPressed: () => Navigator.pop(dialog, true),
                child: const Text('Guardar evidencia')),
            ],
          ),
        ),
      );
      if (!mounted || accepted != true) return;
      await _client.rpc(
        'swl_v57_review_cl_evidence',
        params: {
          'p_game_id': widget.gameId,
          'p_game_version': game['version'],
          'p_play_version': candidate['play_version'],
          'p_expected_revision': candidate['revision'],
          'p_facts': values,
        },
      ).timeout(const Duration(seconds: 10));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Evidencia guardada.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo confirmar la revisión. Actualiza antes de reintentar.')),
        );
      }
    } finally {
      _reviewingCl = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final game = _game;
    final title = widget.boxScore ? 'Box Score' : 'Alineaciones';
    if (game == null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Center(
          child: _failed
              ? TextButton(
                  onPressed: _read,
                  child: const Text('Reintentar la consulta'),
                )
              : Text('Consultando $title…'),
        ),
      );
    }
    final teams = [
      game['away_team_id'] as String,
      game['home_team_id'] as String,
    ];
    final size = MediaQuery.sizeOf(context);
    final compact =
        widget.boxScore && size.width > size.height && size.height < 500;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: const Color(0xFF080D14),
        appBar: AppBar(
          toolbarHeight: compact ? 44 : null,
          title: Text('$title · ${game['game_pin']}'),
          actions: [
            if (widget.boxScore && !widget.spectator &&
                game['swl_cl_capture_enabled'] == true &&
                (game['status'] == 'IN_PROGRESS' || game['status'] == 'FINAL'))
              IconButton(
                onPressed: () => _reviewCleanRuns(game),
                tooltip: 'Revisar evidencia de CL',
                icon: const Icon(Icons.fact_check_outlined),
              ),
            IconButton(
              onPressed: () => swlShowGameStadium(context, _client, widget.gameId),
              tooltip: 'Ubicación del estadio',
              icon: const Icon(Icons.place_outlined),
            ),
            IconButton(
              onPressed: _read,
              tooltip: 'Actualizar',
              icon: const Icon(Icons.refresh),
            ),
          ],
          bottom: TabBar(
            tabs: [
              for (final team in teams)
                Tab(
                  icon: compact
                      ? null
                      : SwlTeamBadge(url: widget.teamLogo(team)),
                  text: widget.teamName(team),
                ),
            ],
          ),
        ),
        body: Column(
          children: [
            if (_failed)
              const Text(
                'No se pudo actualizar. Se muestra la última lectura confirmada.',
              ),
            if (widget.boxScore && const {'FINAL', 'OFFICIAL'}.contains(game['status']))
              if (swlFinishLabelFromGame(game) case final String label)
                Text(label, style: const TextStyle(color: Colors.amber)),
            if (game['status'] == 'CANCELLED')
              const Text('Partido cancelado · registro para consulta'),
            if (compact)
              TextButton(
                onPressed: () =>
                    setState(() => _showLandscapeScore = !_showLandscapeScore),
                child: Text(
                  '${game['away_runs']} – ${game['home_runs']} · '
                  '${_showLandscapeScore ? "Ocultar pizarra" : "Ver pizarra por entradas"}',
                ),
              ),
            if (widget.boxScore && (!compact || _showLandscapeScore)) ...[
              _score(game, teams),
              const Text('· Sin jugar   0* En curso   ? Sin desglose'),
            ],
            Expanded(
              child: TabBarView(
                children: [
                  for (final team in teams)
                    widget.boxScore ? _box(game, team) : _alignment(game, team),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
