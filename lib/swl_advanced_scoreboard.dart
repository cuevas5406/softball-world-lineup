import 'package:flutter/foundation.dart' show listEquals;
import 'swl_lineup_draft.dart' show swlDefensivePositions;
import 'swl_collapsible_section.dart';
import 'swl_game_box_data.dart' show SwlGameBoxData;
import 'swl_fan_source.dart';
import 'swl_private_fielding.dart';
import 'swl_fielding_capture.dart';
import 'swl_fielding_stats.dart';
import 'swl_ad_banner.dart';
import 'swl_quick_player_card.dart';
import 'swl_stats_profiles.dart';
import 'swl_finish_label.dart';
import 'swl_cl_evidence.dart';
import 'swl_secondary_actions.dart';
import 'swl_double_play.dart';
import 'swl_game_detail_page.dart';
import 'swl_official_box_score.dart' show swlRows;
import 'swl_history_events.dart';
import 'swl_appeal_form.dart';
import 'swl_compound_play.dart';
import 'swl_mixed_batted_play.dart';
import 'swl_dropped_strike_play.dart';
import 'swl_compound_form.dart';
import 'swl_roster_repository.dart';
import 'swl_special_play.dart';
import 'swl_game_finish.dart';
import 'swl_lineup_identity.dart';
import 'swl_pitching_stats.dart';
import 'swl_team_lookup.dart';
import 'swl_live_scoreboard_snapshot.dart';
import 'dart:math';
import 'dart:async';
import 'dart:developer' as developer;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/material.dart';

// Modelo de Bateador con su historial turno por turno del juego
class SwlScorePlayer {
  final String name;
  final String number;
  // UUID persistente del pelotero. null indica entrada local sin identidad verificada.
  final String? playerId;
  final String battingRole; // REGULAR, DH o AH
  final String defensivePosition; // P, C, 1B, 2B, 3B, SS, LF, CF, RF o SIN
  int ab;   // Turnos oficiales
  int hits; // Hits
  int bb;   // Boletos
  int rbi;  // Carreras empujadas
  int sacrifices;
  List<String> gameLog; // Turno por turno del día

  SwlScorePlayer({
    required this.name,
    required this.number,
    this.playerId,
    this.battingRole = 'REGULAR',
    this.defensivePosition = 'SIN',
    this.ab = 0,
    this.hits = 0,
    this.bb = 0,
    this.rbi = 0,
    this.sacrifices = 0,
    List<String>? gameLog,
  }) : gameLog = gameLog ?? [];

  // Cálculo del Promedio de Bateo (AVG)
  String get battingAverage {
    if (ab == 0) return ".---";
    final double avg = hits / ab;
    if (avg >= 1.0) return "1.000";
    return avg.toStringAsFixed(3).replaceFirst("0.", ".");
  }

  SwlScorePlayer copy() => SwlScorePlayer(
        name: name,
        number: number,
        playerId: playerId,
        battingRole: battingRole,
        defensivePosition: defensivePosition,
        ab: ab,
        hits: hits,
        bb: bb,
        rbi: rbi,
        sacrifices: sacrifices,
        gameLog: List.from(gameLog),
      );
}

// Modelo del SwlScorePitcher (Lanzador)
class SwlScorePitcher {
  final String name;
  final String number;
  final String teamName;
  final String? playerId;
  final String? pitchLine;
  int outsRecorded; // Se guarda en outs y se muestra como IP (ej. 4 outs = 1.1 IP)
  int strikeouts;   // Ponches (K)
  int walks;        // Bases por bolas (BB)
  int hitsAllowed;  // Hits permitidos
  int runsAllowed;  // Carreras permitidas

  SwlScorePitcher({
    required this.name,
    required this.number,
    required this.teamName,
    this.playerId,
    this.pitchLine,
    this.outsRecorded = 0,
    this.strikeouts = 0,
    this.walks = 0,
    this.hitsAllowed = 0,
    this.runsAllowed = 0,
  });

  // Entradas lanzadas en formato oficial (ej. 5 outs = 1.2 IP)
  String get ip {
    final int fullInnings = outsRecorded ~/ 3;
    final int remainderOuts = outsRecorded % 3;
    return "$fullInnings.$remainderOuts";
  }

  SwlScorePitcher copy() => SwlScorePitcher(
        name: name,
        number: number,
        teamName: teamName,
        playerId: playerId,
        pitchLine: pitchLine,
        outsRecorded: outsRecorded,
        strikeouts: strikeouts,
        walks: walks,
        hitsAllowed: hitsAllowed,
        runsAllowed: runsAllowed,
      );
}

class SwlScorePlayRecord {
  final int inning;
  final bool isTopInning;
  final String description;
  final String notation;
  final String batterName;
  final Set<String> playerIds;
  final String? batterId;
  final bool completedPlateAppearance;
  final bool hasRecordedHalf;

  SwlScorePlayRecord({
    required this.inning,
    required this.isTopInning,
    required this.description,
    required this.notation,
    required this.batterName,
    this.playerIds = const {},
    this.batterId,
    this.completedPlateAppearance = false,
    this.hasRecordedHalf = true,
  });
}

class SwlScoreGameSnapshot {
  final int balls;
  final int strikes;
  final int outs;
  final int inning;
  final bool isTopInning;
  final bool on1B;
  final bool on2B;
  final bool on3B;
  final List<int?> visitorInningRuns;
  final List<int?> homeInningRuns;
  final int visitorHits;
  final int homeHits;
  final int visitorErrors;
  final int homeErrors;
  final int visitorLineupIndex;
  final int homeLineupIndex;
  final List<SwlScorePlayer> visitorLineup;
  final List<SwlScorePlayer> homeLineup;
  final SwlScorePitcher visitorPitcher;
  final SwlScorePitcher homePitcher;
  final List<SwlScorePlayRecord> plays;

  SwlScoreGameSnapshot({
    required this.balls,
    required this.strikes,
    required this.outs,
    required this.inning,
    required this.isTopInning,
    required this.on1B,
    required this.on2B,
    required this.on3B,
    required this.visitorInningRuns,
    required this.homeInningRuns,
    required this.visitorHits,
    required this.homeHits,
    required this.visitorErrors,
    required this.homeErrors,
    required this.visitorLineupIndex,
    required this.homeLineupIndex,
    required this.visitorLineup,
    required this.homeLineup,
    required this.visitorPitcher,
    required this.homePitcher,
    required this.plays,
  });
}

class SwlSpectatorView {
  const SwlSpectatorView({
    required this.publicGame,
    required this.detailed,
    required this.isFavorite,
    required this.toggleFavorite,
  });

  final Map<String, dynamic> publicGame;
  final bool detailed;
  final bool Function(String) isFavorite;
  final Future<void> Function(String, String)? toggleFavorite;
}

class SwlAdvancedScoreboard extends StatefulWidget {
  const SwlAdvancedScoreboard({super.key, required this.gamePin, required this.homeTeam, required this.awayTeam, this.liveSnapshot, this.readOfficialSnapshot, this.hasPendingScoring, this.onLiveAction, this.onLiveDetails, this.onLiveLineups, this.onLiveSubstitute, this.onLivePitcher, this.onLiveSwapFielders, this.onLiveRefresh, this.onMatchDecision, this.homeLogo, this.awayLogo, this.spectator}) : assert(spectator == null || liveSnapshot != null);
  final SwlSpectatorView? spectator;
  final String? homeLogo;
  final String? awayLogo;
  final VoidCallback? onLiveDetails;
  final VoidCallback? onLiveLineups;
  final VoidCallback? onLiveSubstitute;
  final VoidCallback? onLivePitcher;
  final VoidCallback? onLiveSwapFielders;
  final Future<void> Function()? onLiveRefresh;
  final SwlLiveScoreboardSnapshot? liveSnapshot;
  final SwlLiveScoreboardSnapshot? Function()? readOfficialSnapshot;
  final bool Function()? hasPendingScoring;
  final Future<void> Function(int version, String action)? onMatchDecision;
  final Future<void> Function(int version, String action, Map<String, dynamic>? hitParams)? onLiveAction;
  final String gamePin;
  final String homeTeam;
  final String awayTeam;

  @override
  State<SwlAdvancedScoreboard> createState() => _ScoreboardScreenState();
}

class _ScoreboardScreenState extends State<SwlAdvancedScoreboard> {
  late String visitorName;
  Timer? _liveRefreshTimer;
  SwlLiveScoreboardSnapshot? _currentLiveSnapshot;
  bool _refreshInFlight = false;
  bool _scoreQueued = false;
  bool _forceQueuedLineups = false;
  Completer<void>? _scoreIdleCompleter;
  bool _liveActionInFlight = false;
  bool _lineupsLoading = false;
  bool _lineupsQueued = false;
  Completer<void>? _lineupsIdleCompleter;
  bool _pitchingConfirmed = false;
  bool _awayBatterConfirmed = false;
  bool _homeBatterConfirmed = false;
  int _lastLineupRefreshVersion = -1;
  int _livePollCount = 0;
  String? _lineupLoadError;
  List<SwlActiveFielder> _activeFielders = const [];
  Map<String, Map<String, int>> _spectatorBatting = {};
  Map<String, SwlPitchingTotals> _spectatorPitching = {};
  Map<String, String> _spectatorNames = {};
  int _spectatorSection = 0;
  var _spectatorGroups = PageStorageBucket();
  bool _spectatorHome = false;

  Map<String, dynamic>? get _fanSource {
    final source = widget.spectator?.publicGame['source'];
    return source is Map<String, dynamic> ? source : null;
  }

  Future<void> _loadLiveLineups() async {
    final live = _currentLiveSnapshot;
    if (!mounted || live == null || live.gameId.isEmpty) return;
    if (_lineupsLoading) {
      _lineupsQueued = true;
      await _lineupsIdleCompleter?.future;
      return;
    }
    _lineupsIdleCompleter ??= Completer<void>();
    _lineupsLoading = true;
    try {
      final client = Supabase.instance.client;
      final source = _fanSource;
      final pitchingRead = source == null
          ? swlLoadPitching(client, live.gameId, live.version,
              droppedStrikeVersions: _readLiveEvents(live).then(swlDroppedStrikeVersions))
              .then<Map<String, SwlPitchingTotals>?>((value) => value,
                onError: (Object _) => null)
          : Future<Map<String, SwlPitchingTotals>?>.value({
              for (final id in swlRows(source['pitches']).map((row) => row['pitcher_id']).whereType<String>().toSet())
                id: SwlPitchingTotals(),
            }).then((totals) {
              final dropped = swlDroppedStrikeVersions(swlRows(source['events']));
              for (final row in swlRows(source['pitches'])) {
                totals![row['pitcher_id']]?.add(row,
                  droppedStrike: dropped.contains(swlHistoryVersion(row['version'])));
              }
              return totals;
            });
      final sources = source == null ? await Future.wait([
        client.from('swl_game_lineups').select().eq('game_id', live.gameId)
          .timeout(const Duration(seconds: 12)),
        client.from('swl_game_batting_turns').select('team_id,next_order')
          .eq('game_id', live.gameId).timeout(const Duration(seconds: 12)),
        _readLiveEvents(live),
      ]) : [swlRows(source['lineups']), swlRows(source['turns']), swlRows(source['events'])];
      final rawLineups = sources[0];
      final rawTurns = sources[1];
      final rawEvents = sources[2];
      // Las correcciones UNDO_OUT no deben mantener el turno original
      // en las estadísticas preliminares de la alineación.
      final revertedVersions = <String>{
        for (final event in rawEvents)
          if (event['event_type']?.toString().toUpperCase() == 'UNDO_OUT')
            if (event['event_data'] case final Map data)
              if (data['reverts_version'] != null)
                data['reverts_version'].toString(),
      };
      final batterStats = <String, Map<String, int>>{};
      if (source == null) for (final event in rawEvents) {
        if (revertedVersions.contains(event['version']?.toString())) continue;
        final data = event['event_data'];
        if (data is! Map || data['batter_id'] == null) continue;
        final playerId = data['batter_id'].toString();
        final action = event['event_type']?.toString().toUpperCase();
        // Las impulsadas solo pertenecen a resultados de turno confirmados.
        // Nunca contar RBI de RUNNER_MOVE, RUN, UNDO_OUT o eventos auxiliares.
        const completedActions = {'HIT', 'OUT', 'DOUBLE_PLAY', 'ERROR', 'SACRIFICE_FLY', 'COMPOUND_OUT'};
        final completedPlateAppearance = completedActions.contains(action) ||
            ((action == 'BALL' || action == 'STRIKE') &&
                data['plate_appearance_completed'] == true);
        if (widget.spectator != null && !completedPlateAppearance) continue;
        final totals = batterStats.putIfAbsent(playerId,
            () => {'ab': 0, 'hits': 0, 'bb': 0, 'rbi': 0, 'sf': 0});
        final rbi = data['rbi'] ?? data['rbis'];
        if (completedPlateAppearance && rbi is int && rbi >= 0 && rbi <= 4) {
          totals['rbi'] = totals['rbi']! + rbi;
        }
        if (action == 'HIT' || (action == 'COMPOUND_OUT' && swlMixedHitBases(data) > 0)) {
          totals['ab'] = totals['ab']! + 1;
          totals['hits'] = totals['hits']! + 1;
        } else if (action == 'SACRIFICE_FLY' || (action == 'COMPOUND_OUT' && swlCompoundSacrifice(data))) {
          totals['sf'] = totals['sf']! + 1;
        } else if (action == 'OUT' || action == 'DOUBLE_PLAY' || action == 'ERROR' ||
            (action == 'COMPOUND_OUT' && swlCompoundAtBat(data)) ||
            (action == 'STRIKE' && data['plate_appearance_completed'] == true)) {
          totals['ab'] = totals['ab']! + 1;
        } else if (action == 'BALL' &&
            data['plate_appearance_completed'] == true) {
          totals['bb'] = totals['bb']! + 1;
        }
      }
      if (source != null) {
        final box = SwlGameBoxData(
          Map<String, dynamic>.from(source['game'] as Map),
          rawEvents, swlRows(source['pitches']),
          changes: swlRows(source['changes']), lineups: rawLineups,
        );
        for (final team in box.batting.values) {
          for (final entry in team.entries) {
            final values = entry.value;
            batterStats[entry.key] = {
              'ab': values[1], 'hits': values[3], 'rbi': values[7],
              'bb': values[8], 'sf': values[10],
            };
          }
        }
      }
      final ids = <String>{
        for (final row in rawLineups)
          if (row['pitcher_id'] != null) row['pitcher_id'].toString(),
      };
      for (final row in rawLineups) {
        final defense = row['defensive_positions'];
        if (defense is Map) ids.addAll(defense.keys.whereType<String>());
        final slots = row['lineup'];
        if (slots is List) {
          for (final slot in slots) {
            if (slot is Map && slot['player_id'] != null) {
              ids.add(slot['player_id'].toString());
            }
          }
        }
      }
      final players = source == null ? <String, Map<String, dynamic>>{} : swlFanGamePlayers(source);
      if (source == null && ids.isNotEmpty) {
        final rows = await client.from('players')
            .select('id,first_name,last_name,jersey_number')
            .inFilter('id', ids.toList()).timeout(const Duration(seconds: 12));
        for (final player in rows) {
          players[player['id'].toString()] = Map<String, dynamic>.from(player);
        }
      }
      List<SwlScorePlayer>? parseLineup(String teamId) {
        for (final row in rawLineups) {
          if (row['team_id']?.toString() != teamId) continue;
          final slots = swlConfirmedBattingSlots(row['lineup']);
          if (slots.isEmpty) return null;
          final result = <SwlScorePlayer>[];
          for (final slot in slots) {
            final id = slot['player_id']?.toString();
            final player = players[id];
            final name = player == null ? 'Pelotero no disponible' :
                '${player['first_name'] ?? ''} ${player['last_name'] ?? ''}'.trim();
            result.add(SwlScorePlayer(
              name: source != null ? swlFanPlayerName(player, 'Pelotero con ficha reservada')
                  : name.isEmpty ? 'Pelotero no disponible' : name,
              number: player?['jersey_number']?.toString() ?? '-',
              playerId: id,
              defensivePosition: widget.spectator == null ? 'SIN' :
                  (row['designated_hitter_id']?.toString() == id || slot['batting_role'] == 'DH') ? 'DH' :
                  (row['defensive_positions'] is Map
                      ? (row['defensive_positions'] as Map)[id]?.toString() : null) ??
                  (row['designated_hitter_id']?.toString() == id ? 'DH' : 'SIN'),
              ab: batterStats[id]?['ab'] ?? 0,
              hits: batterStats[id]?['hits'] ?? 0,
              bb: batterStats[id]?['bb'] ?? 0,
              rbi: batterStats[id]?['rbi'] ?? 0,
              sacrifices: batterStats[id]?['sf'] ?? 0,
            ));
          }
          return result.isEmpty ? null : result;
        }
        return null;
      }
      int nextIndex(String teamId, int length) {
        for (final row in rawTurns) {
          if (row['team_id']?.toString() == teamId) {
            final order = widget.spectator != null
                ? (row['next_order'] as num?)?.toInt() ?? 1
                : swlBattingOrder(row, length) ?? 0;
            return order >= 1 && order <= length ? order - 1 : -1;
          }
        }
        return 0;
      }
      if (!mounted || _currentLiveSnapshot?.gameId != live.gameId ||
          _currentLiveSnapshot?.version != live.version) return;
      final pitching = await pitchingRead;
      if (!mounted || _currentLiveSnapshot?.gameId != live.gameId ||
          _currentLiveSnapshot?.version != live.version) return;
      final away = parseLineup(live.awayTeamId);
      final home = parseLineup(live.homeTeamId);
      SwlScorePitcher readPitcher(String teamId, String teamName) {
        final lineup = rawLineups.where((row) => row['team_id']?.toString() == teamId).firstOrNull;
        final id = lineup?['pitcher_id']?.toString();
        final player = players[id];
        final totals = pitching?[id];
        final name = '${player?['first_name'] ?? ''} ${player?['last_name'] ?? ''}'.trim();
        return SwlScorePitcher(
          name: source != null && id != null ? swlFanPlayerName(player, 'Lanzador con ficha reservada')
              : name.isEmpty ? 'Lanzador por confirmar' : name,
          number: player?['jersey_number']?.toString() ?? '-',
          teamName: teamName,
          playerId: player == null ? null : id,
          pitchLine: totals?.pitchLine,
          outsRecorded: totals?.outs ?? 0,
          strikeouts: totals?.strikeouts ?? 0,
          walks: totals?.walks ?? 0,
          hitsAllowed: totals?.hits ?? 0,
        );
      }
      final defendingTeam = live.isTop ? live.homeTeamId : live.awayTeamId;
      final defendingLineup = rawLineups.where((row) => row['team_id'] == defendingTeam).firstOrNull;
      final rawPositions = defendingLineup?['defensive_positions'];
      final positions = <String, String>{
        if (rawPositions is Map)
          for (final entry in rawPositions.entries)
            if (entry.key is String && entry.value is String && entry.value != 'P')
              entry.key as String: entry.value as String,
        if (defendingLineup?['pitcher_id'] case final String id) id: 'P',
      };
      setState(() {
        _activeFielders = [
          for (final entry in positions.entries)
            if (swlDefensivePositions.contains(entry.value))
              (id: entry.key, position: entry.value,
               jersey: players[entry.key]?['jersey_number']?.toString() ?? '—',
               name: '${players[entry.key]?['first_name'] ?? ''} ${players[entry.key]?['last_name'] ?? ''}'.trim()),
        ];
        if (widget.spectator != null) {
          _spectatorBatting = batterStats;
          _spectatorPitching = pitching ?? {};
          _spectatorNames = {
            for (final entry in players.entries)
              entry.key: '${entry.value['first_name'] ?? ''} ${entry.value['last_name'] ?? ''}'.trim(),
          };
        }
        _pitchingConfirmed = pitching != null && (pitching.isNotEmpty || rawEvents.isEmpty);
        homePitcher = readPitcher(live.homeTeamId, homeName);
        visitorPitcher = readPitcher(live.awayTeamId, visitorName);
        _awayBatterConfirmed = away != null &&
            nextIndex(live.awayTeamId, away.length) >= 0;
        _homeBatterConfirmed = home != null &&
            nextIndex(live.homeTeamId, home.length) >= 0;
        if (_awayBatterConfirmed && away != null) {
          visitorLineup = away;
          visitorLineupIndex = nextIndex(live.awayTeamId, away.length);
        }
        if (_homeBatterConfirmed && home != null) {
          homeLineup = home;
          homeLineupIndex = nextIndex(live.homeTeamId, home.length);
        }
        _lastLineupRefreshVersion = live.version;
        _lineupLoadError = null;
      });
    } catch (_) {
      if (mounted && _currentLiveSnapshot?.gameId == live.gameId) setState(() => _lineupLoadError =
          'No se pudo actualizar la alineación real');
    } finally {
      _lineupsLoading = false;
      if (_lineupsQueued && mounted) {
        _lineupsQueued = false;
        // Esperar la lectura acumulada antes de dar por actualizado el marcador.
        await _loadLiveLineups();
      } else {
        _lineupsQueued = false;
        final idle = _lineupsIdleCompleter;
        _lineupsIdleCompleter = null;
        if (idle != null && !idle.isCompleted) idle.complete();
      }
    }
  }

  final _historyScroll = ScrollController();
  final _historyPlayers = <String, Map<String, dynamic>>{};
  String? _undoHistoryGame;
  int? _undoHistoryVersion;
  Map<String, dynamic>? _lastUndoEvent;
  Map<String, dynamic>? _latestAppealEvent;
  bool _historyLoading = false;
  bool _historyQueued = false;
  Completer<void>? _historyIdleCompleter;
  String? _historyReadError;

  final _eventReads = <(String, int), Future<List<Map<String, dynamic>>>>{};

  Future<List<Map<String, dynamic>>> _readLiveEvents(SwlLiveScoreboardSnapshot live) {
    final key = (live.gameId, live.version);
    _eventReads.removeWhere((other, _) => other != key);
    return _eventReads.putIfAbsent(key, () async {
      final timing = developer.TimelineTask()..start('SWL lectura de eventos');
      try {
        final events = <Map<String, dynamic>>[];
        const size = 250;
        for (var offset = 0; ; offset += size) {
          final page = await Supabase.instance.client.from('swl_game_events')
              .select('id,event_type,event_data,inning,is_top,version,batting_team_id,actor_id')
              .eq('game_id', live.gameId).lte('version', live.version)
              .order('version', ascending: true).order('id', ascending: true).range(offset, offset + size - 1)
              .timeout(const Duration(seconds: 8));
          events.addAll(page);
          if (page.length < size || !mounted) return events;
        }
      } catch (_) {
        _eventReads.remove(key);
        rethrow;
      } finally {
        timing.finish();
      }
    });
  }

  Future<void> _refreshLiveHistory() async {
    final live = _currentLiveSnapshot;
    if (!mounted || live == null || live.gameId.isEmpty) return;
    if (_historyLoading) {
      _historyQueued = true;
      // Esperar también la consulta en curso y la recarga en cola.
      await _historyIdleCompleter?.future;
      return;
    }
    _historyIdleCompleter ??= Completer<void>();
    _historyLoading = true;
    try {
      final client = Supabase.instance.client;
      final source = _fanSource;
      final publicEvents = source == null ? await _readLiveEvents(live) : swlRows(source['events']);
      if (!mounted || _currentLiveSnapshot?.gameId != live.gameId) return;
      // Consent can change without a new game version. Only cache public rows.
      var fieldingUnavailable = false;
      final enrichedEvents = source == null ? await swlReadPrivateFielding(
        client, live.gameId, live.version, publicEvents,
        onUnavailable: () => fieldingUnavailable = true,
      ) : publicEvents;
      final events = swlVisibleHistory(enrichedEvents, live.version);
      const size = 250;
      if (!mounted || _currentLiveSnapshot?.gameId != live.gameId) return;
      // La RPC de pitcheo registra su bitácora aparte del historial de bateo.
      try {
        for (var offset = 0; ; offset += size) {
          final changes = source == null ? await client.from('swl_v56_pitcher_changes')
              .select('team_id,version,old_pitcher_id,new_pitcher_id,innings_number')
              .eq('game_id', live.gameId).lte('version', live.version)
              .order('version').range(offset, offset + size - 1)
              .timeout(const Duration(seconds: 4)) : swlRows(source['changes']);
          for (final change in changes) {
            final version = change['version'];
            final paired = events.where((event) => event['version'] == version).firstOrNull;
            events.add({
              'id': 'pitcher-$version',
              'version': version,
              'event_type': 'PITCHER_CHANGE',
              'inning': change['innings_number'],
              'is_top': paired?['is_top'] ?? (change['team_id'] == live.homeTeamId),
              'batting_team_id': change['team_id'],
              'event_data': {
                'outgoing_player_id': change['old_pitcher_id'],
                'incoming_player_id': change['new_pitcher_id'],
              },
            });
          }
          if (!mounted || _currentLiveSnapshot?.gameId != live.gameId) return;
          if (source != null || changes.length < size) break;
        }
      } catch (_) {
        // El historial de jugadas sigue disponible sin acceso a esta bitácora.
      }
      if (!mounted || _currentLiveSnapshot?.gameId != live.gameId) return;
      events.sort((a, b) {
        final byVersion = ((a['version'] as num?) ?? -1).compareTo((b['version'] as num?) ?? -1);
        if (byVersion != 0) return byVersion;
        final firstPitcher = a['event_type'] == 'PITCHER_CHANGE';
        final secondPitcher = b['event_type'] == 'PITCHER_CHANGE';
        if (firstPitcher != secondPitcher) return firstPitcher ? 1 : -1;
        return (a['id']?.toString() ?? '').compareTo(b['id']?.toString() ?? '');
      });
      final seen = <String>{};
      events.removeWhere((event) => event['id'] != null && !seen.add(event['id'].toString()));
      final dp = events.where((e) => e['event_type'] == 'DOUBLE_PLAY').toList();
      final dpPitchers = <Object?, String>{};
      for (var start = 0; start < dp.length; start += 40) {
        try {
          final rows = await client.from('swl_v56_pitching_events')
              .select('version,pitcher_id').eq('game_id', live.gameId)
              .inFilter('version', dp.skip(start).take(40)
                  .map((e) => e['version']).whereType<int>().toList())
              .timeout(const Duration(seconds: 4));
          for (final row in rows) {
            if (row['pitcher_id'] case final String id) dpPitchers[row['version']] = id;
          }
        } catch (_) {
          // El historial puede estar disponible sin permiso a la bitácora.
          break;
        }
      }
      final byVersion = {
        for (final event in events)
          if (swlHistoryVersion(event['version']) case final int version)
            if (event['event_type'] != 'PITCHER_CHANGE') version: event,
      };
      final reversed = {
        for (final event in events)
          if (event['event_type'] == 'UNDO_OUT' && event['event_data'] is Map)
            if (swlHistoryVersion(event['event_data']['reverts_version'])
                case final int version)
              version,
      };
      final ids = <String>{
        ...dpPitchers.values,
        for (final event in events)
          if (event['event_data'] case final Map data) ...{
            for (final key in ['batter_id', 'runner_id', 'last_out_player_id', 'out_runner_id'])
              if (data[key] case final Object id) id.toString(),
            if (data['out_runner_ids'] case final List retired)
              ...retired.whereType<String>(),
            for (final (id, _) in swlFieldingCredits(
              data['fielding_credits'],
              doublePlay: swlIsDoublePlayEvent(event['event_type'], data),
            ).keys) id,
            for (final key in ['outgoing_player_id', 'incoming_player_id', 'pitcher_id'])
              if (data[key] case final Object id) id.toString(),
          },
      };
      final players = source == null
          ? Map<String, Map<String, dynamic>>.from(_historyPlayers)
          : swlFanGamePlayers(source);
      final playerIds = ids.where((id) => !players.containsKey(id)).toList();
      for (var offset = 0; source == null && offset < playerIds.length; offset += 40) {
        if (!mounted || _currentLiveSnapshot?.gameId != live.gameId) return;
        try {
          final rows = await client.from('players')
              .select('id,first_name,last_name')
              .inFilter('id', playerIds.skip(offset).take(40).toList())
              .timeout(const Duration(seconds: 4));
          for (final row in rows) {
            players[row['id'].toString()] = row;
          }
        } catch (_) {
          break;
        }
      }
      if (!mounted || _currentLiveSnapshot?.gameId != live.gameId) return;
      final publicNames = <String, String>{
        if (widget.spectator case final SwlSpectatorView view)
          for (final row in swlRows(view.publicGame['lineups']))
            if (row['id'] != null && row['name'] != null)
              row['id'].toString(): row['name'].toString(),
      };
      final history = events.map((event) {
        final raw = event['event_data'];
        final data = raw is Map ? raw : const {};
        // En un out de corredor, priorizar al retirado sobre el bateador.
        final action = event['event_type']?.toString().trim().toUpperCase();
        if (action == 'SUBSTITUTION' || action == 'PITCHER_CHANGE') {
          final team = event['batting_team_id']?.toString();
          final pitcherChange = action == 'PITCHER_CHANGE';
          String playerName(String key) {
            final id = data[key]?.toString();
            final row = players[id];
            final name = '${row?['first_name'] ?? ''} ${row?['last_name'] ?? ''}'.trim();
            return name.isNotEmpty ? name : publicNames[id] ?? (source == null ? 'Pelotero no disponible' : 'Pelotero con ficha reservada');
          }
          return SwlScorePlayRecord(
            inning: (event['inning'] as num?)?.toInt() ?? 0,
            hasRecordedHalf: event['inning'] is num && event['is_top'] is bool,
            isTopInning: event['is_top'] == true,
            description: '${pitcherChange ? "Cambio de pitcher · posición P" : "Sustitución · turno ${data['batting_order'] ?? '—'}"}'
                ' · sale ${playerName('outgoing_player_id')} · entra ${playerName('incoming_player_id')}',
            notation: pitcherChange ? 'P' : 'SUST',
            batterName: team == live.homeTeamId ? homeName :
                team == live.awayTeamId ? visitorName : 'Equipo',
            playerIds: {
              for (final key in ['outgoing_player_id', 'incoming_player_id'])
                if (data[key] case final String id) id,
            },
          );
        }
        final playerId = (action == 'RUNNER_OUT' || action == 'DOUBLE_PLAY')
            ? (data['last_out_player_id'] ?? data['runner_id'] ?? data['batter_id'])
            : (data['batter_id'] ?? data['runner_id'] ?? data['last_out_player_id']);
        final player = players[playerId?.toString()];
        final name = '${player?['first_name'] ?? ''} ${player?['last_name'] ?? ''}'.trim();
        // La doble matanza involucra a dos peloteros distintos: el corredor
        // retirado y el bateador. Mostrar ambos sin atribuir el out a uno solo.
        final dpBatter = players[data['batter_id']?.toString()];
        final dpBatterName = '${dpBatter?['first_name'] ?? ''} ${dpBatter?['last_name'] ?? ''}'.trim();
        final pitcherId = data['pitcher_id'] ?? dpPitchers[event['version']];
        final pitcher = players[pitcherId?.toString()];
        final pitcherName = '${pitcher?['first_name'] ?? ''} ${pitcher?['last_name'] ?? ''}'.trim();
        final historicalPitcher = pitcherName.isNotEmpty ? pitcherName : publicNames[pitcherId?.toString()];
        final dpDescription = [
          if (dpBatterName.isNotEmpty) 'Doble play · bateador: $dpBatterName' else 'Doble play',
          if (historicalPitcher != null) 'pitcher: $historicalPitcher',
        ].join(' · ');
        final (notation, description) = switch (action) {
          'UNDO_OUT' => (
            'ANULADO',
            swlHistoryUndoLabel(data, byVersion[swlHistoryVersion(data['reverts_version'])]),
          ),
          'DOUBLE_PLAY' => ('DP', dpDescription),
          _ => swlHistoryLabel(action, data),
        };
        final cancellation = reversed.contains(swlHistoryVersion(event['version']))
            ? ' · anulado' : '';
        // V5.7 guarda outs_added y destinos sin prefijo p_ en el evento.
        // Conservar compatibilidad con el historial de versiones anteriores.
        final outsAdded = int.tryParse('${data['outs_added'] ?? data['outs']}') ?? 0;
        final runnerDestinations = [
          data['first_to'] ?? data['p_first_to'],
          data['second_to'] ?? data['p_second_to'],
          data['third_to'] ?? data['p_third_to'],
        ];
        final outLocations = <String>[
          for (final destination in runnerDestinations)
            if (int.tryParse('$destination') case final int base when base < 0)
              switch (base) {
                -1 => 'primera',
                -2 => 'segunda',
                -3 => 'tercera',
                -4 => 'Home',
                _ => 'base desconocida',
              },
        ];
        final retired = data['out_runner_ids'];
        final runnerIds = retired is List && retired.length == outLocations.length
            ? retired
            : outLocations.length == 1
            ? [data['out_runner_id']]
            : List.filled(outLocations.length, null);
        final outDetail = [
          for (final (index, location) in outLocations.indexed)
            () {
              final runner = players[runnerIds[index]?.toString()];
              final name =
                  '${runner?['first_name'] ?? ''} ${runner?['last_name'] ?? ''}'.trim();
              return ' · ${source != null ? 'Corredor OUT' : name.isEmpty ? 'Out' : '$name: Out'} en $location';
            }(),
        ].join();
        // En un error defensivo no hubo hit. Describir el destino del
        // bateador y los avances reales, sin confundirlo con un sencillo.
        final errorAdvances = <String>[];
        if (action == 'ERROR') {
          final batterDestination = int.tryParse('${data['batter_base']}');
          if (batterDestination != null && batterDestination >= 1 &&
              batterDestination <= 3) {
            errorAdvances.add('bateador a ${batterDestination}B');
          }
          for (var base = 1; base <= 3; base++) {
            final destination = int.tryParse(
              '${runnerDestinations[base - 1]}');
            if (destination == null) continue;
            if (destination == 0) {
              errorAdvances.add('corredor de ${base}B anota');
            } else if (destination > 0) {
              errorAdvances.add('corredor de ${base}B a ${destination}B');
            }
          }
        }
        final errorDetail = action == 'ERROR' && errorAdvances.isNotEmpty
            ? ' · ${errorAdvances.join(' · ')}'
            : '';
        // Un hit con corredor retirado se guarda como un único evento HIT.
        // Hacer explícitos el tercer out y las carreras válidas en el historial.
        final thirdOutDetail = action == 'HIT' && data['third_out'] == true
            ? ' · tercer out · cambio de media entrada'
            : '';
        final creditedRuns = int.tryParse('${data['runs']}') ?? 0;
        final compoundDetail = action == 'COMPOUND_OUT' ? swlCompoundRetirementDetail(data) : '';
        final runsDetail = (action == 'HIT' || action == 'COMPOUND_OUT') && (outsAdded > 0 || swlIsMixedBatted(data) || swlIsDroppedStrike(action, data)) && creditedRuns > 0
            ? ' · $creditedRuns ${creditedRuns == 1 ? 'carrera' : 'carreras'}'
            : '';
        final defense = [
          for (final entry in swlFieldingCredits(
            data['fielding_credits'], doublePlay: swlIsDoublePlayEvent(action, data),
          ).entries)
            () {
              final (id, position) = entry.key;
              final player = players[id];
              final localName = '${player?['first_name'] ?? ''} ${player?['last_name'] ?? ''}'.trim();
              final defender = localName.isEmpty ? publicNames[id] ?? 'Defensor' : localName;
              return [
                '$defender ($position)',
                if (entry.value.putouts > 0) '${entry.value.putouts} PO',
                if (entry.value.assists > 0) 'A',
                if (entry.value.errors > 0) '${entry.value.errors} E',
              ].join(' ');
            }(),
        ];
        final route = swlHistoryFieldingRoute(data[swlFieldingRouteKey]);
        final via = route == null ? '' : ' · vía $route';
        final fieldingDetail = '$via${source != null || defense.isEmpty
            ? '' : ' · ${defense.join(' / ')}'}';
        return SwlScorePlayRecord(
          inning: (event['inning'] as num?)?.toInt() ?? 0,
            hasRecordedHalf: event['inning'] is num && event['is_top'] is bool,
          isTopInning: event['is_top'] == true,
          description: outsAdded > 0 && (action == 'HIT' || action == 'ERROR')
              ? '$description · $outsAdded out(s)$outDetail$thirdOutDetail$runsDetail$fieldingDetail$cancellation'
              : action == 'COMPOUND_OUT'
              ? '$description${outsAdded > 0 ? ' · $outsAdded out(s)' : ''}${compoundDetail.isEmpty ? '' : ' · $compoundDetail'}$runsDetail$fieldingDetail$cancellation'
              : '$description$errorDetail$fieldingDetail$cancellation',
          notation: notation,
          batterName: name.isEmpty ? publicNames[playerId?.toString()] ?? 'Partido' : name,
          batterId: data['batter_id']?.toString(),
          completedPlateAppearance: data['plate_appearance_completed'] == true ||
              const {'HIT', 'OUT', 'DOUBLE_PLAY', 'SACRIFICE_FLY', 'ERROR', 'COMPOUND_OUT'}.contains(action),
          playerIds: {
            for (final key in ['batter_id', 'runner_id', 'last_out_player_id',
              'out_runner_id', 'incoming_player_id', 'outgoing_player_id'])
              if (data[key] case final Object id) id.toString(),
            if (data['out_runner_ids'] case final List ids) ...ids.whereType<String>(),
          },
        );
      }).toList();
      // Si el marcador avanzó mientras llegaban los eventos, no mostrar
      // una lista antigua: pedir otra lectura con la versión más reciente.
      if (_currentLiveSnapshot?.gameId != live.gameId ||
          _currentLiveSnapshot?.version != live.version) {
        _historyQueued = true;
        return;
      }
      final followLatest = playsLog.isEmpty ||
          (_historyScroll.hasClients && _historyScroll.offset < 32);
      final appended = history.length > playsLog.length;
      setState(() {
        _undoHistoryGame = live.gameId;
        _undoHistoryVersion = live.version;
        _lastUndoEvent = swlLastUndoEvent(publicEvents, live.version);
        final latest = enrichedEvents.where((e) => swlHistoryVersion(e['version']) == live.version).toList();
        _latestAppealEvent = latest.length == 1 ? latest.single : null;
        if (source != null) _historyPlayers.clear();
        _historyPlayers.addAll(players);
        playsLog
          ..clear()
          ..addAll(history);
        _historyReadError = fieldingUnavailable
            ? 'Créditos defensivos sin confirmar. Actualiza la pizarra.'
            : null;
      });
      if (followLatest && appended) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _historyScroll.hasClients) {
            _historyScroll.jumpTo(0);
          }
        });
      }
    } catch (_) {
      if (mounted && _currentLiveSnapshot?.gameId == live.gameId) {
        setState(() => _historyReadError = 'No se pudo actualizar el historial. Reintentando…');
      }
    } finally {
      _historyLoading = false;
      if (_historyQueued && mounted) {
        _historyQueued = false;
        // La consulta solicitada durante la carga debe terminar antes
        // de que el mánager pueda iniciar otra jugada.
        await _refreshLiveHistory();
      } else {
        _historyQueued = false;
        final idle = _historyIdleCompleter;
        _historyIdleCompleter = null;
        if (idle != null && !idle.isCompleted) idle.complete();
      }
    }
  }

  String? _liveActionError;

  Future<void> _refreshLiveScore({bool forceLineups = false}) async {
    final snapshot = _currentLiveSnapshot;
    if (!mounted || snapshot == null || snapshot.gameId.isEmpty) return;
    if (_refreshInFlight) {
      _scoreQueued = true;
      _forceQueuedLineups |= forceLineups;
      await _scoreIdleCompleter?.future;
      return;
    }
    _scoreIdleCompleter ??= Completer<void>();
    _refreshInFlight = true;
    try {
      final row = await Supabase.instance.client.from('swl_live_games')
          .select().eq('id', snapshot.gameId).maybeSingle()
          .timeout(const Duration(seconds: 12));
      if (!mounted || row == null || _currentLiveSnapshot?.gameId != snapshot.gameId) return;
      final latest = SwlLiveScoreboardSnapshot.fromGame(row);
      final previous = _currentLiveSnapshot;
      if (previous != null && latest.version < previous.version) return;
      final versionChanged = latest.version != previous?.version;
      // La autorización puede cambiar sin generar un evento de anotación.
      // Actualizar también el estado de mánagers, turno y cierre del partido.
      final accessChanged = latest.homeManagerId != previous?.homeManagerId ||
          latest.awayManagerId != previous?.awayManagerId ||
          latest.homeTeamId != previous?.homeTeamId ||
          latest.awayTeamId != previous?.awayTeamId ||
          latest.isTop != previous?.isTop ||
          latest.status != previous?.status;
      if (versionChanged || accessChanged) {
        setState(() {
          _currentLiveSnapshot = latest;
          _syncLiveSnapshot();
        });
        // Cuando el otro teléfono anota o cambia la media entrada,
        // consultar el historial de esa versión sin esperar otro sondeo.
        if (versionChanged) unawaited(_refreshLiveHistory());
      }
      // Una alineación puede cambiar sin incrementar la versión del marcador.
      // Revalidarla periódicamente evita mostrar un orden al bate obsoleto.
      _livePollCount++;
      if (forceLineups || versionChanged || _lastLineupRefreshVersion != latest.version ||
          _livePollCount % 3 == 0) {
        await _loadLiveLineups();
      }
    } catch (_) {
      // La pizarra conserva el último estado conocido sin conexión.
    } finally {
      _refreshInFlight = false;
      if (_scoreQueued && mounted) {
        _scoreQueued = false;
        // Una jugada confirmada durante el sondeo requiere otra lectura.
        final forceQueuedLineups = _forceQueuedLineups;
        _forceQueuedLineups = false;
        if (forceQueuedLineups) {
          await _refreshLiveScore(forceLineups: true);
        } else {
          await _refreshLiveScore();
        }
      } else {
        _scoreQueued = false;
        final idle = _scoreIdleCompleter;
        _scoreIdleCompleter = null;
        if (idle != null && !idle.isCompleted) idle.complete();
      }
    }
  }

  @override
  void dispose() {
    _liveRefreshTimer?.cancel();
    _historyScroll.dispose();
    super.dispose();
  }

  late String homeName;

  List<int?> visitorInningRuns = [0, null, null, null, null, null];
  List<int?> homeInningRuns = [null, null, null, null, null, null];

  int visitorHits = 0;
  int homeHits = 0;
  int visitorErrors = 0;
  int homeErrors = 0;

  int inning = 1;
  bool isTopInning = true;

  int balls = 0;
  int strikes = 0;
  int outs = 0;

  bool on1B = false;
  bool on2B = false;
  bool on3B = false;

  @override
  void initState() {
    super.initState();
    visitorName = widget.awayTeam;
    homeName = widget.homeTeam;
    visitorPitcher = SwlScorePitcher(name: 'Lanzador visitante', number: '-', teamName: visitorName);
    homePitcher = SwlScorePitcher(name: 'Lanzador local', number: '-', teamName: homeName);
    _currentLiveSnapshot = widget.liveSnapshot;
    _syncLiveSnapshot();
    if (widget.liveSnapshot != null) {
      Future.microtask(_loadLiveLineups);
      Future.microtask(_refreshLiveHistory);
      _liveRefreshTimer = Timer.periodic(
        const Duration(seconds: 4), (_) {
          if (widget.spectator == null && widget.readOfficialSnapshot == null) {
            _eventReads.clear();
            unawaited(_refreshLiveScore());
            unawaited(_refreshLiveHistory());
          } else {
            if (!_pitchingConfirmed || _lineupLoadError != null ||
                _lastLineupRefreshVersion != _currentLiveSnapshot?.version) {
              unawaited(_loadLiveLineups());
            }
            if (_historyReadError != null || playsLog.isEmpty) unawaited(_refreshLiveHistory());
          }
        });
    }
  }

  // Vista de lectura de un partido real: conserva el diseño original, pero
  // impide que los controles locales alteren un marcador de demostración.
  void _keepConfirmedBatterForCount(
    SwlLiveScoreboardSnapshot? previous,
    SwlLiveScoreboardSnapshot? next,
  ) {
    if (previous == null || next == null ||
        previous.gameId != next.gameId || next.version != previous.version+1 ||
        _lastLineupRefreshVersion != previous.version ||
        previous.status != 'IN_PROGRESS' || next.status != 'IN_PROGRESS' ||
        previous.inning != next.inning || previous.isTop != next.isTop ||
        previous.outs != next.outs) return;
    final ball = next.balls == previous.balls+1 && next.strikes == previous.strikes;
    final strike = next.strikes == previous.strikes+1 && next.balls == previous.balls;
    if (ball || strike) _lastLineupRefreshVersion = next.version;
  }

  void _syncLiveSnapshot() {
    final live = _currentLiveSnapshot;
    if (live == null) return;
    inning = live.inning;
    isTopInning = live.isTop;
    balls = live.balls;
    strikes = live.strikes;
    outs = live.outs;
    visitorHits = live.awayHits;
    homeHits = live.homeHits;
    visitorErrors = live.awayErrors;
    homeErrors = live.homeErrors;
    on1B = live.firstOccupied;
    on2B = live.secondOccupied;
    on3B = live.thirdOccupied;
    visitorInningRuns = swlDisplayInnings(live.awayInnings, inning: live.inning,
      top: live.isTop, home: false, halfEnded: live.finalHalfCompleted);
    homeInningRuns = swlDisplayInnings(live.homeInnings, inning: live.inning,
      top: live.isTop, home: true, halfEnded: live.finalHalfCompleted);
    while (visitorInningRuns.length < inning) { visitorInningRuns.add(null); }
    while (homeInningRuns.length < inning) { homeInningRuns.add(null); }
  }

  @override
  void didUpdateWidget(covariant SwlAdvancedScoreboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.spectator != null) {
      homeName = widget.homeTeam;
      visitorName = widget.awayTeam;
    }
    final incoming = widget.liveSnapshot;
    final current = _currentLiveSnapshot;
    if (incoming != oldWidget.liveSnapshot && incoming != current && (incoming == null ||
        incoming.gameId != current?.gameId ||
        incoming.version >= current!.version)) {
      if (incoming?.gameId != current?.gameId) {
        playsLog.clear();
        _historyPlayers.clear();
        _historyReadError = null;
      }
      _keepConfirmedBatterForCount(current, incoming);
      _currentLiveSnapshot = incoming;
      _syncLiveSnapshot();
      if (incoming != null && (incoming.version != current?.version ||
          incoming.gameId != current?.gameId ||
          _fanSource != null)) {
        Future.microtask(_loadLiveLineups);
        Future.microtask(_refreshLiveHistory);
      }
    }
  }

  // Lanzadores abridores
  late SwlScorePitcher visitorPitcher;
  late SwlScorePitcher homePitcher;

  // SwlScorePitcher activo en la loma (el que defiende)
  SwlScorePitcher get activePitcher => isTopInning ? homePitcher : visitorPitcher;

  List<SwlScorePlayer> visitorLineup = List.generate(9, (i) => SwlScorePlayer(name: "Bateador ${i + 1}", number: "-"));

  List<SwlScorePlayer> homeLineup = List.generate(9, (i) => SwlScorePlayer(name: "Bateador ${i + 1}", number: "-"));

  int visitorLineupIndex = 0;
  int homeLineupIndex = 0;

  SwlScorePlayer get currentBatter => isTopInning ? visitorLineup[visitorLineupIndex] : homeLineup[homeLineupIndex];

  // V5.3: configuración independiente del orden al bate en modo local.
  Future<void> _editLineup(bool visitor) async {
    if (playsLog.isNotEmpty || _history.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Configura la alineación antes de comenzar a anotar.')));
      return;
    }
    final source = visitor ? visitorLineup : homeLineup;
    final names = List.generate(13, (i) => TextEditingController(
      text: i < source.length ? source[i].name : 'Bateador ${i + 1}'));
    final numbers = List.generate(13, (i) => TextEditingController(
      text: i < source.length ? source[i].number : '-'));
    final roles = List.generate(13, (i) =>
        i < source.length ? source[i].battingRole : 'REGULAR');
    final positions = List.generate(13, (i) =>
        i < source.length ? source[i].defensivePosition : 'SIN');
    int count = source.length;
    try {
      final result = await showDialog<List<SwlScorePlayer>>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, update) => AlertDialog(
            backgroundColor: const Color(0xFF16202C),
            title: Text('ALINEACIÓN · ${visitor ? visitorName : homeName}',
                style: const TextStyle(color: Colors.amber, fontSize: 17)),
            content: SizedBox(width: 440, height: 440, child: Column(children: [
              DropdownButton<int>(
                value: count,
                dropdownColor: const Color(0xFF16202C),
                style: const TextStyle(color: Colors.white),
                items: List.generate(5, (i) => DropdownMenuItem(
                  value: i + 9, child: Text('${i + 9} bateadores'))),
                onChanged: (value) => update(() => count = value ?? count),
              ),
              const Text('Defensa: P, C, 1B, 2B, 3B, SS, LF, CF, RF. DH/AH sin defensa.',
                  style: TextStyle(color: Colors.white70, fontSize: 10)),
              const Text('Orden al bate · configuración local antes del partido',
                  style: TextStyle(color: Colors.white70, fontSize: 11)),
              Expanded(child: ListView.builder(itemCount: count, itemBuilder: (_, i) =>
                Padding(padding: const EdgeInsets.only(bottom: 8),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(width: 465, child: Row(children: [
                  SizedBox(width: 28, child: Text('${i + 1}.',
                      style: const TextStyle(color: Colors.amber))),
                  Expanded(child: TextField(controller: names[i],
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Nombre', isDense: true,
                        labelStyle: TextStyle(color: Colors.white70)))),
                  const SizedBox(width: 6),
                  SizedBox(width: 91, child: DropdownButton<String>(
                    isExpanded: true,
                    value: roles[i],
                    dropdownColor: const Color(0xFF16202C),
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                    items: const [
                      DropdownMenuItem(value: 'REGULAR', child: Text('Normal')),
                      DropdownMenuItem(value: 'DH', child: Text('DH')),
                      DropdownMenuItem(value: 'AH', child: Text('AH')),
                    ],
                    onChanged: (value) => update(() =>
                        roles[i] = value ?? 'REGULAR'),
                  )),
                  const SizedBox(width: 4),
                  SizedBox(width: 62, child: DropdownButton<String>(
                    isExpanded: true,
                    value: positions[i],
                    dropdownColor: const Color(0xFF16202C),
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                    items: const ['SIN', 'P', 'C', '1B', '2B', '3B', 'SS', 'LF', 'CF', 'RF']
                        .map((position) => DropdownMenuItem(
                          value: position, child: Text(position))).toList(),
                    onChanged: (value) => update(() => positions[i] = value ?? 'SIN'),
                  )),
                  const SizedBox(width: 4),
                  SizedBox(width: 46, child: TextField(controller: numbers[i],
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: '#', isDense: true,
                        labelStyle: TextStyle(color: Colors.white70)))),
                ])))),
              )),
            ])),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('CANCELAR')),
              FilledButton(onPressed: () {
                if (List.generate(count, (i) => names[i].text.trim())
                    .any((name) => name.isEmpty)) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Todos los bateadores deben tener nombre.')));
                  return;
                }
                final normalizedNames = List.generate(count,
                    (i) => names[i].text.trim().toLowerCase());
                if (normalizedNames.toSet().length != count) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('No repitas el mismo bateador en la alineación.')));
                  return;
                }
                final assignedNumbers = List.generate(count,
                    (i) => numbers[i].text.trim())
                    .where((number) => number.isNotEmpty && number != '-')
                    .toList();
                if (assignedNumbers.toSet().length != assignedNumbers.length) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('No repitas números de uniforme en la alineación.')));
                  return;
                }
                if (roles.take(count).where((role) => role == 'DH').length > 1) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Solo puede haber un DH por alineación.')));
                  return;
                }
                // DH y AH son roles exclusivamente ofensivos en la alineación inicial.
                // Si existe DH, el pitcher no puede ocupar un turno en este orden.
                final hasDh = roles.take(count).contains('DH');
                if (hasDh && positions.take(count).contains('P')) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Con DH, el pitcher no debe figurar como bateador.')));
                  return;
                }
                for (var i = 0; i < count; i++) {
                  if (roles[i] == 'DH' && positions[i] != 'SIN') {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('El DH no puede tener posición defensiva inicial.')));
                    return;
                  }
                }
                final assignedPositions = positions.take(count)
                    .where((position) => position != 'SIN').toList();
                if (assignedPositions.toSet().length != assignedPositions.length) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('No puedes asignar la misma posición defensiva dos veces.')));
                  return;
                }
                for (var i = 0; i < count; i++) {
                  if (roles[i] == 'AH' && positions[i] != 'SIN') {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Un AH no debe tener posición defensiva inicial.')));
                    return;
                  }
                }
                final ids = source.take(count).map((p) => p.playerId).whereType<String>().toList();
                if (ids.toSet().length != ids.length) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Hay IDs de peloteros duplicados.')));
                  return;
                }
                Navigator.pop(dialogContext, List.generate(count, (i) =>
                  SwlScorePlayer(name: names[i].text.trim(),
                    playerId: i < source.length &&
                      source[i].name == names[i].text.trim() &&
                      source[i].number == (numbers[i].text.trim().isEmpty ? '-' : numbers[i].text.trim())
                        ? source[i].playerId : null,
                    defensivePosition: positions[i],
                    battingRole: roles[i],
                    number: numbers[i].text.trim().isEmpty ? '-' : numbers[i].text.trim())));
              }, child: const Text('GUARDAR')),
            ],
          ),
        ),
      );
      if (!mounted || result == null) return;
      setState(() {
        if (visitor) { visitorLineup = result; visitorLineupIndex = 0; }
        else { homeLineup = result; homeLineupIndex = 0; }
      });
    } finally {
      for (final c in names) { c.dispose(); }
      for (final c in numbers) { c.dispose(); }
    }
  }

  // V5.3: sustitución local de bateador, sin alterar turnos ya registrados.
  Future<void> _substituteBatter(bool visitor) async {
    // La sustitución local requiere un turno existente. En vivo se usa
    // exclusivamente la operación persistente proporcionada por el padre.
    if (widget.liveSnapshot != null) return;
    final lineup = visitor ? visitorLineup : homeLineup;
    if (lineup.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Primero configura la alineación de este equipo.')));
      }
      return;
    }
    int selected = visitor ? visitorLineupIndex : homeLineupIndex;
    if (selected < 0 || selected >= lineup.length) selected = 0;
    final name = TextEditingController();
    final number = TextEditingController();
    try {
      final replacement = await showDialog<SwlScorePlayer>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, update) => AlertDialog(
            backgroundColor: const Color(0xFF16202C),
            title: const Text('SUSTITUCIÓN DE BATEADOR',
                style: TextStyle(color: Colors.amber, fontSize: 17)),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButton<int>(
                isExpanded: true,
                value: selected,
                dropdownColor: const Color(0xFF16202C),
                style: const TextStyle(color: Colors.white),
                items: List.generate(lineup.length, (i) => DropdownMenuItem(
                  value: i,
                  child: Text('${i + 1}. ${lineup[i].name}', overflow: TextOverflow.ellipsis),
                )),
                onChanged: (value) => update(() => selected = value ?? selected),
              ),
              TextField(controller: name,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Nombre del sustituto',
                  labelStyle: TextStyle(color: Colors.white70))),
              TextField(controller: number,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Número del sustituto',
                  labelStyle: TextStyle(color: Colors.white70))),
              const SizedBox(height: 8),
              const Text('El sustituto ocupará el mismo turno y rol. '
                  'Las estadísticas previas permanecen en el historial de jugadas.',
                  style: TextStyle(color: Colors.white70, fontSize: 11)),
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext),
                child: const Text('CANCELAR')),
              FilledButton(onPressed: () {
                final newName = name.text.trim();
                final newNumber = number.text.trim();
                if (newName.isEmpty ||
                    lineup.asMap().entries.any((entry) =>
                      entry.key != selected &&
                      entry.value.name.toLowerCase() == newName.toLowerCase()) ||
                    (newNumber.isNotEmpty && newNumber != '-' &&
                     lineup.asMap().entries.any((entry) =>
                       entry.key != selected && entry.value.number == newNumber))) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Revisa el nombre y número: no deben estar vacíos ni repetidos.')));
                  return;
                }
                Navigator.pop(dialogContext, SwlScorePlayer(
                  name: newName,
                  number: newNumber.isEmpty ? '-' : newNumber,
                  battingRole: lineup[selected].battingRole,
                  defensivePosition: lineup[selected].defensivePosition,
                ));
              }, child: const Text('SUSTITUIR')),
            ],
          ),
        ),
      );
      if (!mounted || replacement == null) return;
      _saveState();
      setState(() {
        if (visitor) {
          visitorLineup[selected] = replacement;
        } else {
          homeLineup[selected] = replacement;
        }
      });
    } finally {
      name.dispose();
      number.dispose();
    }
  }

  final List<SwlScorePlayRecord> playsLog = [];
  final List<SwlScoreGameSnapshot> _history = [];
  final List<SwlScoreGameSnapshot> _redoHistory = [];

  int get currentInningsCount => max(6, max(visitorInningRuns.length, inning));
  int get visitorTotalRuns => _currentLiveSnapshot?.awayRuns ?? visitorInningRuns.whereType<int>().fold(0, (a, b) => a + b);
  int get homeTotalRuns => _currentLiveSnapshot?.homeRuns ?? homeInningRuns.whereType<int>().fold(0, (a, b) => a + b);

  SwlScoreGameSnapshot _captureLocalState() => SwlScoreGameSnapshot(
      balls: balls,
      strikes: strikes,
      outs: outs,
      inning: inning,
      isTopInning: isTopInning,
      on1B: on1B,
      on2B: on2B,
      on3B: on3B,
      visitorInningRuns: List.from(visitorInningRuns),
      homeInningRuns: List.from(homeInningRuns),
      visitorHits: visitorHits,
      homeHits: homeHits,
      visitorErrors: visitorErrors,
      homeErrors: homeErrors,
      visitorLineupIndex: visitorLineupIndex,
      homeLineupIndex: homeLineupIndex,
      visitorLineup: visitorLineup.map((p) => p.copy()).toList(),
      homeLineup: homeLineup.map((p) => p.copy()).toList(),
      visitorPitcher: visitorPitcher.copy(),
      homePitcher: homePitcher.copy(),
      plays: List.from(playsLog),
    );

  void _saveState() {
    _redoHistory.clear();
    _history.add(_captureLocalState());
    if (_history.length > 30) _history.removeAt(0);
  }

  void _undo() {
    if (_history.isEmpty) return;
    _redoHistory.add(_captureLocalState());
    _restoreLocalState(_history.removeLast());
  }

  void _redo() {
    if (_redoHistory.isEmpty) return;
    _history.add(_captureLocalState());
    _restoreLocalState(_redoHistory.removeLast());
  }

  void _restoreLocalState(SwlScoreGameSnapshot last) {
    setState(() {
      balls = last.balls;
      strikes = last.strikes;
      outs = last.outs;
      inning = last.inning;
      isTopInning = last.isTopInning;
      on1B = last.on1B;
      on2B = last.on2B;
      on3B = last.on3B;
      visitorInningRuns = List.from(last.visitorInningRuns);
      homeInningRuns = List.from(last.homeInningRuns);
      visitorHits = last.visitorHits;
      homeHits = last.homeHits;
      visitorErrors = last.visitorErrors;
      homeErrors = last.homeErrors;
      visitorLineupIndex = last.visitorLineupIndex;
      homeLineupIndex = last.homeLineupIndex;
      visitorLineup = last.visitorLineup.map((p) => p.copy()).toList();
      homeLineup = last.homeLineup.map((p) => p.copy()).toList();
      visitorPitcher = last.visitorPitcher.copy();
      homePitcher = last.homePitcher.copy();
      playsLog.clear();
      playsLog.addAll(last.plays);
    });
  }

  void _resetCount() {
    balls = 0;
    strikes = 0;
  }

  void _nextBatter() {
    if (isTopInning) {
      visitorLineupIndex = (visitorLineupIndex + 1) % visitorLineup.length;
    } else {
      homeLineupIndex = (homeLineupIndex + 1) % homeLineup.length;
    }
  }

  void _nextHalfInning() {
    _resetCount();
    on1B = false;
    on2B = false;
    on3B = false;
    outs = 0;

    if (isTopInning) {
      isTopInning = false;
      while (homeInningRuns.length < inning) {
        homeInningRuns.add(null);
      }
      homeInningRuns[inning - 1] ??= 0;
    } else {
      isTopInning = true;
      inning++;
      while (visitorInningRuns.length < inning) {
        visitorInningRuns.add(null);
      }
      while (homeInningRuns.length < inning) {
        homeInningRuns.add(null);
      }
      visitorInningRuns[inning - 1] = 0;
    }
  }

  void _addRunsToCurrentInning(int runs) {
    if (runs <= 0) return;
    activePitcher.runsAllowed += runs; // Se le cargan al lanzador en la loma
    final idx = inning - 1;
    if (isTopInning) {
      while (visitorInningRuns.length <= idx) visitorInningRuns.add(null);
      visitorInningRuns[idx] = (visitorInningRuns[idx] ?? 0) + runs;
    } else {
      while (homeInningRuns.length <= idx) homeInningRuns.add(null);
      homeInningRuns[idx] = (homeInningRuns[idx] ?? 0) + runs;
    }
  }

  // MODAL AL TOCAR EL PITCHER
  void _showPitcherDetailsModal() {
    final p = activePitcher;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF16202C),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.all(20),
          height: 360,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const CircleAvatar(backgroundColor: Colors.amber, radius: 18, child: Icon(Icons.sports, color: Colors.black, size: 20)),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text("${p.name} #${p.number}", style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                          Text("Lanzador de ${p.teamName}", style: const TextStyle(color: Colors.white60, fontSize: 12)),
                        ],
                      ),
                    ],
                  ),
                  IconButton(icon: const Icon(Icons.close, color: Colors.white70), onPressed: () => Navigator.pop(ctx)),
                ],
              ),
              const Divider(color: Colors.white24, height: 24),
              const Text("ESTADÍSTICAS DEL DÍA:", style: TextStyle(color: Colors.amber, fontSize: 12, fontWeight: FontWeight.bold)),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _statTile("IP (Entradas)", p.ip, Colors.amberAccent),
                  _statTile("K (Ponches)", "${p.strikeouts}", Colors.redAccent),
                  _statTile("BB (Boletos)", "${p.walks}", Colors.tealAccent),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _statTile("H (Hits)", "${p.hitsAllowed}", Colors.blueAccent),
                  _statTile("C (Carreras)", "${p.runsAllowed}", Colors.orangeAccent),
                  _statTile("Outs Hechos", "${p.outsRecorded}", Colors.white70),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  // MODAL AL TOCAR EL BATEADOR
  void _showBatterDetailsModal() {
    final b = currentBatter;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF16202C),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.all(20),
          height: 420,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const CircleAvatar(backgroundColor: Colors.blueAccent, radius: 18, child: Icon(Icons.sports_baseball, color: Colors.white, size: 20)),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text("${b.name} #${b.number}", style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                          Text(isTopInning ? visitorName : homeName, style: const TextStyle(color: Colors.white60, fontSize: 12)),
                        ],
                      ),
                    ],
                  ),
                  IconButton(icon: const Icon(Icons.close, color: Colors.white70), onPressed: () => Navigator.pop(ctx)),
                ],
              ),
              const Divider(color: Colors.white24, height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _statTile("Turnos (AB)", "${b.ab}", Colors.white),
                  _statTile("Hits (H)", "${b.hits}", Colors.greenAccent),
                  _statTile("BB (Bolas)", "${b.bb}", Colors.tealAccent),
                  _statTile("PROMEDIO", b.battingAverage, Colors.amberAccent),
                ],
              ),
              const Divider(color: Colors.white24, height: 24),
              const Text("TURNO POR TURNO EN ESTE JUEGO:", style: TextStyle(color: Colors.amber, fontSize: 12, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Expanded(
                child: b.gameLog.isEmpty
                    ? const Center(child: Text("Aún no ha completado su primer turno.", style: TextStyle(color: Colors.white38, fontSize: 12)))
                    : ListView.builder(
                        itemCount: b.gameLog.length,
                        itemBuilder: (ctx, i) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(4)),
                                  child: Text("${i + 1}° Turno", style: const TextStyle(color: Colors.amber, fontSize: 11, fontWeight: FontWeight.bold)),
                                ),
                                const SizedBox(width: 10),
                                Expanded(child: Text(b.gameLog[i], style: const TextStyle(color: Colors.white70, fontSize: 12))),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _statTile(String label, String value, Color color) {
    return Container(
      width: 95,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(8)),
      child: Column(
        children: [
          Text(label, style: const TextStyle(color: Colors.white54, fontSize: 9, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }

  // ACCIÓN: BASE POR BOLAS (BB)
  void _recordWalk() {
    final batter = widget.liveSnapshot == null ||
            _lastLineupRefreshVersion == _currentLiveSnapshot?.version
        ? currentBatter
        : SwlScorePlayer(name: 'Bateador por sincronizar', number: '-');
    final pitcher = widget.liveSnapshot == null
        ? activePitcher
        : SwlScorePitcher(name: 'Lanzador por sincronizar', number: '-',
            teamName: isTopInning ? homeName : visitorName);

    batter.bb++;
    pitcher.walks++; // Suma boleto al lanzador

    final String logDesc = "${inning}ra ${isTopInning ? 'Alta' : 'Baja'} · Base por Bolas (BB)";
    batter.gameLog.add(logDesc);

    playsLog.insert(0, SwlScorePlayRecord(
      inning: inning,
      isTopInning: isTopInning,
      description: "Recibió Base por Bolas (BB)",
      notation: "BB",
      batterName: "${batter.name} #${batter.number}",
    ));

    _resetCount();
    _nextBatter();

    if (on1B && on2B && on3B) {
      _addRunsToCurrentInning(1);
    } else if (on1B && on2B) {
      on3B = true;
    } else if (on1B) {
      on2B = true;
    }
    on1B = true;
  }

  // ACCIÓN: ERROR
  void _recordErrorByOpponent(String posCode, String posName) {
    _saveState();
    setState(() {
      final batter = currentBatter;
      batter.ab++;

      if (isTopInning) {
        homeErrors++;
      } else {
        visitorErrors++;
      }

      final String logDesc = "${inning}ra ${isTopInning ? 'Alta' : 'Baja'} · Llegó por Error del $posName (E$posCode)";
      batter.gameLog.add(logDesc);

      playsLog.insert(0, SwlScorePlayRecord(
        inning: inning,
        isTopInning: isTopInning,
        description: "Llegó a salvo por Error del $posName ($posCode)",
        notation: "E$posCode",
        batterName: "${batter.name} #${batter.number}",
      ));

      _resetCount();
      _nextBatter();

      if (on1B && on2B && on3B) {
        _addRunsToCurrentInning(1);
      } else if (on1B && on2B) {
        on3B = true;
      } else if (on1B) {
        on2B = true;
      }
      on1B = true;
    });
  }

  // ACCIÓN: OUT DETALLADO
  void _recordOutWithDetails(
    String notation,
    String description, {
    bool isSacrifice = false,
    bool isDoublePlay = false,
    bool isStrikeout = false,
  }) {
    _saveState();
    setState(() {
      final batter = currentBatter;
      final pitcher = activePitcher;

      if (!isSacrifice) {
        batter.ab++;
      }

      if (isStrikeout) {
        pitcher.strikeouts++; // Ponche sumado al lanzador
      }

      final String logDesc = "${inning}ra ${isTopInning ? 'Alta' : 'Baja'} · $description ($notation)";
      batter.gameLog.add(logDesc);

      playsLog.insert(0, SwlScorePlayRecord(
        inning: inning,
        isTopInning: isTopInning,
        description: description,
        notation: notation,
        batterName: "${batter.name} #${batter.number}",
      ));

      _resetCount();
      _nextBatter();

      if (isSacrifice && on3B) {
        _addRunsToCurrentInning(1);
        on3B = false;
      }

      if (isDoublePlay) {
        pitcher.outsRecorded += 2; // El pitcher suma 2 outs
        if (on1B) on1B = false;
        else if (on2B) on2B = false;
        else if (on3B) on3B = false;

        if (outs + 2 >= 3) {
          _nextHalfInning();
        } else {
          outs += 2;
        }
      } else {
        pitcher.outsRecorded += 1; // El pitcher suma 1 out
        if (outs < 2) {
          outs++;
        } else {
          _nextHalfInning();
        }
      }
    });
  }

  // ACCIÓN: HIT
  void recordHit(String type, String desc) {
    _saveState();
    setState(() {
      final batter = currentBatter;
      final pitcher = activePitcher;

      batter.ab++;
      batter.hits++;
      pitcher.hitsAllowed++; // El pitcher permite un hit

      if (isTopInning) {
        visitorHits++;
      } else {
        homeHits++;
      }

      final String logDesc = "${inning}ra ${isTopInning ? 'Alta' : 'Baja'} · Conectó $desc ($type)";
      batter.gameLog.add(logDesc);

      playsLog.insert(0, SwlScorePlayRecord(
        inning: inning,
        isTopInning: isTopInning,
        description: desc,
        notation: type,
        batterName: "${batter.name} #${batter.number}",
      ));

      _resetCount();
      _nextBatter();

      int runsScored = 0;
      if (type == "H") {
        if (on3B) { runsScored++; on3B = false; }
        if (on2B) { on3B = true; on2B = false; }
        if (on1B) { on2B = true; }
        on1B = true;
      } else if (type == "H2") {
        if (on3B) { runsScored++; on3B = false; }
        if (on2B) { runsScored++; }
        if (on1B) { on3B = true; on1B = false; }
        on2B = true;
      } else if (type == "H3") {
        if (on3B) runsScored++;
        if (on2B) runsScored++;
        if (on1B) runsScored++;
        on1B = false;
        on2B = false;
        on3B = true;
      } else if (type == "HR") {
        runsScored = 1;
        if (on1B) runsScored++;
        if (on2B) runsScored++;
        if (on3B) runsScored++;
        on1B = false;
        on2B = false;
        on3B = false;
      }

      _addRunsToCurrentInning(runsScored);
    });
  }

  void _openRunnerActionModal(int base) {
    final String baseName = base == 1 ? "1ra Base" : (base == 2 ? "2da Base" : "3ra Base");

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF16202C),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.all(16),
          height: 380,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text("CORREDOR EN $baseName", style: const TextStyle(color: Colors.amber, fontSize: 16, fontWeight: FontWeight.bold)),
                  IconButton(icon: const Icon(Icons.close, color: Colors.white70), onPressed: () => Navigator.pop(ctx)),
                ],
              ),
              const Text("¿Qué ocurrió con este corredor?", style: TextStyle(color: Colors.white60, fontSize: 12)),
              const SizedBox(height: 14),
              const Text("OUT EN LAS BASES (SUMA OUT Y QUITA CORREDOR):", style: TextStyle(color: Colors.redAccent, fontSize: 11, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), padding: const EdgeInsets.symmetric(vertical: 12)),
                      icon: const Icon(Icons.cancel, color: Colors.white, size: 18),
                      label: const Text("Out Robando (CS)", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _recordBaseOut(base, "CS", "Out Robando en $baseName (CS)");
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade900, padding: const EdgeInsets.symmetric(vertical: 12)),
                      icon: const Icon(Icons.flash_on, color: Colors.white, size: 18),
                      label: const Text("Sorprendido / Viraje", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _recordBaseOut(base, "PO", "Sorprendido en $baseName por viraje (PO)");
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text("AVANCES Y CARRERAS:", style: TextStyle(color: Colors.greenAccent, fontSize: 11, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (base < 3)
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), padding: const EdgeInsets.symmetric(vertical: 12)),
                        icon: const Icon(Icons.directions_run, color: Colors.white, size: 18),
                        label: Text("Robó ${base == 1 ? '2da (SB)' : '3ra (SB)'}", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _advanceRunner(base, isSteal: true);
                        },
                      ),
                    ),
                  if (base < 3) const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), padding: const EdgeInsets.symmetric(vertical: 12)),
                      icon: const Icon(Icons.sports_baseball, color: Colors.white, size: 18),
                      label: const Text("Anotó Carrera", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _scoreRunner(base);
                      },
                    ),
                  ),
                ],
              ),
              const Divider(color: Colors.white24, height: 24),
              Center(
                child: TextButton.icon(
                  icon: const Icon(Icons.delete_outline, color: Colors.white54, size: 18),
                  label: const Text("Solo quitar corredor (Error de dedo / Sin out)", style: TextStyle(color: Colors.white70, fontSize: 12)),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _saveState();
                    setState(() {
                      if (base == 1) on1B = false;
                      if (base == 2) on2B = false;
                      if (base == 3) on3B = false;
                    });
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _recordBaseOut(int base, String notation, String description) {
    _saveState();
    setState(() {
      activePitcher.outsRecorded += 1;
      if (base == 1) on1B = false;
      if (base == 2) on2B = false;
      if (base == 3) on3B = false;

      playsLog.insert(0, SwlScorePlayRecord(
        inning: inning,
        isTopInning: isTopInning,
        description: description,
        notation: notation,
        batterName: "Corredor en base",
      ));

      if (outs < 2) {
        outs++;
      } else {
        _nextHalfInning();
      }
    });
  }

  void _advanceRunner(int base, {bool isSteal = false}) {
    _saveState();
    setState(() {
      if (base == 1) { on1B = false; on2B = true; }
      else if (base == 2) { on2B = false; on3B = true; }

      playsLog.insert(0, SwlScorePlayRecord(
        inning: inning,
        isTopInning: isTopInning,
        description: isSteal ? "Robó base con éxito" : "Avanzó de base",
        notation: "SB",
        batterName: "Corredor en base",
      ));
    });
  }

  void _scoreRunner(int base) {
    _saveState();
    setState(() {
      if (base == 1) on1B = false;
      if (base == 2) on2B = false;
      if (base == 3) on3B = false;

      _addRunsToCurrentInning(1);

      playsLog.insert(0, SwlScorePlayRecord(
        inning: inning,
        isTopInning: isTopInning,
        description: "Anotó carrera en jugada de corrido",
        notation: "CARRERA",
        batterName: "Corredor en base",
      ));
    });
  }

  void _openBatazoSelector() {
    String? selectedFielder;
    final bool hasRunners = on1B || on2B || on3B;
    final bool canDoublePlay = hasRunners && outs < 2;
    final bool canSacrifice = on3B && outs < 2;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF16202C),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              padding: const EdgeInsets.all(16),
              height: 550,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text("REGISTRO DE BATAZO / JUGADA", style: TextStyle(color: Colors.amber, fontSize: 16, fontWeight: FontWeight.bold)),
                        IconButton(icon: const Icon(Icons.close, color: Colors.white70), onPressed: () => Navigator.pop(ctx)),
                      ],
                    ),

                    const Text("FALLO AL CAMPO (OUT DE 1 TOQUE):", style: TextStyle(color: Colors.white60, fontSize: 11, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _quickOutChip(ctx, "Fallo al 8 (Center)", "F8"),
                        _quickOutChip(ctx, "Fallo al 7 (Left)", "F7"),
                        _quickOutChip(ctx, "Fallo al 9 (Right)", "F9"),
                        _quickOutChip(ctx, "Fallo al 3 (1B)", "F3"),
                        _quickOutChip(ctx, "Fallo al 4 (2B)", "F4"),
                        _quickOutChip(ctx, "Fallo al 5 (3B)", "F5"),
                        _quickOutChip(ctx, "Fallo al 6 (Siore)", "F6"),
                      ],
                    ),

                    if (canDoublePlay || canSacrifice) ...[
                      const SizedBox(height: 10),
                      const Text("JUGADAS ESPECIALES:", style: TextStyle(color: Colors.amberAccent, fontSize: 11, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        children: [
                          if (canDoublePlay)
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
                              onPressed: () {
                                Navigator.pop(ctx);
                                _recordOutWithDetails("DP", "Doble Play", isDoublePlay: true);
                              },
                              child: const Text("Doble Play (DP)", style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                            ),
                          if (canSacrifice)
                            _quickOutChip(ctx, "SF8 (Sacrificio al 8)", "SF8", isSac: true),
                        ],
                      ),
                    ],

                    const SizedBox(height: 14),

                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade900.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.orange.shade800),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.warning_amber_rounded, color: Colors.orangeAccent, size: 18),
                              const SizedBox(width: 6),
                              Text(
                                "ERROR (SE LE CARGA AL CONTRARIO: ${isTopInning ? homeName.toUpperCase() : visitorName.toUpperCase()}):",
                                style: const TextStyle(color: Colors.orangeAccent, fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _errorChip(ctx, "E5 (3ra)", "5", "3ra Base"),
                              _errorChip(ctx, "E6 (Siore)", "6", "Campocorto"),
                              _errorChip(ctx, "E4 (2da)", "4", "Segunda Base"),
                              _errorChip(ctx, "E3 (1ra)", "3", "Primera Base"),
                              _errorChip(ctx, "E1 (Picher)", "1", "Lanzador"),
                              _errorChip(ctx, "E2 (Quech)", "2", "Receptor"),
                              _errorChip(ctx, "E7 (Left)", "7", "Left Field"),
                              _errorChip(ctx, "E8 (Center)", "8", "Center Field"),
                              _errorChip(ctx, "E9 (Right)", "9", "Right Field"),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const Divider(color: Colors.white24, height: 20),

                    const Text("ROLATA O TIRO A CUALQUIER BASE (2 TOQUES):", style: TextStyle(color: Colors.amberAccent, fontSize: 11, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),

                    Text(
                      selectedFielder == null ? "1️⃣ Toca quién fildeó la pelota:" : "Pelota fildeada por: $selectedFielder",
                      style: TextStyle(color: selectedFielder == null ? Colors.white70 : Colors.greenAccent, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        _fielderBtn("1", "1", selectedFielder, (val) => setModalState(() => selectedFielder = val)),
                        const SizedBox(width: 4),
                        _fielderBtn("5", "5", selectedFielder, (val) => setModalState(() => selectedFielder = val)),
                        const SizedBox(width: 4),
                        _fielderBtn("6", "6", selectedFielder, (val) => setModalState(() => selectedFielder = val)),
                        const SizedBox(width: 4),
                        _fielderBtn("4", "4", selectedFielder, (val) => setModalState(() => selectedFielder = val)),
                        const SizedBox(width: 4),
                        _fielderBtn("3", "3", selectedFielder, (val) => setModalState(() => selectedFielder = val)),
                      ],
                    ),

                    const SizedBox(height: 10),

                    Text(
                      selectedFielder == null ? "2️⃣ Luego elige a dónde tiró:" : "2️⃣ ¿A qué base tiró el $selectedFielder?:",
                      style: TextStyle(color: selectedFielder != null ? Colors.amber : Colors.white30, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _targetBaseBtn(ctx, "A Home (2)", "2", "Tiro a Home", selectedFielder),
                        _targetBaseBtn(ctx, "A 1ra (3)", "3", "Tiro a Primera", selectedFielder),
                        _targetBaseBtn(ctx, "A 2da (4)", "4", "Tiro a Segunda", selectedFielder),
                        _targetBaseBtn(ctx, "A 2da (6)", "6", "Tiro a Segunda vía Siore", selectedFielder),
                        _targetBaseBtn(ctx, "A 3ra (5)", "5", "Tiro a Tercera", selectedFielder),
                        _targetBaseBtn(ctx, "Pisa base (Solo)", "U", "Out sin asistencia (Pisó la base)", selectedFielder),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _errorChip(BuildContext ctx, String label, String posCode, String posName) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(backgroundColor: Colors.orange.shade800, padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6)),
      onPressed: () {
        Navigator.pop(ctx);
        _recordErrorByOpponent(posCode, posName);
      },
      child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
    );
  }

  Widget _quickOutChip(BuildContext ctx, String label, String not, {bool isSac = false}) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(backgroundColor: isSac ? const Color(0xFF059669) : const Color(0xFF334155), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6)),
      onPressed: () {
        Navigator.pop(ctx);
        _recordOutWithDetails(not, label, isSacrifice: isSac);
      },
      child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 12)),
    );
  }

  Widget _fielderBtn(String label, String code, String? selected, Function(String) onSelect) {
    final isSelected = selected == code;
    return Expanded(
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: isSelected ? Colors.amber : const Color(0xFF0F172A),
          foregroundColor: isSelected ? Colors.black : Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 8),
          side: BorderSide(color: isSelected ? Colors.amber : Colors.white24),
        ),
        onPressed: () => onSelect(code),
        child: Text(code, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _targetBaseBtn(BuildContext ctx, String label, String baseCode, String desc, String? selectedFielder) {
    final isEnabled = selectedFielder != null;
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: isEnabled ? const Color(0xFF2563EB) : Colors.white10,
        foregroundColor: isEnabled ? Colors.white : Colors.white24,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      ),
      onPressed: !isEnabled ? null : () {
        Navigator.pop(ctx);
        String finalNotation = baseCode == "U" ? "${selectedFielder}U" : "$selectedFielder-$baseCode";
        String finalDesc = baseCode == "U" ? "Rolata al $selectedFielder (Pisa la base)" : "Rolata del $selectedFielder · $desc ($finalNotation)";
        _recordOutWithDetails(finalNotation, finalDesc);
      },
      child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final syncedBatter = _lastLineupRefreshVersion == _currentLiveSnapshot?.version &&
        (isTopInning ? _awayBatterConfirmed : _homeBatterConfirmed) &&
        currentBatter.playerId != null;
    final batter = widget.liveSnapshot == null || syncedBatter
        ? currentBatter
        : SwlScorePlayer(name: 'Bateador por sincronizar', number: '-');
    final pitcher = activePitcher;
    final watching = widget.spectator != null;
    final favoriteAtBat = watching && syncedBatter && _isFavoritePlayer(batter.playerId);
    final scoreboard = Scaffold(
      backgroundColor: const Color(0xFF0B1118),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16202C),
        elevation: 0,
        title: Text(widget.liveSnapshot == null ? '⚾ PIZARRA · PRUEBA LOCAL' :
            switch (_currentLiveSnapshot?.status ?? widget.liveSnapshot?.status) {
              'OFFICIAL' => '⚾ RESULTADO OFICIAL',
              'FINAL' => '⚾ PARTIDO FINALIZADO',
              'CANCELLED' => '⚾ PARTIDO CANCELADO',
              'IN_PROGRESS' => '⚾ PIZARRA · EN VIVO',
              _ => '⚾ PIZARRA DEL PARTIDO',
            }, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        actions: [
          if (widget.liveSnapshot != null && !watching)
            IconButton(tooltip: 'Actualizar pizarra', icon: const Icon(Icons.refresh, size: 20),
              onPressed: () async {
                _eventReads.clear();
                // Primero actualizar la versión del partido. Esa lectura ya
                // coordina la alineación; luego recuperar el historial.
                await _refreshLiveScore(forceLineups: true);
                if (!mounted) return;
                await _refreshLiveHistory();
                if (!mounted) return;
                try {
                  await widget.onLiveRefresh?.call();
                  if (mounted) setState(() => _liveActionError = null);
                } catch (error) {
                  if (mounted) setState(() => _liveActionError = '$error');
                }
              }),
          if (!watching && (widget.onLiveSubstitute != null || widget.onLivePitcher != null ||
              widget.onLiveSwapFielders != null))
            PopupMenuButton<String>(
              tooltip: 'Cambios de jugadores',
              icon: const Icon(Icons.swap_horiz, color: Colors.amber),
              onSelected: (item) {
                if (_liveActionInFlight) return;
                switch (item) {
                  case 'batter':
                    widget.onLiveSubstitute?.call();
                  case 'pitcher':
                    widget.onLivePitcher?.call();
                  case 'fielders':
                    widget.onLiveSwapFielders?.call();
                }
              },
              itemBuilder: (_) => [
                if (widget.onLiveSubstitute != null)
                  const PopupMenuItem(value: 'batter', child: Text('Sustituir bateador')),
                if (widget.onLivePitcher != null)
                  const PopupMenuItem(value: 'pitcher', child: Text('Cambiar pitcher')),
                if (widget.onLiveSwapFielders != null)
                  const PopupMenuItem(value: 'fielders', child: Text('Intercambiar posiciones defensivas')),
              ],
            ),
          if (!watching && widget.onLiveLineups != null)
            IconButton(
              tooltip: 'Alineaciones',
              onPressed: widget.onLiveLineups,
              icon: const Icon(Icons.format_list_numbered, color: Colors.amber),
            ),
          if (!watching && widget.liveSnapshot != null)
            IconButton(tooltip: 'Fichas de peloteros',
              onPressed: _showManagerPlayerDirectory,
              icon: const Icon(Icons.badge_outlined, color: Colors.amber)),
          if (!watching && widget.onLiveDetails != null)
            IconButton(
              tooltip: 'Box Score',
              onPressed: widget.onLiveDetails,
              icon: const Icon(Icons.analytics_outlined, color: Colors.amber),
            ),
          if (widget.liveSnapshot == null) PopupMenuButton<String>(
            tooltip: 'Sustituciones',
            icon: const Icon(Icons.swap_horiz, color: Colors.amber),
            onSelected: (value) => _substituteBatter(value == 'visitor'),
            itemBuilder: (_) => [
              PopupMenuItem(value: 'visitor', child: Text('Sustituir · $visitorName')),
              PopupMenuItem(value: 'home', child: Text('Sustituir · $homeName')),
            ],
          ),
          if (widget.liveSnapshot == null) PopupMenuButton<String>(
            tooltip: 'Configurar alineaciones',
            icon: const Icon(Icons.groups, color: Colors.amber),
            onSelected: (value) => _editLineup(value == 'visitor'),
            itemBuilder: (_) => [
              PopupMenuItem(value: 'visitor', child: Text('Alineación · $visitorName')),
              PopupMenuItem(value: 'home', child: Text('Alineación · $homeName')),
            ],
          ),
          if (widget.liveSnapshot == null) IconButton(
            icon: const Icon(Icons.undo, color: Colors.amber, size: 26),
            tooltip: "Deshacer",
            onPressed: _history.isEmpty ? null : _undo,
          ),
          if (widget.liveSnapshot == null)
            IconButton(
              icon: const Icon(Icons.redo, color: Colors.amber, size: 26),
              tooltip: 'Rehacer',
              onPressed: _redoHistory.isEmpty ? null : _redo,
            ),
        ],
      ),
      body: SafeArea(
        child: CustomScrollView(
          key: const ValueKey('swl-scoreboard-scroll'),
          primary: false,
          slivers: [
            SliverToBoxAdapter(child: Column(children: [
            Padding(
              padding: const EdgeInsets.all(6),
              child: Text(widget.liveSnapshot == null ? 'PIN: ${widget.gamePin} · SOLO DEMOSTRACIÓN LOCAL · SIN SINCRONIZACIÓN' : 'PIN: ${widget.gamePin} · ${watching || widget.onLiveAction == null ? 'SOLO LECTURA' : 'ANOTACIÓN POR EQUIPO'}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.orangeAccent, fontSize: 10, fontWeight: FontWeight.bold)),
            ),
            _buildMlbLineScore(),
            if (!watching || widget.spectator!.detailed) _buildCountAndBases()
            else const Padding(padding: EdgeInsets.all(8),
              child: Text('Conteo y bases no disponibles para consulta.')),
            if (watching)
              Text(switch (_currentLiveSnapshot?.status) {
                'OFFICIAL' => 'Resultado oficial',
                'FINAL' => 'Final · pendiente de oficializar',
                'IN_PROGRESS' => 'En vivo',
                _ => 'Partido',
              }),

            // BARRA INTERACTIVA: DUELO BATEADOR VS PITCHER (AMBOS CON CLIC)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: Row(
                children: [
                  // 1. TARJETA CLICKEABLE DEL BATEADOR
                  Expanded(
                    flex: 6,
                    child: InkWell(
                      onTap: widget.liveSnapshot == null ? _showBatterDetailsModal : !syncedBatter ? null :
                          () => _showLivePlayerStats(batter.name,
                            'AB ${batter.ab} · H ${batter.hits} · RBI ${batter.rbi} · SF ${batter.sacrifices} · BB ${batter.bb}', playerId: batter.playerId, teamLogo: isTopInning ? widget.awayLogo : widget.homeLogo),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF16202C),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: favoriteAtBat ? Colors.amber : Colors.blueGrey.shade800),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(favoriteAtBat ? Icons.star : Icons.sports_baseball,
                                  color: Colors.amber, size: 14,
                                  semanticLabel: favoriteAtBat ? 'Pelotero favorito al bate' : null),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    "${batter.name} #${batter.number}",
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                                  ),
                                ),
                                const Icon(Icons.info_outline, color: Colors.white38, size: 13),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              widget.liveSnapshot == null || syncedBatter
                                  ? "de ${batter.ab}-${batter.hits} (${batter.battingAverage})"
                                  : (_lineupLoadError ?? "Estadísticas individuales pendientes de sincronización"),
                              style: const TextStyle(color: Colors.amberAccent, fontWeight: FontWeight.w900, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(width: 6),

                  // 2. TARJETA CLICKEABLE DEL PITCHER EN LA LOMA
                  Expanded(
                    flex: 5,
                    child: InkWell(
                      onTap: widget.liveSnapshot == null ? _showPitcherDetailsModal :
                          () => _showLivePlayerStats(pitcher.name,
                           _pitchingConfirmed ? '${pitcher.ip} IP · ${pitcher.strikeouts} K · ${pitcher.walks} BB · ${pitcher.hitsAllowed} H\n${pitcher.pitchLine ?? 'Pitcheos sin datos'}' :
                              'Faltan datos de pitcheo de este partido.',
                           playerId: _lastLineupRefreshVersion == _currentLiveSnapshot?.version ? pitcher.playerId : null, teamLogo: isTopInning ? widget.homeLogo : widget.awayLogo),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF16202C),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.blueGrey.shade800),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.sports, color: Colors.amber, size: 14),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    "P: ${pitcher.name}",
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                                  ),
                                ),
                                const Icon(Icons.info_outline, color: Colors.white38, size: 13),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              widget.liveSnapshot == null || (_pitchingConfirmed && pitcher.name != "Lanzador por confirmar")
                                  ? "${pitcher.ip} IP · ${pitcher.strikeouts} K"
                                  : "— IP · — K",
                              style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.w900, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            if (!watching) _buildMainButtons(),
            if (watching && _currentLiveSnapshot?.status == 'CANCELLED')
              const Text('Partido cancelado por ambos mánagers'),
            if (watching) _spectatorTabs(),

            const SizedBox(height: 4),

            ])),
            SliverLayoutBuilder(builder: (context, constraints) {
              // Reserve room for the history header, a scrollable viewport and
              // the banner. If controls use more space, scroll the scoreboard
              // rather than compressing this panel below its usable height.
              final remaining = constraints.viewportMainAxisExtent -
                  constraints.precedingScrollExtent;
              final minimum = MediaQuery.textScalerOf(context).scale(230);
              return SliverToBoxAdapter(child: SizedBox(
                height: remaining >= minimum ? remaining : minimum,
                child: Column(children: [
                  Expanded(child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onHorizontalDragEnd: !watching ? null : (details) {
                      final velocity = details.primaryVelocity ?? 0;
                      if (velocity.abs() < 300) return;
                      final next = _spectatorSection + (velocity < 0 ? 1 : -1);
                      if (next >= 0 && next < 3) _selectSpectatorSection(next);
                    },
                    child: watching && _spectatorSection != 0
                        ? PageStorage(bucket: _spectatorGroups,
                            child: _spectatorSection == 1 ? _spectatorLineups() : _spectatorStatistics())
                        : Container(
                margin: const EdgeInsets.all(10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF16202C),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.blueGrey.shade800),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!watching) const Text("HISTORIAL JUGADA A JUGADA:", style: TextStyle(color: Colors.amber, fontSize: 11, fontWeight: FontWeight.bold)),
                    const Divider(color: Colors.white24, height: 10),
                    if (_historyReadError case final String message)
                      Text(message, style: const TextStyle(color: Colors.orangeAccent, fontSize: 11)),
                    Expanded(
                      child: playsLog.isEmpty
                          ? const Center(child: Text("Esperando primera jugada...", style: TextStyle(color: Colors.white38, fontSize: 13)))
                          : SwlPlayHistoryList(
                              plays: playsLog,
                              awayTeam: visitorName,
                              homeTeam: homeName,
                              awayLogo: widget.awayLogo,
                              homeLogo: widget.homeLogo,
                              controller: widget.liveSnapshot == null ? null : _historyScroll,
                              favorite: watching ? _isFavoritePlayer : null,
                              onPlayerTap: widget.liveSnapshot == null ? null : (play) =>
                                  _showLivePlayerStats(play.batterName, play.description, playerId: play.batterId),
                            ),
                    ),
                  ],
                ),
              ))),
              if (widget.liveSnapshot case final snapshot?)
                SwlAdBanner(
                  readOnly: watching,
                  publicCampaigns: watching,
                  scopes: {'team': {snapshot.homeTeamId, snapshot.awayTeamId}},
                ),
                  ]),
              ));
            }),
          ],
        ),
      ),
    );
    return scoreboard;
  }

  bool _isFavoritePlayer(String? id) =>
      id != null && (widget.spectator?.isFavorite('player:$id') ?? false);

  void _selectSpectatorSection(int index) {
    if (_spectatorSection == index) return;
    setState(() {
      _spectatorGroups = PageStorageBucket();
      _spectatorSection = index;
    });
  }

  Widget _spectatorTabs() => Wrap(
    spacing: 6,
    children: [
      for (final (index, label) in ['Jugadas', 'Alineaciones', 'Estadísticas'].indexed)
        ChoiceChip(label: Text(label), selected: _spectatorSection == index,
          onSelected: (_) => _selectSpectatorSection(index)),
    ],
  );

  Widget _spectatorStar(String key, String name) {
    final view = widget.spectator!;
    final toggle = view.toggleFavorite;
    if (toggle == null) return const SizedBox.shrink();
    final selected = view.isFavorite(key);
    return IconButton(
      tooltip: selected ? 'Quitar de favoritos' : 'Añadir a favoritos',
      icon: Icon(selected ? Icons.star : Icons.star_border, color: Colors.amber),
      onPressed: () => toggle(key, name),
    );
  }

  void _showManagerPlayerDirectory() {
    final live = _currentLiveSnapshot;
    if (live == null) return;
    final confirmed = _lastLineupRefreshVersion == live.version;
    showModalBottomSheet<void>(context: context, isScrollControlled: true,
      showDragHandle: true, builder: (sheetContext) => SafeArea(
        child: FractionallySizedBox(heightFactor: .75, child: ListView(
          padding: const EdgeInsets.all(16), children: [
            Text('Fichas de peloteros', style: Theme.of(sheetContext).textTheme.titleLarge),
            if (!confirmed) const ListTile(title: Text('Actualiza la pizarra para confirmar las alineaciones.')),
            if (confirmed)
              for (final (name, logo, players) in [
                (visitorName, widget.awayLogo, visitorLineup),
                (homeName, widget.homeLogo, homeLineup),
              ]) ...[
                ListTile(leading: SwlTeamBadge(url: logo, size: 32), title: Text(name)),
                for (final player in players)
                  if (player.playerId != null)
                    ListTile(title: Text(player.name),
                      subtitle: Text('Posición: ${player.defensivePosition}'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _showLivePlayerStats(player.name,
                          'Posición: ${player.defensivePosition} · $name',
                          playerId: player.playerId, teamLogo: logo);
                      }),
              ],
          ],
        )),
      ));
  }

  Widget _spectatorLineups() {
    final view = widget.spectator!;
    final live = _currentLiveSnapshot!;
    final id = _spectatorHome ? live.homeTeamId : live.awayTeamId;
    final name = _spectatorHome ? homeName : visitorName;
    final publicRows = swlRows(view.publicGame['lineups']).where((row) => row['team_id']?.toString() == id).toList();
    final confirmed = (_spectatorHome ? homeLineup : visitorLineup)
        .where((player) => player.playerId != null).toList();
    final rows = confirmed.isNotEmpty && _lastLineupRefreshVersion == live.version ? [
      for (final (index, player) in confirmed.indexed) {
        'id': player.playerId, 'order': index + 1, 'name': player.name,
        'number': player.number, 'position': player.defensivePosition,
      },
    ] : publicRows;
    final source = _fanSource;
    final players = source == null ? const <String, Map<String, dynamic>>{} : swlFanGamePlayers(source);
    final pitchers = source == null ? const <String>[] : swlFanPitcherOrder(source, id);
    final active = (_spectatorHome ? homePitcher : visitorPitcher).playerId;
    bool publicProfile(Object? id) => id is String &&
        (source == null || players[id]?['public_profile'] == true);
    return Column(children: [
      Wrap(spacing: 6, children: [
        for (final (home, label, logo) in [
          (false, visitorName, widget.awayLogo), (true, homeName, widget.homeLogo),
        ])
          ChoiceChip(label: Text(label, overflow: TextOverflow.ellipsis),
            avatar: SwlTeamBadge(url: logo, size: 20), selected: _spectatorHome == home,
            onSelected: (_) => setState(() => _spectatorHome = home)),
      ]),
      Expanded(child: ListView(children: [
        if (id.isNotEmpty)
          ListTile(dense: true, title: Text(name), trailing: _spectatorStar('team:$id', name)),
        SwlCollapsibleSection(title: 'Orden al bate', storageId: 'fan-batting-order-$id', children: [
        if (rows.isEmpty) const ListTile(title: Text('Alineación pública no disponible.')),
        for (final row in rows)
          ListTile(dense: true,
            title: Text("${row['order']}. ${row['name']}"),
            onTap: publicProfile(row['id']) ? () => _showLivePlayerStats(
              '#${row['number'] ?? '-'} · ${row['name']}',
              'Posición: ${row['position'] ?? '—'} · $name',
              playerId: row['id'] as String, teamLogo: _spectatorHome ? widget.homeLogo : widget.awayLogo) : null,
            subtitle: Text([
              if (row['number'] != null && row['number'] != '-') "#${row['number']}",
              if (row['position'] != null && row['position'] != 'SIN') "${row['position']}"
              else 'Sin posición defensiva publicada',
            ].join(' · ')),
            trailing: !publicProfile(row['id']) ? null :
                _spectatorStar("player:${row['id']}", row['name'].toString())),
        ]),
        if (pitchers.isNotEmpty)
          SwlCollapsibleSection(title: 'Lanzadores', storageId: 'fan-pitchers-$id', children: [
        for (final (index, pitcher) in pitchers.indexed)
          ListTile(
            dense: true,
            title: Text(swlFanPlayerName(players[pitcher], 'Lanzador con ficha reservada')),
            subtitle: Text([index == 0 ? 'Abridor' : 'Relevista',
              if (pitcher == active) 'Activo'].join(' · ')),
            onTap: !publicProfile(pitcher) ? null : () => _showLivePlayerStats(
              swlFanPlayerName(players[pitcher], 'Lanzador'), 'Lanzador · $name', playerId: pitcher),
            trailing: !publicProfile(pitcher) ? null :
                _spectatorStar('player:$pitcher', swlFanPlayerName(players[pitcher], 'Lanzador')),
          ),
          ]),
      ])),
    ]);
  }

  Widget _spectatorStatistics() {
    final game = widget.spectator!.publicGame;
    final batting = swlRows(game['batting']);
    final pitching = swlRows(game['pitching']);
    String name(String id) {
      final row = _historyPlayers[id];
      final historyName = '${row?['first_name'] ?? ''} ${row?['last_name'] ?? ''}'.trim();
      final name = _spectatorNames[id] ?? historyName;
      return name.isEmpty ? 'Pelotero' : name;
    }
    return ListView(children: [
      if (_currentLiveSnapshot case final snapshot? when
          const {'IN_PROGRESS', 'FINAL', 'OFFICIAL'}.contains(snapshot.status))
        ListTile(
          leading: const Icon(Icons.table_chart_outlined),
          title: const Text('Box Score'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => SwlGameDetailPage(
              gameId: snapshot.gameId,
              boxScore: true,
              spectator: true,
              teamName: (id) => id == snapshot.homeTeamId ? homeName : visitorName,
              teamLogo: (id) => id == snapshot.homeTeamId ? widget.homeLogo : widget.awayLogo,
            ),
          )),
        ),
      if (batting.isNotEmpty || _spectatorBatting.isNotEmpty)
        SwlCollapsibleSection(title: 'Bateo', children: [
      if (batting.isNotEmpty)
        for (final row in batting)
          ListTile(dense: true, title: Text(row['name']?.toString() ?? 'Pelotero'),
            subtitle: Text("AB ${row['ab'] ?? '—'} · H ${row['h'] ?? '—'} · BB ${row['bb'] ?? '—'} · RBI ${row['rbi'] ?? '—'}"))
      else
        for (final entry in _spectatorBatting.entries)
          ListTile(dense: true, title: Text(name(entry.key)),
            subtitle: Text("AB ${entry.value['ab']} · H ${entry.value['hits']} · BB ${entry.value['bb']} · RBI ${entry.value['rbi']}")),
        ]),
      if (pitching.isNotEmpty || _spectatorPitching.isNotEmpty)
        SwlCollapsibleSection(title: 'Pitcheo', children: [
      if (pitching.isNotEmpty)
        for (final row in pitching)
          ListTile(dense: true, title: Text(row['name']?.toString() ?? 'Lanzador'),
            subtitle: Text("${row['outs'] is int ? '${(row['outs'] as int) ~/ 3}.${(row['outs'] as int) % 3}' : '—'} IP · ${row['k'] ?? '—'} K"))
      else
        for (final entry in _spectatorPitching.entries)
          ListTile(dense: true, title: Text(name(entry.key)),
            subtitle: Text('${entry.value.innings} IP · ${entry.value.strikeouts} K · ${entry.value.walks} BB · ${entry.value.hits} H')),
        ]),
      if (batting.isEmpty && pitching.isEmpty && _spectatorBatting.isEmpty && _spectatorPitching.isEmpty)
        const ListTile(title: Text('Aún no hay estadísticas individuales disponibles.')),
    ]);
  }

  Widget _buildMlbLineScore() {
    final int count = currentInningsCount;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF16202C),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.blueGrey.shade800),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 340),
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              TableRow(
                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Colors.white24))),
                children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                    child: Text("EQUIPO", style: TextStyle(color: Colors.white54, fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
                  for (int i = 1; i <= count; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Center(
                        child: Text(
                          "$i",
                          style: TextStyle(
                            color: inning == i ? Colors.amber : (i > 6 ? Colors.orangeAccent : Colors.white60),
                            fontWeight: inning == i ? FontWeight.bold : FontWeight.normal,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ),
                  const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Center(child: Text("C", style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 12)))),
                  const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Center(child: Text("H", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)))),
                  const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Center(child: Text("E", style: TextStyle(color: Colors.orangeAccent, fontWeight: FontWeight.bold, fontSize: 12)))),
                ],
              ),
              TableRow(
                decoration: BoxDecoration(color: isTopInning ? Colors.white.withOpacity(0.04) : Colors.transparent),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 6),
                    child: Row(
                      children: [
                        if (isTopInning) const Icon(Icons.arrow_right, color: Colors.amber, size: 14),
                        if (widget.awayLogo != null) SwlTeamBadge(url: widget.awayLogo, size: 18),
                        Text(visitorName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                      ],
                    ),
                  ),
                  for (int i = 0; i < count; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Center(
                        child: Text(
                          (i < visitorInningRuns.length && visitorInningRuns[i] != null) ? "${visitorInningRuns[i]}" : "-",
                          style: TextStyle(
                            color: (i < visitorInningRuns.length && visitorInningRuns[i] != null) ? Colors.white : Colors.white24,
                            fontWeight: (i < visitorInningRuns.length && visitorInningRuns[i] != null && visitorInningRuns[i]! > 0) ? FontWeight.bold : FontWeight.normal,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Center(child: Text("$visitorTotalRuns", style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.w900, fontSize: 13)))),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Center(child: Text("$visitorHits", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)))),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Center(child: Text("$visitorErrors", style: const TextStyle(color: Colors.orangeAccent, fontWeight: FontWeight.bold, fontSize: 12)))),
                ],
              ),
              TableRow(
                decoration: BoxDecoration(color: !isTopInning ? Colors.white.withOpacity(0.04) : Colors.transparent),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 6),
                    child: Row(
                      children: [
                        if (!isTopInning) const Icon(Icons.arrow_right, color: Colors.amber, size: 14),
                        if (widget.homeLogo != null) SwlTeamBadge(url: widget.homeLogo, size: 18),
                        Text(homeName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                      ],
                    ),
                  ),
                  for (int i = 0; i < count; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Center(
                        child: Text(
                          (i < homeInningRuns.length && homeInningRuns[i] != null) ? "${homeInningRuns[i]}" : "-",
                          style: TextStyle(
                            color: (i < homeInningRuns.length && homeInningRuns[i] != null) ? Colors.white : Colors.white24,
                            fontWeight: (i < homeInningRuns.length && homeInningRuns[i] != null && homeInningRuns[i]! > 0) ? FontWeight.bold : FontWeight.normal,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Center(child: Text("$homeTotalRuns", style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.w900, fontSize: 13)))),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Center(child: Text("$homeHits", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)))),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Center(child: Text("$homeErrors", style: const TextStyle(color: Colors.orangeAccent, fontWeight: FontWeight.bold, fontSize: 12)))),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCountAndBases() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(color: const Color(0xFF16202C), borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildIndicator("B", balls, 3, Colors.greenAccent),
              const SizedBox(height: 5),
              _buildIndicator("S", strikes, 2, Colors.redAccent),
              const SizedBox(height: 5),
              _buildIndicator("O", outs, 2, Colors.amberAccent),
            ],
          ),
          Flexible(child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF0B1118),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: inning > (_currentLiveSnapshot?.regulationInnings ?? 6) ? Colors.orangeAccent : Colors.amber.shade700),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(isTopInning ? Icons.arrow_drop_up : Icons.arrow_drop_down, color: Colors.amber, size: 26),
                Flexible(child: Text(
                  "${inning}ra ${inning > (_currentLiveSnapshot?.regulationInnings ?? 6) ? 'EXTRA' : (isTopInning ? 'ALTA' : 'BAJA')}",
                  style: TextStyle(color: inning > (_currentLiveSnapshot?.regulationInnings ?? 6) ? Colors.orangeAccent : Colors.amber, fontWeight: FontWeight.w900, fontSize: 13),
                )),
              ],
            ),
          )),
          _buildDiamond(),
        ],
      ),
    );
  }

  Widget _buildIndicator(String l, int cur, int max, Color col) {
    return Row(children: [
      SizedBox(width: 18, child: Text(l, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13))),
      ...List.generate(max, (i) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 2.5),
        width: 13, height: 13,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: i < cur ? col : Colors.black54,
          border: Border.all(color: i < cur ? col : Colors.white24, width: 1.5),
        ),
      )),
    ]);
  }

  Future<void> _completeLiveAction(SwlLiveScoreboardSnapshot sent) async {
    final readOfficial = widget.readOfficialSnapshot;
    if (readOfficial == null) {
      await _refreshLiveScore();
      await _refreshLiveHistory();
      return;
    }
    final latest = readOfficial();
    if (!mounted || latest?.gameId != sent.gameId ||
        _currentLiveSnapshot?.gameId != sent.gameId ||
        latest!.version <= sent.version) return;
    if (latest.version > (_currentLiveSnapshot?.version ?? -1)) {
      setState(() {
        _keepConfirmedBatterForCount(_currentLiveSnapshot, latest);
        _currentLiveSnapshot = latest;
        _syncLiveSnapshot();
      });
      unawaited(_loadLiveLineups());
      unawaited(_refreshLiveHistory());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) developer.Timeline.instantSync('SWL pizarra y controles renderizados');
    });
  }

  Future<List<SwlActiveFielder>> _confirmedFielders(
    SwlLiveScoreboardSnapshot game,
  ) async {
    if (_lineupsLoading || _lastLineupRefreshVersion != game.version ||
        _activeFielders.isEmpty) {
      await _loadLiveLineups();
    }
    if (!mounted || _currentLiveSnapshot?.gameId != game.gameId ||
        _currentLiveSnapshot?.version != game.version ||
        _lastLineupRefreshVersion != game.version || _lineupLoadError != null ||
        _activeFielders.isEmpty || _activeFielders.any((p) => p.name.isEmpty)) {
      throw StateError('No se pudo confirmar la defensa vigente. Actualiza la pizarra y vuelve a intentar.');
    }
    return _activeFielders;
  }

  Future<Map<String, dynamic>?> _fieldingData(
    SwlLiveScoreboardSnapshot game, String action, Map<String, dynamic>? data,
  ) async {
    final payload = data ?? <String, dynamic>{};
    if (action == 'MIXED_BATTED') {
      if (!swlMixedBattedEnabled || !swlFieldingCaptureEnabled) {
        throw StateError('La jugada mixta aún no está habilitada.');
      }
      final cleaned = Map<String, dynamic>.from(payload);
      final expected = cleaned.remove(swlExpectedMixedErrorKey);
      if (expected is! bool) throw StateError('Confirma si hubo error.');
      final outs = (cleaned['retirements'] as List).length;
      final account = Supabase.instance.client.auth.currentUser?.id;
      final fielders = await _confirmedFielders(game);
      if (!mounted) return null;
      List<String>? route;
      final credits = await swlChooseFieldingCredits(context,
        fielders: fielders, outs: outs, canChargeError: expected,
        requireSelectedError: expected, allowAssistWithoutOut: false,
        onRoute: (positions) => route = positions);
      if (!mounted || credits == null) return null;
      final current = _currentLiveSnapshot;
      if (current?.gameId != game.gameId || current?.version != game.version ||
          Supabase.instance.client.auth.currentUser?.id != account) {
        throw StateError('Cambió el partido o la sesión. Revisa la jugada.');
      }
      swlPreviewMixedPayload(game.playState, cleaned, expectedError: expected, credits: credits);
      return {...cleaned, swlFieldingPayloadKey: credits,
        if (route != null) swlFieldingRouteKey: route,
        if (swlFieldingReviewed(credits, outs, requiresError: expected)) 'swl_fielding_reviewed': true};
    }
    if (!swlFieldingCaptureEnabled) return payload;
    final runnerOuts = [
      for (final key in ['p_first_to', 'p_second_to', 'p_third_to'])
        if (payload[key] case final int destination when destination < 0) destination,
    ].length;
    final outs = switch (action) {
      'DOUBLE_PLAY' => 2,
      'COMPOUND_OUT' || 'DROPPED_THIRD_STRIKE' => (payload['retirements'] as List).length,
      'OUT' || 'RUNNER_OUT' || 'SACRIFICE_FLY' => 1,
      'HIT_WITH_OUT' || 'ERROR' => runnerOuts,
      _ => 0,
    };
    if (action == 'ERROR' || outs == 0) return payload;
    final account = Supabase.instance.client.auth.currentUser?.id;
    final fielders = await _confirmedFielders(game);
    if (!mounted) return null;
    List<String>? route;
    final compoundOuts = action == 'COMPOUND_OUT' ? payload['retirements'] as List : const [];
    final compoundFly = outs == 2 && compoundOuts.length == 2 &&
        compoundOuts.first['kind'] == 'CATCH';
    final compoundGroundPivot = compoundOuts.length == 2 &&
        compoundOuts.first['source'] == 1 && compoundOuts.first['kind'] == 'FORCE' &&
        compoundOuts.last['source'] == 0 && compoundOuts.last['kind'] == 'BEFORE_FIRST';
    final credits = await swlChooseFieldingCredits(context,
      fielders: fielders, outs: outs, canChargeError: false,
      forceDoublePlayFromFirst: (action == 'DOUBLE_PLAY' && payload['source'] == 1 &&
          payload['third_out'] != 'TIME') || compoundGroundPivot,
      allowFlyDoublePlay: action == 'DOUBLE_PLAY' || compoundFly,
      initialFlyDoublePlay: compoundFly,
      catchOnly: action == 'SACRIFICE_FLY' || (compoundOuts.length == 1 && compoundOuts.first['kind'] == 'CATCH'),
      onRoute: (positions) => route = positions);
    if (!mounted || credits == null) return null;
    final current = _currentLiveSnapshot;
    if (current?.gameId != game.gameId || current?.version != game.version ||
        Supabase.instance.client.auth.currentUser?.id != account) {
      throw StateError('Cambió el partido, la alineación o la sesión. Revisa la jugada.');
    }
    return {
      ...payload,
      if (credits.isNotEmpty) swlFieldingPayloadKey: credits,
      if (route != null) swlFieldingRouteKey: route,
      if (swlFieldingReviewed(credits, outs)) 'swl_fielding_reviewed': true,
    };
  }

  Future<void> _sendSpecial(String action, Map<String, dynamic> data) async {
    final game = _currentLiveSnapshot;
    final user = Supabase.instance.client.auth.currentUser?.id;
    if (game == null || !game.canScore(user) || widget.onLiveAction == null || _liveActionInFlight) return;
    setState(() { _liveActionInFlight = true; _liveActionError = null; });
    try {
      if (action == 'COMPOUND_OUT') {
        if (!swlCompoundPlayEnabled) throw StateError('La jugada compuesta aún no está habilitada.');
        swlPreviewCompoundPayload(game.playState, data);
      } else if (action == 'DROPPED_THIRD_STRIKE') {
        if (!swlDroppedStrikeEnabled || !swlFieldingCaptureEnabled) {
          throw StateError('El tercer strike no retenido aún no está habilitado.');
        }
        swlPreviewDroppedStrikePayload(game.playState, data);
      } else if (action != 'MIXED_BATTED') swlPreviewSpecial(game.playState, action, source: data['source'] as int?,
        destination: data['destination'] as int?, firstTo: data['first_to'] as int?,
        secondTo: data['second_to'] as int?, thirdTo: data['third_to'] as int?,
        regulationInnings: game.regulationInnings);
      // Todas las jugadas pasan por el controlador del partido, que
      // reconcilia respuestas inciertas y comprueba permisos y versión.
      final payload = await _fieldingData(game, action, data);
      if (!mounted || payload == null) return;
      await widget.onLiveAction!(game.version, action, payload);
      await _completeLiveAction(game);
    } catch (error) {
      if (mounted) setState(() => _liveActionError = error.toString());
    } finally {
      if (mounted) setState(() => _liveActionInFlight = false);
    }
  }

  void _onLiveBaseTap(int base) {
    final game = _currentLiveSnapshot;
    if (game == null) return;
    if (widget.spectator == null && game.canScore(Supabase.instance.client.auth.currentUser?.id)) {
      unawaited(_liveBaseMenu(base));
    } else if (swlBaseOccupied(game.playState, base)) {
      unawaited(_showRunnerCard(game, base));
    }
  }

  Future<void> _showRunnerCard(SwlLiveScoreboardSnapshot game, int base) async {
    try {
      if (_fanSource case final source?) {
        final runners = source['runners'];
        if (runners is! List || runners.length < base || runners[base - 1] is! String) {
          throw StateError('Corredor no confirmado.');
        }
        final id = runners[base - 1] as String;
        final player = swlFanGamePlayers(source)[id];
        _showLivePlayerStats(swlFanPlayerName(player, 'Corredor con ficha reservada'),
          'Corredor en ${base}B', playerId: id,
          teamLogo: game.isTop ? widget.awayLogo : widget.homeLogo);
        return;
      }
      final row = await Supabase.instance.client.rpc('swl_v58_runner_card', params: {
        'p_game_id': game.gameId, 'p_version': game.version, 'p_base': base,
      }).timeout(const Duration(seconds: 8));
      if (!mounted || _currentLiveSnapshot?.version != game.version) return;
      if (row is! Map || row['player_id'] is! String ||
          row['game_version'] != game.version || row['team_id'] != game.battingTeamId) {
        throw StateError('Identidad no confirmada');
      }
      final name = '${row['first_name'] ?? ''} ${row['last_name'] ?? ''}'.trim();
      _showLivePlayerStats(name.isEmpty ? 'Corredor' : name,
        'Corredor en ${base}B', playerId: row['player_id'] as String,
        teamLogo: game.isTop ? widget.awayLogo : widget.homeLogo);
    } catch (_) {
      if (mounted && _currentLiveSnapshot?.version == game.version) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Ficha del corredor no disponible.')));
      }
    }
  }

  Future<void> _liveBaseMenu(int base) async {
    final game = _currentLiveSnapshot;
    if (game == null || _liveActionInFlight || widget.onLiveAction == null ||
        !game.canScore(Supabase.instance.client.auth.currentUser?.id)) return;
    if (!swlBaseOccupied(game.playState, base)) {
      if (base == 2 &&
          swlCanPlaceGhostRunner(game.playState, game.regulationInnings)) {
        await _chooseGhost(game);
      }
      return;
    }
    bool legal(int destination) {
      try {
        swlPreviewSpecial(game.playState, 'RUNNER_MOVE', source: base, destination: destination);
        return true;
      } on StateError { return false; }
    }
    final choice = await showModalBottomSheet<int>(context: context, builder: (sheet) =>
      SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        for (final target in [base, ...[1, 2, 3, 0].where((target) => target != base && legal(target))])
          ListTile(title: Text(target == base ? 'Permanecer en la base' :
            target == 0 ? 'Anotar carrera' : target > base ? 'Avanzar a ${target}B' : 'Regresar a ${target}B'),
            onTap: () => Navigator.pop(sheet, target)),
        ListTile(title: const Text('Registrar out del corredor'), onTap: () => Navigator.pop(sheet, -1)),
        ListTile(title: const Text('Sustituir corredor'), onTap: () => Navigator.pop(sheet, -2)),
        ListTile(title: const Text('Ver ficha deportiva'), onTap: () => Navigator.pop(sheet, -3)),
      ])));
    if (!mounted || choice == null || choice == base || _currentLiveSnapshot?.version != game.version) return;
    if (choice == -3) {
      await _showRunnerCard(game, base);
      return;
    }
    if (choice == -2) {
      await _chooseRunnerReplacement(game, base);
      return;
    }
    if (choice == -1) {
      final outAt = await showModalBottomSheet<int>(context: context,
        builder: (sheet) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
          const ListTile(title: Text('¿Dónde fue retirado el corredor?')),
          for (final target in [base, ...[1, 2, 3].where((b) => b > base), 0])
            ListTile(
              title: Text(target == 0 ? 'Out en home' : 'Out en ${target}B'),
              onTap: () => Navigator.pop(sheet, target),
            ),
        ])));
      if (!mounted || outAt == null || _currentLiveSnapshot?.version != game.version) return;
      await _sendSpecial('RUNNER_OUT', {'source': base, 'destination': outAt});
      return;
    }
    final cause = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(child: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ListTile(title: Text('Motivo del avance')),
          for (final (code, label) in const [
            ('STEAL', 'Base robada'),
            ('WILD_PITCH', 'Lanzamiento descontrolado'),
            ('PASSED_BALL', 'Bola pasada del receptor'),
            ('UNKNOWN', 'Otro motivo o sin determinar'),
          ])
            ListTile(title: Text(label), onTap: () => Navigator.pop(sheet, code)),
        ],
      ))),
    );
    if (!mounted || cause == null || _currentLiveSnapshot?.version != game.version) return;
    await _sendSpecial('RUNNER_MOVE', {
      'source': base, 'destination': choice, 'advance_cause': cause,
    });
  }

  Future<void> _chooseRunnerReplacement(SwlLiveScoreboardSnapshot game, int base) async {
    try {
      final roster = await SwlRosterRepository(Supabase.instance.client)
          .activePlayers(game.battingTeamId).timeout(const Duration(seconds: 8));
      if (!mounted || _currentLiveSnapshot?.version != game.version) return;
      final battingIds = (game.isTop ? visitorLineup : homeLineup).map((p) => p.playerId).toSet();
      final replacement = await showModalBottomSheet<String>(context: context, builder: (sheet) =>
        SafeArea(child: ListView(shrinkWrap: true, children: [
          const ListTile(title: Text('Elegir corredor emergente del roster')),
          for (final player in roster)
            if (!battingIds.contains(player.playerId))
              ListTile(title: Text(player.name), onTap: () => Navigator.pop(sheet, player.playerId)),
        ])));
      if (!mounted || replacement == null || _currentLiveSnapshot?.version != game.version) return;
      await _sendSpecial('RUNNER_REPLACE', {'source': base, 'player_id': replacement});
    } catch (_) {
      if (mounted) setState(() => _liveActionError = 'No se pudo consultar el roster.');
    }
  }

  Future<void> _chooseGhost(SwlLiveScoreboardSnapshot game) async {
    try {
      final roster = await SwlRosterRepository(Supabase.instance.client)
          .activePlayers(game.battingTeamId).timeout(const Duration(seconds: 8));
      if (!mounted || _currentLiveSnapshot?.version != game.version) return;
      final confirmedBatters = (game.isTop ? visitorLineup : homeLineup)
          .map((player) => player.playerId).whereType<String>().toSet();
      final eligible = roster.where((player) =>
          game.rosterGhostAllowed || confirmedBatters.contains(player.playerId));
      final player = await showSwlGhostRunnerSelector(
        context, [for (final player in eligible) (player.playerId, player.name)],
      );
      if (!mounted || player == null || _currentLiveSnapshot?.version != game.version) return;
      await _sendSpecial('GHOST_RUNNER', {'player_id': player});
    } catch (_) {
      if (mounted) setState(() => _liveActionError = 'No se pudo consultar el roster para el corredor fantasma.');
    }
  }

  Future<void> _chooseDroppedStrike() async {
    final game = _currentLiveSnapshot;
    if (game == null || _liveActionInFlight || !swlDroppedStrikeEnabled ||
        !swlFieldingCaptureEnabled || !swlCanDroppedStrike(game.playState)) return;
    final account = Supabase.instance.client.auth.currentUser?.id;
    final payload = await showSwlCompoundPlayForm(context, game.playState, droppedStrike: true);
    if (!mounted || payload == null || _currentLiveSnapshot?.gameId != game.gameId ||
        _currentLiveSnapshot?.version != game.version ||
        Supabase.instance.client.auth.currentUser?.id != account) return;
    await _sendSpecial('DROPPED_THIRD_STRIKE', payload);
  }

  Future<void> _chooseMixedBatted() async {
    final game = _currentLiveSnapshot;
    if (game == null || _liveActionInFlight || !swlMixedBattedEnabled ||
        !swlFieldingCaptureEnabled) return;
    final payload = await showSwlCompoundPlayForm(context, game.playState, mixed: true);
    if (!mounted || payload == null || _currentLiveSnapshot?.gameId != game.gameId ||
        _currentLiveSnapshot?.version != game.version) return;
    await _sendSpecial('MIXED_BATTED', payload);
  }

  Future<void> _liveOutMenu() async {
    final game = _currentLiveSnapshot;
    if (game == null || _liveActionInFlight) return;
    if ((!swlCompoundPlayEnabled && game.outs >= 2) ||
        !(game.firstOccupied || game.secondOccupied || game.thirdOccupied)) {
      await _submitLiveAction('OUT');
      return;
    }
    final occupied = {
      for (final base in [1, 2, 3])
        if (swlBaseOccupied(game.playState, base)) base,
    };
    final result = await showModalBottomSheet<int>(context: context, builder: (sheet) =>
      SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(title: const Text('Out normal'), onTap: () => Navigator.pop(sheet, 0)),
        if (game.thirdOccupied && game.outs < 2)
          ListTile(title: const Text('Fly de sacrificio · anota tercera'),
            onTap: () => Navigator.pop(sheet, 4)),
        if (swlCompoundPlayEnabled)
          ListTile(title: const Text('Selección del fildeador / jugada compuesta'),
            onTap: () => Navigator.pop(sheet, 5)),
        if (swlCanDoublePlay(occupied, game.outs))
          for (final base in occupied)
            ListTile(title: Text('Doble play · bateador y corredor de ${base}B'),
              onTap: () => Navigator.pop(sheet, base)),
      ])));
    if (!mounted || result == null || _currentLiveSnapshot?.version != game.version) return;
    if (result == 0) {
      await _submitLiveAction('OUT');
    } else if (result == 4) {
      await _chooseSacrifice(game);
    } else if (result == 5) {
      final payload = await showSwlCompoundPlayForm(context, game.playState);
      if (!mounted || payload == null || _currentLiveSnapshot?.gameId != game.gameId ||
          _currentLiveSnapshot?.version != game.version) return;
      await _sendSpecial('COMPOUND_OUT', payload);
    } else {
      if (occupied.length > 1) {
        await _chooseDoublePlayAdvances(game, occupied, result);
        return;
      }
      // La doble matanza retira dos jugadores: confirmar antes de modificar
      // el marcador y comprobar que la versión siga siendo la misma.
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Confirmar doble matanza'),
          content: Text(
            'Se registrarán DOS outs: el bateador y el corredor '
            'que está en ${result == 1 ? 'primera' : result == 2 ? 'segunda' : 'tercera'}. '
            'Esta jugada no cuenta como hit. ¿Confirmar?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('CANCELAR'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('REGISTRAR DOBLE PLAY'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true ||
          _currentLiveSnapshot?.version != game.version) return;
      await _sendSpecial('DOUBLE_PLAY', {'source': result});
    }
  }

  Future<void> _chooseDoublePlayAdvances(
    SwlLiveScoreboardSnapshot game, Set<int> occupied, int source,
  ) async {
    final advances = <int, int>{};
    var timePlay = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(builder: (context, update) {
        final error = swlDoublePlayError(occupied, game.outs, source,
            advances, timePlay: timePlay);
        return AlertDialog(
          title: Text('Doble play · bateador y corredor de ${source}B'),
          content: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (game.outs == 1)
                SwitchListTile(
                  title: const Text('Tercer out de toque, sin fuerza'),
                  subtitle: const Text('Marca Home solo si anotó antes del tercer out.'),
                  value: timePlay,
                  onChanged: (value) => update(() => timePlay = value),
                ),
              for (final base in occupied.where((base) => base != source))
                ListTile(title: Text('Corredor de ${base}B'),
                  trailing: DropdownButton<int>(
                    value: advances[base] ?? base,
                    items: [
                      DropdownMenuItem(value: base, child: Text('Sigue en ${base}B')),
                      for (var dest = base + 1; dest <= 3; dest++)
                        DropdownMenuItem(value: dest, child: Text('${dest}B')),
                      const DropdownMenuItem(value: 0, child: Text('Home')),
                    ],
                    onChanged: (value) => update(() => advances[base] = value!),
                  ),
                ),
              if (error != null) Text(error),
            ],
          )),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancelar')),
            FilledButton(onPressed: error == null ? () => Navigator.pop(dialog, true) : null,
                child: const Text('Registrar doble play')),
          ],
        );
      }),
    );
    if (!mounted || confirmed != true || _currentLiveSnapshot?.version != game.version) return;
    await _sendSpecial('DOUBLE_PLAY', {
      'source': source,
      'advances': {for (final entry in advances.entries) '${entry.key}': entry.value},
      'third_out': timePlay ? 'TIME' : 'FORCE',
    });
  }

  Future<void> _chooseSacrifice(SwlLiveScoreboardSnapshot game) async {
    // El servidor exige corredor identificado en tercera y menos de dos outs.
    // Evitar abrir un formulario que no puede registrar una jugada válida.
    if (!game.thirdOccupied || game.outs >= 2) {
      if (mounted) setState(() => _liveActionError =
          'El fly de sacrificio requiere corredor en tercera y menos de dos outs.');
      return;
    }
    if (swlCompoundPlayEnabled && (game.firstOccupied || game.secondOccupied)) {
      final payload = await showSwlCompoundPlayForm(context, game.playState,
          sacrificeOnly: true);
      if (!mounted || payload == null || _currentLiveSnapshot?.gameId != game.gameId ||
          _currentLiveSnapshot?.version != game.version) return;
      final retirements = payload['retirements'] as List;
      final destinations = payload['safe_destinations'] as Map;
      // Preserve the previously verified simple SF operation when there is no additional out.
      if (retirements.length == 1 && payload['rbi'] == destinations.values.where((v) => v == 4).length) {
        await _sendSpecial('SACRIFICE_FLY', {
          for (final (source, key) in [(1, 'first_to'), (2, 'second_to'), (3, 'third_to')])
            if (destinations.containsKey('$source')) key: destinations['$source'] == 4 ? 0 : destinations['$source'],
        });
      } else {
        await _sendSpecial('COMPOUND_OUT', payload);
      }
      return;
    }
    final moves = <String, dynamic>{'third_to': 0,
      if (game.firstOccupied) 'first_to': 1, if (game.secondOccupied) 'second_to': 2};
    final selected = await showDialog<bool>(context: context, builder: (dialog) =>
      StatefulBuilder(builder: (_, update) {
        Widget advance(String label, String key, List<int> options) => DropdownButtonFormField<int>(
          initialValue: moves[key] as int, decoration: InputDecoration(labelText: label),
          items: [for (final value in options) DropdownMenuItem(value: value,
            child: Text(value == 0 ? 'Anota' : '${value}B'))],
          onChanged: (value) => update(() => moves[key] = value),
        );
        return AlertDialog(title: const Text('Fly de sacrificio'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Elevado capturado · anota el corredor de tercera.'),
            if (game.firstOccupied) advance('Desde primera', 'first_to', [1, 2, 3, 0]),
            if (game.secondOccupied) advance('Desde segunda', 'second_to', [2, 3, 0]),
          ]),
          actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Registrar'))]);
      }));
    if (!mounted || selected != true || _currentLiveSnapshot?.version != game.version) return;
    // Validate the complete advancement before invoking the remote transaction.
    // This prevents a selected runner from overtaking another or sharing a base.
    try {
      swlPreviewSpecial(game.playState, 'SACRIFICE_FLY',
        firstTo: moves['first_to'] as int?,
        secondTo: moves['second_to'] as int?,
        thirdTo: moves['third_to'] as int?,
        regulationInnings: game.regulationInnings);
    } on StateError catch (error) {
      if (mounted) setState(() => _liveActionError = error.message);
      return;
    }
    await _sendSpecial('SACRIFICE_FLY', moves);
  }

  Widget _buildDiamond() {
    return SizedBox(
      width: 75, height: 65,
      child: Stack(alignment: Alignment.center, children: [
        Positioned(
          top: 0,
          child: _baseNode(on2B, () {
            if (widget.liveSnapshot != null) {
              _onLiveBaseTap(2);
              return;
            }
            if (on2B) _openRunnerActionModal(2);
            else { _saveState(); setState(() => on2B = true); }
          }),
        ),
        Positioned(
          left: 4,
          top: 20,
          child: _baseNode(on3B, () {
            if (widget.liveSnapshot != null) {
              _onLiveBaseTap(3);
              return;
            }
            if (on3B) _openRunnerActionModal(3);
            else { _saveState(); setState(() => on3B = true); }
          }),
        ),
        Positioned(
          right: 4,
          top: 20,
          child: _baseNode(on1B, () {
            if (widget.liveSnapshot != null) {
              _onLiveBaseTap(1);
              return;
            }
            if (on1B) _openRunnerActionModal(1);
            else { _saveState(); setState(() => on1B = true); }
          }),
        ),
        const Positioned(bottom: 2, child: Icon(Icons.home, color: Colors.white38, size: 18)),
      ]),
    );
  }

  Widget _baseNode(bool occupied, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Transform.rotate(
        angle: pi / 4,
        child: Container(
          width: 18, height: 18,
          decoration: BoxDecoration(
            color: occupied ? Colors.amber : const Color(0xFF0B1118),
            borderRadius: BorderRadius.circular(2.5),
            border: Border.all(color: occupied ? Colors.white : Colors.white54, width: 1.5),
          ),
        ),
      ),
    );
  }

  // Selector de batazo dentro de la pizarra oficial, nunca en la pantalla PIN.
  Future<Map<String, dynamic>?> _chooseLiveHit({required bool defensiveError}) async {
    final live = _currentLiveSnapshot;
    if (live == null) return null;
    final client = Supabase.instance.client;
    final game = await client.from('swl_live_games').select()
        .eq('id', live.gameId).single().timeout(const Duration(seconds: 12));
    if ((game['version'] as num?)?.toInt() != live.version) {
      throw StateError('La jugada cambió; actualiza el marcador');
    }
    final uid = client.auth.currentUser?.id;
    final top = game['is_top'] == true;
    final manager = top ? game['away_manager_id'] : game['home_manager_id'];
    if (uid == null || manager?.toString() != uid ||
        game['status'] != 'IN_PROGRESS') {
      throw StateError('El partido no está en curso o no corresponde tu turno');
    }
    final rawTeamId = top ? game['away_team_id'] : game['home_team_id'];
    final teamId = rawTeamId?.toString();
    if (teamId == null || teamId.isEmpty) {
      throw StateError('Equipo al bate no identificado');
    }
    final lineupRow = await client.from('swl_game_lineups').select('lineup')
        .eq('game_id', live.gameId).eq('team_id', teamId).maybeSingle().timeout(const Duration(seconds: 12));
    final lineup = swlConfirmedBattingSlots(lineupRow?['lineup']);
    if (lineup.length < 9) {
      throw StateError('Alineación no disponible');
    }
    final turn = await client.from('swl_game_batting_turns')
        .select('next_order').eq('game_id', live.gameId)
        .eq('team_id', teamId).maybeSingle().timeout(const Duration(seconds: 12));
    final resolved = swlResolveBattingTurn(lineupRow?['lineup'], turn);
    if (resolved == null) throw StateError('Turno al bate inválido');
    final order = resolved.order;
    final batterId = resolved.playerId;
    // Mostrar la identidad del bateador del turno real, no un jugador demo.
    final batterRow = await client.from('players')
        .select('first_name,last_name,jersey_number,universal_id')
        .eq('id', batterId).maybeSingle().timeout(const Duration(seconds: 12));
    if (batterRow == null) {
      throw StateError('No se encontró el pelotero del turno actual');
    }
    final batterName = [batterRow['first_name'], batterRow['last_name']]
        .where((part) => part != null && part.toString().trim().isNotEmpty)
        .map((part) => part.toString().trim()).join(' ');
    final batterJersey = batterRow['jersey_number']?.toString() ?? '—';
    final batterCode = batterRow['universal_id']?.toString() ?? '—';
    final fielders = defensiveError && swlFieldingCaptureEnabled
        ? await _confirmedFielders(live)
        : const <SwlActiveFielder>[];
    if (!mounted) return null;
    return showSwlBattedBallForm(
      context,
      live: live,
      order: order,
      batterId: batterId,
      batterName: batterName,
      batterJersey: batterJersey,
      batterCode: batterCode,
      defensiveError: defensiveError,
      clEnabled: defensiveError && game['swl_cl_capture_enabled'] == true,
      fielders: fielders,
    );
  }

  Map<String, dynamic>? _undoEventFor(
    SwlLiveScoreboardSnapshot game, String? uid,
  ) {
    final event = _lastUndoEvent;
    if (event == null || uid == null || widget.onLiveAction == null ||
        game.gameId != _undoHistoryGame || game.version != _undoHistoryVersion ||
        widget.hasPendingScoring?.call() == true) return null;
    if (swlIsCapturedHitUndo(event)) {
      return game.canScore(uid) && game.status == 'IN_PROGRESS' &&
          !game.homeSigned && !game.awaySigned && game.finishRequestedBy == null &&
          event['inning'] == game.inning && event['is_top'] == game.isTop &&
          swlHistoryVersion(event['version']) == game.version ? event : null;
    }
    if (swlIsCapturedCompoundUndo(event)) {
      final manager = event['is_top'] == true ? game.awayManagerId : game.homeManagerId;
      return uid == manager && (game.status == 'IN_PROGRESS' || game.status == 'FINAL') &&
          !game.homeSigned && !game.awaySigned && game.finishRequestedBy == null &&
          game.cancelRequestedBy == null && game.knockoutPending == null &&
          swlHistoryVersion(event['version']) == game.version ? event : null;
    }
    if (event['event_type'] != 'DOUBLE_PLAY') {
      final data = event['event_data'];
      final isCapturedThirdOut = data is Map && data['third_out_undo_available'] == true &&
          (event['inning'] != game.inning || event['is_top'] != game.isTop ||
              game.status == 'FINAL');
      if (!isCapturedThirdOut) {
        return game.canScore(uid) && event['inning'] == game.inning &&
            event['is_top'] == game.isTop ? event : null;
      }
    }
    final manager = event['is_top'] == true ? game.awayManagerId : game.homeManagerId;
    return uid == manager &&
        (game.status == 'IN_PROGRESS' || game.status == 'FINAL') &&
        !game.homeSigned && !game.awaySigned ? event : null;
  }

  bool _canReverseEvent(SwlLiveScoreboardSnapshot game, Map<String, dynamic> event) =>
      event['event_type'] == 'DOUBLE_PLAY'
          // LAB valida si las versiones intermedias solo fueron cancelaciones.
          ? game.knockoutPending == null
          : game.cancelRequestedBy == null && game.knockoutPending == null &&
              swlHistoryVersion(event['version']) == game.version;

  Widget _secondaryAction(String label, VoidCallback? action) =>
      SwlSecondaryAction(label: label, onPressed: action);

  bool _appealAvailable(SwlLiveScoreboardSnapshot game,String? uid,{required bool undo}) =>
      swlAppealEnabled && widget.spectator == null && widget.onLiveAction != null &&
      !_liveActionInFlight && widget.hasPendingScoring?.call() != true &&
      _undoHistoryGame == game.gameId && _undoHistoryVersion == game.version &&
      swlCanReviewAppeal(game,uid,_latestAppealEvent,undo:undo);

  Future<void> _submitAppeal({required bool undo}) async {
    final game=_currentLiveSnapshot;
    final client=Supabase.instance.client;
    final uid=client.auth.currentUser?.id;
    if(game==null || !_appealAvailable(game,uid,undo:undo)) return;
    Map<String,dynamic> params={'p_game_id':game.gameId,'p_expected_version':game.version};
    var rpc=undo?'swl_v59_undo_fourth_out_appeal':'swl_v59_apply_fourth_out_appeal';
    if(undo){
      final hitCorrection=_latestAppealEvent?['event_data'] is Map &&
          _latestAppealEvent!['event_data']['appeal_classification']=='HIT_TO_FC';
      if(hitCorrection){
        if(!swlAppealHitEnabled) return;
        rpc='swl_v59_undo_hit_to_fc_appeal';
      }
      final defenseCorrection=_latestAppealEvent?['event_data'] is Map &&
          _latestAppealEvent!['event_data']['appeal_defense_review'] is Map;
      final confirmed=await showDialog<bool>(context:context,builder:(dialog)=>AlertDialog(
        title:const Text('Deshacer apelación'),
        content:Text((hitCorrection
          ? 'Se restaurarán las carreras y el hit original del bateador, lanzador y equipo, sin cambiar el turno ni los outs.'
          : 'Se restaurarán las carreras anuladas sin cambiar el turno al bate ni los outs.')+
          (defenseCorrection?' También se restaurarán los créditos defensivos originales.':'')+
          (_latestAppealEvent?['event_data'] is Map && _latestAppealEvent!['event_data']['appeal_cl_scope']=='RETAINED_CLEAN_HALF'
            ?' Box Score volverá a calcular las carreras limpias de la jugada original.':'')),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(dialog,false),child:const Text('Cancelar')),
          FilledButton(onPressed:()=>Navigator.pop(dialog,true),child:const Text('Deshacer')),
        ]));
      if(confirmed!=true || !mounted) return;
    }else{
      final original=_latestAppealEvent;
      if(original==null) return;
      final data=original['event_data'];
      if(data is! Map) return;
      final choice=await showSwlAppealForm(context,swlAppealChoicesForGame(game,original),
        allowDefenseReview:swlAppealDefenseEnabled && swlCanEditAppealDefense(data));
      if(choice==null || !mounted) return;
      params=choice.rpcParams(game.gameId,game.version);
      if(choice.reclassifySf){
        if(!swlAppealSfEnabled) return;
        rpc='swl_v59_apply_sf_to_ab_appeal';
      }else if(choice.reclassifyHit){
        if(!swlAppealHitEnabled) return;
        rpc='swl_v59_apply_hit_to_fc_appeal';
      }else if(choice.forced){
        if(!swlAppealForceEnabled) return;
        rpc='swl_v59_apply_force_fc_appeal';
      }
      if(choice.reviewDefense){
        if(!swlAppealDefenseEnabled || !swlCanEditAppealDefense(data)) return;
        final credits=await showSwlAppealDefenseEditor(context,data,names:{
          for(final row in _historyPlayers.entries)
            row.key:'${row.value['first_name']??''} ${row.value['last_name']??''}'.trim(),
        });
        if(credits==null || !mounted) return;
        final reviewed=swlReviewedDefenseAppealParams(choice,game.gameId,game.version,data,credits);
        if(reviewed==null) return;
        params=reviewed;
        rpc='swl_v59_apply_reviewed_defense_appeal';
      }
    }
    // A half may advance, roster/account may change or another request may
    // be queued while the dialog is open. Never send against changed context.
    final latest=_currentLiveSnapshot;
    if(latest?.gameId!=game.gameId || latest?.version!=game.version ||
        client.auth.currentUser?.id!=uid || !_appealAvailable(latest!,uid,undo:undo)){
      setState(()=>_liveActionError='El partido cambió. Actualiza antes de registrar la apelación.');
      return;
    }
    setState((){_liveActionInFlight=true;_liveActionError=null;});
    try{
      await client.rpc(rpc,params:params).timeout(const Duration(seconds:12));
      await _refreshLiveScore();
      await _refreshLiveHistory();
      await widget.onLiveRefresh?.call();
    }catch(_){
      // An uncertain response may have committed. Refresh, never retry automatically.
      if(mounted && _currentLiveSnapshot?.gameId==game.gameId){
        await _refreshLiveScore();
        await _refreshLiveHistory();
        if(mounted && _currentLiveSnapshot?.gameId==game.gameId){
          setState(()=>_liveActionError='No se pudo confirmar la apelación. Revisa el historial antes de volver a intentarlo.');
        }
      }
    }finally{
      if(mounted) setState(()=>_liveActionInFlight=false);
    }
  }

  Future<void> _undoLastLiveOut() async {
    final snapshot = _currentLiveSnapshot;
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (_liveActionInFlight || snapshot == null) return;
    final event = _undoEventFor(snapshot, uid);
    if (event == null || !_canReverseEvent(snapshot, event)) return;
    final undoDp = event['event_type'] == 'DOUBLE_PLAY';
    final undoCompound = swlIsCapturedCompoundUndo(event);
    final undoHit = swlIsCapturedHitUndo(event);
    final restoresHalf = event['inning'] != snapshot.inning || event['is_top'] != snapshot.isTop;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(undoHit ? 'Deshacer último hit' : undoDp ? 'Deshacer doble play' : undoCompound ? 'Deshacer jugada' : 'Deshacer último out'),
        content: Text(undoHit
            ? 'Se restaurarán los corredores, las carreras, el hit, el turno y las estadísticas anteriores. La corrección quedará registrada.'
            : undoDp || undoCompound || restoresHalf
            ? 'Se restaurarán los corredores, el marcador, los outs y el turno anteriores. La corrección quedará registrada.'
            : 'Se restaurarán el turno al bate y las estadísticas del lanzador del último OUT sencillo. La corrección quedará registrada.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false),
              child: const Text('CANCELAR')),
          FilledButton(onPressed: () => Navigator.pop(dialog, true),
              child: Text(undoHit ? 'DESHACER HIT' : undoDp ? 'DESHACER DOBLE PLAY' : undoCompound ? 'DESHACER JUGADA' : 'DESHACER OUT')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (_currentLiveSnapshot?.gameId != snapshot.gameId ||
        _currentLiveSnapshot?.version != snapshot.version ||
        _liveActionInFlight || widget.hasPendingScoring?.call() == true) {
      setState(() => _liveActionError =
          'El marcador cambió. Actualiza antes de deshacer.');
      return;
    }
    setState(() { _liveActionInFlight = true; _liveActionError = null; });
    try {
      await Supabase.instance.client.rpc(undoHit ? 'swl_v59_undo_last_hit' : 'swl_v57_undo_last_out', params: {
        'p_game_id': snapshot.gameId,
        'p_expected_version': snapshot.version,
      });
      await _refreshLiveScore();
      await _refreshLiveHistory();
    } catch (error) {
      if (mounted && _currentLiveSnapshot?.gameId == snapshot.gameId) {
        await _refreshLiveScore();
        await _refreshLiveHistory();
        if (mounted && _currentLiveSnapshot?.gameId == snapshot.gameId) {
          setState(() => _liveActionError =
              'No se pudo confirmar que se deshizo ${undoHit ? 'el último hit' : undoDp ? 'el doble play' : undoCompound ? 'la jugada' : 'el último out'}. Revisa el historial. ($error)');
        }
      }
    } finally {
      if (mounted) setState(() => _liveActionInFlight = false);
    }
  }

  Future<void> _submitLiveAction(String action) async {
    final snapshot = _currentLiveSnapshot;
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (_liveActionInFlight || widget.onLiveAction == null ||
        snapshot?.canScore(userId) != true) return;
    setState(() { _liveActionInFlight = true; _liveActionError = null; });
    try {
      final battedBall = action == 'HIT' || action == 'ERROR';
      final hitParams = battedBall ? await _chooseLiveHit(defensiveError: action == 'ERROR') : null;
      if (battedBall && hitParams == null) return;
      if (!mounted || Supabase.instance.client.auth.currentUser?.id != userId ||
          _currentLiveSnapshot?.gameId != snapshot?.gameId ||
          _currentLiveSnapshot?.version != snapshot?.version) return;
      // Enviar tanto hits como errores por el controlador transaccional
      // del lobby. La RPC ERROR dedicada se elige allí, sin perder
      // reconciliación de versiones ni validación del mánager.
      final resolved = action == 'HIT' ? 'HIT_WITH_OUT' : action;
      final payload = await _fieldingData(snapshot!, resolved, hitParams);
      if (!mounted || payload == null) return;
      await widget.onLiveAction!(snapshot.version, resolved,
        payload.isEmpty && hitParams == null ? null : payload);
      await _completeLiveAction(snapshot);
    } catch (error) {
      if (mounted) setState(() => _liveActionError =
          'No se pudo registrar la jugada: $error');
    } finally {
      if (mounted) setState(() => _liveActionInFlight = false);
    }
  }

  void _showLivePlayerStats(String name, String stats, {String? playerId, String? teamLogo}) {
    final view = widget.spectator;
    final live = _currentLiveSnapshot;
    final actor = Supabase.instance.client.auth.currentUser?.id;
    final ownLineup = actor != null && actor == live?.homeManagerId
        ? homeLineup : actor != null && actor == live?.awayManagerId
            ? visitorLineup : const <SwlScorePlayer>[];
    final isOwnPlayer = ownLineup.any((player) => player.playerId == playerId);
    if (view != null || (live != null && !isOwnPlayer)) {
      final id = playerId;
      if (id == null) return;
      final client = Supabase.instance.client;
      final account = client.auth.currentUser?.id;
      Future<Map<String, dynamic>?> identity() async {
        if (!mounted || client.auth.currentUser?.id != account) return null;
        final rows = await swlFanDirectory(client, playerId: id);
        if (!mounted || client.auth.currentUser?.id != account) return null;
        return rows.firstOrNull;
      }
      unawaited(swlShowQuickPlayerCard(context, name: 'Ficha del pelotero',
        matchStats: stats, teamLogo: teamLogo, loadIdentity: identity, revalidatePublic: true,
        isFavorite: view == null ? null : () => view.isFavorite('player:$id'),
        toggleFavorite: view?.toggleFavorite == null ? null
            : () => view!.toggleFavorite!('player:$id', name),
        load: () async {
          if (await identity() == null) throw StateError('Ficha no publicada');
          return SwlStatsRepository(client).load(publicPlayerId: id,
            filter: swlStatsCurrentYear(), requirePublicListing: true);
        }));
      return;
    }

    unawaited(swlShowQuickPlayerCard(context, name: name, matchStats: stats, teamLogo: teamLogo,
      loadIdentity: playerId == null ? null : () async {
        final row = await Supabase.instance.client.from('players')
            .select('universal_id,jersey_number').eq('id', playerId)
            .maybeSingle().timeout(const Duration(seconds: 8));
        return row;
      },
      load: playerId == null ? null : () => SwlStatsRepository(Supabase.instance.client)
          .load(publicPlayerId: playerId, filter: swlStatsCurrentYear())));
  }

  Future<void> _sendMatchDecision(SwlLiveScoreboardSnapshot game, String action) async {
    if (_liveActionInFlight || widget.onMatchDecision == null) return;
    setState(() { _liveActionInFlight = true; _liveActionError = null; });
    try {
      await widget.onMatchDecision!(game.version, action);
      await _refreshLiveScore();
    } catch (error) {
      if (mounted) {
        setState(() => _liveActionError = error is StateError
            ? error.message
            : action.startsWith('CANCEL_')
                ? 'No se pudo confirmar la decisión. Actualiza el partido para revisar su estado.'
                : error.toString());
      }
    } finally {
      if (mounted) setState(() => _liveActionInFlight = false);
    }
  }

  List<Widget> _matchDecisionButtons(SwlLiveScoreboardSnapshot game, String? userId, {required bool labels}) {
    if (widget.onMatchDecision == null || userId == null ||
        (userId != game.homeManagerId && userId != game.awayManagerId)) return [];
    final actions = game.matchActions(userId);
    Widget decision(String text, String action) => _secondaryAction(text,
      _liveActionInFlight || !actions.contains(action) ? null : () => _sendMatchDecision(game, action));
    if (game.status == 'IN_PROGRESS') {
      final requestedBy = game.finishRequestedBy;
      if (requestedBy == userId) return [if (labels) const Text('Cierre solicitado · esperando al otro mánager')];
      if (actions.contains('ACCEPT')) return [
        if (labels) const Text('El otro mánager solicita terminar el partido.')
        else ...[decision('Aceptar cierre', 'ACCEPT'), decision('Rechazar cierre', 'REJECT')],
      ];
      if (actions.contains('REQUEST')) {
        return [if (!labels) decision('Terminar partido', 'REQUEST')];
      }
    }
    if (game.status == 'FINAL') {
      final signed = userId == game.homeManagerId ? game.homeSigned : game.awaySigned;
      return [
        if (labels) ...[
          Text(swlFinishLabel(game.finishReason, status: game.status,
            inning: game.inning, regulationInnings: game.regulationInnings)
            ?? 'Partido finalizado'),
          if (signed) const Text('Firma registrada · esperando la otra firma'),
        ] else if (!signed) decision('Firmar resultado', 'SIGN'),
      ];
    }
    if (game.status == 'OFFICIAL') return [
      if (labels)
        Text([
          'Resultado oficial · dos firmas',
          if (swlFinishLabel(game.finishReason, status: game.status,
              inning: game.inning, regulationInnings: game.regulationInnings)
              case final String finalLabel) finalLabel,
        ].join(' · ')),
    ];
    return [];
  }

  List<Widget> _cancellationButtons(SwlLiveScoreboardSnapshot game, String? userId) {
    if (widget.onMatchDecision == null) return [];
    final actions = game.cancellationActions(userId);
    return [
      for (final (action, label) in const [
        ('CANCEL_REQUEST', 'Solicitar cancelación'),
        ('CANCEL_ACCEPT', 'Confirmar cancelación'),
        ('CANCEL_REJECT', 'Rechazar cancelación'),
      ])
        if (actions.contains(action))
          _secondaryAction(label, _liveActionInFlight ? null : () => _sendMatchDecision(game, action)),
    ];
  }

  Widget _buildLiveMainButtons() {
    final snapshot = _currentLiveSnapshot;
    final userId = Supabase.instance.client.auth.currentUser?.id;
    final block = snapshot?.scoringBlock(userId, authorized: widget.onLiveAction != null);
    final allowed = snapshot != null && block == null && !_liveActionInFlight &&
        widget.hasPendingScoring?.call() != true;
    Widget liveButton(String label, String action, Color color) => Expanded(
      child: ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: color,
            disabledBackgroundColor: const Color(0xFF26313C),
            padding: const EdgeInsets.symmetric(vertical: 15)),
          onPressed: allowed
              ? () => action == 'OUT'
                  ? _liveOutMenu()
                  : _submitLiveAction(action)
              : null,
          onLongPress: allowed && action == 'STRIKE' ? () => _submitLiveAction('FOUL') : null,
          child: Text(label, style: const TextStyle(fontSize: 12,
            fontWeight: FontWeight.w900, color: Colors.white)),
      ),
    );
    final undoEvent = snapshot == null ? null : _undoEventFor(snapshot, userId);
    final undoDp = undoEvent?['event_type'] == 'DOUBLE_PLAY';
    final undoHit = swlIsCapturedHitUndo(undoEvent);
    final undoCompound = swlIsCapturedCompoundUndo(undoEvent);
    final canUndo = undoEvent != null && _canReverseEvent(snapshot!, undoEvent);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (block != null)
          Text(block,
            style: const TextStyle(color: Colors.amber, fontSize: 11)),
        if (_liveActionError != null)
          Text(_liveActionError!, style: const TextStyle(color: Colors.redAccent, fontSize: 11)),
        IntrinsicHeight(
          child: Row(
            spacing: 6,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              liveButton('BOLA', 'BALL', const Color(0xFF10B981)),
              liveButton('STRIKE', 'STRIKE', const Color(0xFFEF4444)),
              liveButton('OUT', 'OUT', const Color(0xFFF59E0B)),
              liveButton('BATAZO / HIT', 'HIT', const Color(0xFF8B5CF6)),
            ],
          ),
        ),
        if (snapshot?.knockoutPending case final Map pending)
          Text('${pending['reason']} · diferencia ${pending['difference']} · '
              '${snapshot!.awayRuns}–${snapshot.homeRuns}'),
        SwlSecondaryActions(
          children: [
            if (allowed)
              _secondaryAction('Error defensivo (E)', () => _submitLiveAction('ERROR')),
            if (allowed && swlMixedBattedEnabled && swlFieldingCaptureEnabled)
              _secondaryAction('Batazo mixto', _chooseMixedBatted),
            if (allowed && snapshot != null && swlDroppedStrikeEnabled && swlFieldingCaptureEnabled &&
                swlCanDroppedStrike(snapshot.playState))
              _secondaryAction('Tercer strike no retenido', _chooseDroppedStrike),
            if (snapshot != null && _appealAvailable(snapshot,userId,undo:false))
              _secondaryAction('Apelar jugada', () => _submitAppeal(undo:false)),
            if (snapshot != null && _appealAvailable(snapshot,userId,undo:true))
              _secondaryAction('Deshacer apelación', () => _submitAppeal(undo:true)),
            if (undoEvent != null)
              _secondaryAction(undoHit ? 'Deshacer último hit' : undoDp
                  ? 'Deshacer doble play' : undoCompound ? 'Deshacer jugada' : 'Deshacer último OUT',
                  canUndo && !_liveActionInFlight ? _undoLastLiveOut : null),
            if (snapshot != null && snapshot.canVoteKnockout(userId) &&
                widget.onMatchDecision != null)
              for (final (action, label) in const [
                ('KO_FINISH', 'Finalizar partido'), ('KO_CONTINUE', 'Continuar jugando'),
              ])
                _secondaryAction(label, _liveActionInFlight ? null : () async {
                  final accepted = await showDialog<bool>(context: context, builder: (dialog) =>
                    AlertDialog(title: Text(label), actions: [
                      TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Volver')),
                      FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Confirmar')),
                    ]));
                  if (mounted && accepted == true && _currentLiveSnapshot?.version == snapshot.version) {
                    await _sendMatchDecision(snapshot, action);
                  }
                }),
            if (snapshot?.knockoutPending == null && snapshot != null)
              ..._cancellationButtons(snapshot, userId),
            if (snapshot != null) ..._matchDecisionButtons(snapshot, userId, labels: false),
          ],
        ),
        if (snapshot?.status == 'OFFICIAL')
          if (widget.onLiveDetails case final VoidCallback open)
            _secondaryAction('Compartir Box Score', open)
          else
            _secondaryAction('Compartir Box Score', () {
              Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => SwlGameDetailPage(
                  gameId: snapshot!.gameId,
                  boxScore: true,
                  spectator: widget.spectator != null,
                  teamName: (id) => id == snapshot.homeTeamId
                      ? homeName : visitorName,
                  teamLogo: (id) => id == snapshot.homeTeamId
                      ? widget.homeLogo : widget.awayLogo,
                ),
              ));
            }),
        if (snapshot != null) ..._matchDecisionButtons(snapshot, userId, labels: true),
        if (snapshot?.status == 'CANCELLED')
          const Text('Partido cancelado por ambos mánagers'),
        if (widget.onMatchDecision != null &&
            (snapshot?.status == 'SCHEDULED' || snapshot?.status == 'IN_PROGRESS') &&
            snapshot?.cancelRequestedBy != null && snapshot!.cancelRequestedBy == userId)
          const Text('Cancelación solicitada · esperando al otro mánager'),
        if (widget.onMatchDecision != null &&
            snapshot?.cancellationActions(userId).contains('CANCEL_ACCEPT') == true)
          const Text('El otro mánager solicitó cancelar el partido.'),
      ]),
    );
  }

  Widget _buildMainButtons() {
    if (widget.liveSnapshot != null) return _buildLiveMainButtons();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Column(
        children: [
          Row(children: [
            Expanded(child: _actionBtn("BOLA", const Color(0xFF10B981), () {
              _saveState();
              setState(() {
                if (balls < 3) {
                  balls++;
                } else {
                  _recordWalk();
                }
              });
            })),
            const SizedBox(width: 6),
            Expanded(child: _actionBtn("STRIKE", const Color(0xFFEF4444), () {
              _saveState();
              setState(() {
                if (strikes < 2) {
                  strikes++;
                } else {
                  _recordOutWithDetails("K", "Ponche (Tirándole)", isStrikeout: true);
                }
              });
            })),
            const SizedBox(width: 6),
            Expanded(
              child: _actionBtn("BATAZO / JUGADA", const Color(0xFFF59E0B), _openBatazoSelector),
            ),
          ]),

          const SizedBox(height: 8),

          Row(children: [
            Expanded(child: _hitBtn("H", "Sencillo", () => recordHit("H", "Sencillo (Hit)"))),
            const SizedBox(width: 6),
            Expanded(child: _hitBtn("H2", "Doble", () => recordHit("H2", "Doble"))),
            const SizedBox(width: 6),
            Expanded(child: _hitBtn("H3", "Triple", () => recordHit("H3", "Triple"))),
            const SizedBox(width: 6),
            Expanded(child: _hitBtn("HR", "Jonrón", () => recordHit("HR", "Jonrón"), isHr: true)),
          ]),
        ],
      ),
    );
  }

  Widget _actionBtn(String title, Color color, VoidCallback onTap) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      onPressed: onTap,
      child: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white)),
    );
  }

  Widget _hitBtn(String title, String subtitle, VoidCallback onTap, {bool isHr = false}) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: isHr ? const Color(0xFF8B5CF6) : const Color(0xFF223040),
        padding: const EdgeInsets.symmetric(vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      onPressed: onTap,
      child: Column(
        children: [
          Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white)),
          Text(subtitle, style: const TextStyle(fontSize: 9, color: Colors.white60)),
        ],
      ),
    );
  }
}


const swlHitOutHoldThirdEnabled =
    bool.fromEnvironment('SWL_HIT_OUT_HOLD_THIRD_ENABLED');

/// Shared form for a batted ball. The caller supplies the authorized snapshot.
Future<Map<String, dynamic>?> showSwlBattedBallForm(
  BuildContext context, {
  required SwlLiveScoreboardSnapshot live,
  required int order,
  required String batterId,
  required String batterName,
  required String batterJersey,
  required String batterCode,
  required bool defensiveError,
  required bool clEnabled,
  List<SwlActiveFielder> fielders = const [],
  bool allowHitOutHoldThird = swlHitOutHoldThirdEnabled,
}) {
  final first = live.firstOccupied;
  final second = live.secondOccupied;
  final third = live.thirdOccupied;
  final withoutError = <String, String>{};
  List<Map<String, dynamic>>? errorCredits;
  List<int?>? reviewedDestinations;
  List<String>? errorRoute;
  int batterBase = 1;
  bool countRunsOnThirdOut = false;
  bool routineOutConfirmed = false;
  int? lastOutSource;

  // Avance sugerido según el tipo de batazo; editable por el mánager.
  // El valor 0 indica que el corredor anotó.
  int destination(int initialBase, int hitBases) {
    final next = initialBase + hitBases;
    return next >= 4 ? 0 : next;
  }
  int? firstTo = first ? destination(1, batterBase) : null;
  int? secondTo = second ? destination(2, batterBase) : null;
  int? thirdTo = third ? destination(3, batterBase) : null;
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, update) {
        Widget choice(String title, int value, List<int> options,
            void Function(int) change, {bool batter = false}) => DropdownButtonFormField<int>(
          key: ValueKey((title, value)),
          initialValue: value,
          decoration: InputDecoration(labelText: title),
          items: [for (final n in options) DropdownMenuItem(
            value: n, child: Text(batter
                ? (defensiveError ? '${n}B por error' : const ['Hit', 'Doble', 'Triple', 'Jonrón'][n - 1])
                : n == 0 ? 'Anota carrera' : n == -4 ? 'Out en home'
                : n < 0 ? 'Out en ${-n}B' : title == 'Corredor en tercera' && n == 3 ? 'Se queda en 3B' : '${n}B'))],
          onChanged: (n) {
            if (n != null) update(() {
              countRunsOnThirdOut = false;
              routineOutConfirmed = false;
              change(n);
            });
          },
        );
        final destinations = [firstTo, secondTo, thirdTo];
        final clSources = clEnabled ? swlClAffectedSources(destinations) : const <int>[];
        withoutError.removeWhere((key, _) =>
          !clEnabled || (key != '0' && !clSources.contains(int.parse(key))));
        final routineEvidence = defensiveError && clEnabled && withoutError.isEmpty
            ? swlRoutineErrorEvidence(batterBase, destinations)
            : null;
        final outCount = destinations.whereType<int>().where((d) => d < 0).length;
        final retired = destinations.indexWhere((d) => d != null && d < 0);
        final outSources = <int>[
          for (var i = 0; i < destinations.length; i++)
            if (destinations[i] != null && destinations[i]! < 0) i + 1,
        ];
        if (lastOutSource != null && !outSources.contains(lastOutSource)) {
          lastOutSource = null;
        }

        final lastRetired = outCount == 1 ? retired : (lastOutSource ?? 0) - 1;
        final forced = lastRetired >= 0 &&
            destinations[lastRetired] == -(lastRetired + 2) &&
            List.generate(lastRetired, (i) => i).every(
              (i) => destinations[i] != null && destinations[i]! >= 0,
            );
        final timePlay = live.outs + outCount == 3 && lastRetired >= 0 && !forced &&
            destinations.skip(lastRetired + 1).contains(0);
        int? runs;
        if (!defensiveError) {
          try {
            final preview = live.playState.hit(
            batterBase: batterBase, firstTo: firstTo,
            secondTo: secondTo, thirdTo: thirdTo,
            countRunsOnThirdOut: timePlay && countRunsOnThirdOut,
          );
            runs = live.isTop ? preview.awayRuns - live.awayRuns :
                preview.homeRuns - live.homeRuns;
          } on StateError {
            // Se revalida abajo con los destinos del anotador.
          }
        }
        if (runs == null) {
          // El error permite conservar bases y registrar varios outs.
          // Para el hit se conserva la validación de un solo out adicional.
          if ((outCount == 1 || defensiveError) && live.outs + outCount <= 3 &&
              batterBase >= 1 && batterBase <= 3) {
            final origins = <int>[if (first) 1, if (second) 2, if (third) 3];
            final moves = <int?>[firstTo, secondTo, thirdTo];
            final occupiedTargets = <int>{batterBase};
            var lastTarget = batterBase;
            var valid = true;
            var candidateRuns = 0;
            for (final origin in origins) {
              final dest = moves[origin - 1];
              if (dest == null) { valid = false; break; }
              final allowed = switch (origin) {
                1 => const [0, 2, 3, -2, -3, -4],
                2 => const [0, 3, -3, -4],
                _ => [0, if (allowHitOutHoldThird) 3, -4],
              };
              if (!allowed.contains(dest) &&
                  !(defensiveError && (dest == -origin || dest == origin))) {
                valid = false; break;
              }
              if (dest < 0) continue;
              final target = dest == 0 ? 4 : dest;
              if (target < lastTarget || (target == lastTarget && target != 4)) {
                valid = false; break;
              }
              lastTarget = target;
              if (dest == 0) {
                candidateRuns++;
              } else if (!occupiedTargets.add(dest)) {
                valid = false; break;
              }
            }
            if (valid) {
              // Con dos outs, la carrera solo vale en jugada de tiempo
              // confirmada y si el tercer out no fue forzado.
              if (live.outs + outCount == 3) {
                candidateRuns = timePlay && countRunsOnThirdOut
                    ? destinations.skip(lastRetired + 1).where((d) => d == 0).length
                    : 0;
              }
              runs = candidateRuns;
            }
          }
        }
        final canSave = !(runs == null ||
            (defensiveError && fielders.isNotEmpty &&
                !listEquals(reviewedDestinations, destinations)) ||
            (outCount > 1 && live.outs + outCount == 3 && lastOutSource == null) ||
            (!defensiveError && outCount > 1) || (!defensiveError && !allowHitOutHoldThird && outCount > 0 && thirdTo == 3));
        void save(Map<String, String> facts) => Navigator.pop(dialogContext, {
          'p_batter_id': batterId,
          if (errorCredits?.isNotEmpty == true)
            swlFieldingPayloadKey: errorCredits,
          if (errorRoute != null) swlFieldingRouteKey: errorRoute,
          if (errorCredits case final credits? when
              swlFieldingReviewed(credits, outCount, requiresError: true))
            'swl_fielding_reviewed': true,
          if (clEnabled) 'cl_evidence': {...facts},
          'p_batter_base': batterBase,
          'p_first_to': firstTo,
          'p_second_to': secondTo,
          'p_third_to': thirdTo,
          if (outCount > 0) 'count_runs_on_third_out': timePlay && countRunsOnThirdOut,
          if (outCount > 1 && live.outs + outCount == 3) 'p_last_out_source': lastOutSource,
        });
        return AlertDialog(
          title: Text(defensiveError ? 'Error defensivo' : 'Batazo'),
          content: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min, children: [
              Text('Turno $order · $batterName  #$batterJersey\n$batterCode'),
              choice(defensiveError ? 'Bateador llega por error' : 'Batazo del bateador', batterBase, [1, 2, 3, if (!defensiveError) 4], (n) {
                batterBase = n;
                if (first) firstTo = destination(1, n);
                if (second) secondTo = destination(2, n);
                if (third) thirdTo = destination(3, n);
              }, batter: true),
              if (first && batterBase != 4) choice('Corredor en primera', firstTo!, [2, 3, 0, if (defensiveError) -1, -2, -3, -4],
                  (n) => firstTo = n),
              if (second && batterBase != 4) choice('Corredor en segunda', secondTo!, [if (defensiveError) 2, 3, 0, if (defensiveError) -2, -3, -4],
                  (n) => secondTo = n),
              if (third && batterBase != 4) choice('Corredor en tercera', thirdTo!, [if (defensiveError || (batterBase < 3 && (allowHitOutHoldThird || !(first && second)))) 3, 0, if (defensiveError) -3, -4],
                  (n) => thirdTo = n),
              if (defensiveError && outCount > 1 && live.outs + outCount == 3)
                DropdownButtonFormField<int>(
                  key: ValueKey('last-out-$lastOutSource-${outSources.join("-")}'),
                  initialValue: lastOutSource,
                  decoration: const InputDecoration(
                    labelText: '¿Cuál corredor fue el último out?',
                  ),
                  items: [
                    for (final source in outSources)
                      DropdownMenuItem<int>(
                        value: source,
                        child: Text('Corredor de ${source == 1 ? "primera" : source == 2 ? "segunda" : "tercera"}'),
                      ),
                  ],
                  onChanged: (source) => update(() {
                    lastOutSource = source;
                    countRunsOnThirdOut = false;
                  }),
                ),
              if (timePlay)
                CheckboxListTile(
                  title: const Text('Las carreras seleccionadas cruzaron antes del tercer out y este no fue forzado'),
                  value: countRunsOnThirdOut,
                  onChanged: (value) => update(() => countRunsOnThirdOut = value == true),
                ),
              if (!defensiveError && outCount > 1)
                const Text(
                  'Esta jugada admite un solo out de corredor.',
                  style: TextStyle(color: Colors.amber, fontSize: 12)),
              if (defensiveError && fielders.isNotEmpty)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.sports_baseball_outlined),
                  title: const Text('Responsable del error'),
                  subtitle: Text(reviewedDestinations == null ||
                      !listEquals(reviewedDestinations, destinations)
                      ? 'Seleccionar en el diamante'
                      : errorCredits!.any((credit) => credit['errors'] == 1)
                          ? 'Error y créditos revisados'
                          : 'Sin identificar · solo error de equipo'),
                  onTap: () async {
                    List<String>? route;
                    final credits = await swlChooseFieldingCredits(
                      context, fielders: fielders, outs: outCount, canChargeError: true,
                      onRoute: (positions) => route = positions,
                    );
                    if (!context.mounted || credits == null) return;
                    update(() {
                      errorCredits = credits;
                      errorRoute = route;
                      reviewedDestinations = List<int?>.of(destinations);
                    });
                  },
                ),
              if (routineEvidence != null)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('El error evitó el out del bateador'),
                  subtitle: clSources.isEmpty ? null : const Text('Sin el error, los corredores permanecían en sus bases.'),
                  value: routineOutConfirmed,
                  onChanged: (value) => update(() => routineOutConfirmed = value == true),
                ),
              if (!defensiveError && !allowHitOutHoldThird && outCount > 0 && thirdTo == 3)
                const Text('El hit con out adicional no admite conservar tercera en este contrato.'),
              if (clEnabled)
                SwlClEvidenceFields(
                  sources: clSources,
                  suggestBatterOut: swlSuggestBatterOut(batterBase, destinations),
                  values: withoutError,
                  onChanged: (source, value) => update(() {
                    routineOutConfirmed = false;
                    if (value == null) {
                      withoutError.remove(source);
                    } else {
                      withoutError[source] = value;
                    }
                  }),
                ),
              if (defensiveError)
                const Text('Se sumará 1 error al equipo a la defensa y 0 hits.',
                  style: TextStyle(color: Colors.amber, fontSize: 12)),
              if (outCount == 1)
                Text(
                  'Retirado: corredor de ${retired == 0 ? 'primera' : retired == 1 ? 'segunda' : 'tercera'} '
                  '· out en ${destinations[retired] == -4 ? 'HOME' : destinations[retired] == -3 ? 'TERCERA' : destinations[retired] == -2 ? 'SEGUNDA' : 'PRIMERA'}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              if (runs != null) Text('Carreras de la jugada: $runs'),
              if (runs == null) const Text('Revisa el orden y los destinos de los corredores',
                  style: TextStyle(color: Colors.redAccent)),
            ],
          )),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext),
                child: const Text('CANCELAR')),
            FilledButton(
              onPressed: canSave ? () => save(routineOutConfirmed && routineEvidence != null ? routineEvidence : withoutError) : null,
              child: Text(defensiveError ? 'REGISTRAR ERROR' : 'CONFIRMAR BATAZO'),
            ),

          ],
        );
      },
    ),
  );
}

/// Used by the manager and spectator scoreboards.
class SwlPlayHistoryList extends StatelessWidget {
  const SwlPlayHistoryList({
    super.key,
    required this.plays,
    required this.awayTeam,
    required this.homeTeam,
    this.awayLogo,
    this.homeLogo,
    this.controller,
    this.favorite,
    this.onPlayerTap,
  });

  final List<SwlScorePlayRecord> plays;
  final String awayTeam;
  final String homeTeam;
  final String? awayLogo;
  final String? homeLogo;
  final ScrollController? controller;
  final bool Function(String)? favorite;
  final void Function(SwlScorePlayRecord)? onPlayerTap;

  @override
  Widget build(BuildContext context) => ListView.builder(
    controller: controller,
    primary: false,
    itemCount: plays.length,
    itemBuilder: (context, index) {
      final play = plays[plays.length - 1 - index];
      final previous = index == 0 ? null : plays[plays.length - index];
      final top = play.isTopInning;
      final startsHalf = previous == null || previous.inning != play.inning ||
          previous.isTopInning != top || previous.hasRecordedHalf != play.hasRecordedHalf;
      final team = top ? awayTeam : homeTeam;
      final notation = play.notation;
      final color = switch (notation) {
        'DP' || 'CS' || 'PO' => Colors.red.shade700,
        'BB' => Colors.teal.shade700,
        'CARRERA' => Colors.green.shade700,
        _ when notation.startsWith('H') => Colors.green.shade700,
        _ when notation.startsWith('E') => Colors.orange.shade800,
        _ => Colors.amber.shade700,
      };
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (startsHalf)
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 5),
              child: Row(children: [
                if (play.hasRecordedHalf) ...[
                  SwlTeamBadge(url: top ? awayLogo : homeLogo, size: 22),
                  const SizedBox(width: 7),
                ],
                Expanded(child: Text(
                  play.hasRecordedHalf
                      ? '${play.inning}.ª ${top ? "ALTA" : "BAJA"} · ${team.toUpperCase()} AL BATE'
                      : 'Entrada sin registrar',
                  style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 12),
                )),
              ]),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
                child: Text(notation, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11)),
              ),
              const SizedBox(width: 8),
              if (favorite case final bool Function(String) isFavorite)
                if (play.playerIds.any(isFavorite))
                  const Icon(Icons.star, color: Colors.amber, size: 15),
              Expanded(child: InkWell(
                onTap: play.batterId == null || onPlayerTap == null ? null : () => onPlayerTap!(play),
                child: Text(
                  '${play.batterName}: ${play.description}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              )),
            ]),
          ),
        ],
      );
    },
  );
}

Future<String?> showSwlGhostRunnerSelector(
  BuildContext context,
  List<(String, String)> eligible,
) => showModalBottomSheet<String>(
  context: context,
  builder: (sheet) => SafeArea(child: Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const ListTile(
        title: Text('Colocar corredor fantasma en segunda',
          style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold)),
      ),
      const Divider(height: 1, indent: 16, endIndent: 16),
      Flexible(child: ListView(shrinkWrap: true, children: [
        ListTile(title: const Text('Último out'), onTap: () => Navigator.pop(sheet, 'LAST_OUT')),
        for (final (id, name) in eligible)
          ListTile(title: Text(name), onTap: () => Navigator.pop(sheet, id)),
      ])),
    ],
  )),
);
