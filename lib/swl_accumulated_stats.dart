import 'swl_agenda_date.dart';
import 'swl_fielding_stats.dart';
import 'swl_game_box_data.dart';

typedef SwlStatsFilter = ({
  DateTime? from,
  DateTime? until,
  String? teamId,
});

class SwlOfficialStatsGame {
  SwlOfficialStatsGame.fromJson(SwlRow source)
    : game = Map<String, dynamic>.from(source['game'] as Map),
      lineups = _rows(source['lineups']),
      events = _withEvidence(_rows(source['events']), _rows(source['evidence'])),
      changes = _rows(source['changes']),
      pitches = _rows(source['pitches']);

  final SwlRow game;
  final List<SwlRow> lineups, events, changes, pitches;
  late final box = SwlGameBoxData(game, events, pitches,
    lineups: lineups, changes: changes);

  static List<SwlRow> _rows(Object? raw) =>
      raw is List ? raw.whereType<Map>().map(SwlRow.from).toList() : [];

  static List<SwlRow> _withEvidence(List<SwlRow> events, List<SwlRow> evidence) {
    final byVersion = <Object?, SwlRow>{};
    for (final row in evidence) {
      final merged = byVersion.putIfAbsent(row['version'], () => {});
      if (row.containsKey('facts')) merged['cl_evidence'] = row;
      if (row['cl_errorless'] case final Map alternative) {
        merged['cl_errorless'] = alternative;
      }
    }
    return [
      for (final event in events)
        if (byVersion[event['version']] case final SwlRow additions)
          {...event, 'event_data': {
            if (event['event_data'] case final Map data) ...data,
            ...additions,
          }}
        else event,
    ];
  }

  String get id => game['id'] as String;
  String get code => game['game_pin'] as String;
  DateTime? get date => swlGameDate(game);
  List<String> get teams => [
    game['away_team_id'] as String, game['home_team_id'] as String,
  ];

  bool hasDefensiveAppearance(String team, String player) =>
      box.fielding[team]?.keys.any((key) => key.$1 == player) == true ||
      box.pitching[team]?.containsKey(player) == true ||
      changes.any((row) => row['team_id'] == team &&
        (row['old_pitcher_id'] == player || row['new_pitcher_id'] == player)) ||
      lineups.any((row) => row['team_id'] == team &&
        (row['pitcher_id'] == player ||
          (row['defensive_positions'] is Map && row['defensive_positions'].containsKey(player))));

  Iterable<String> playerTeams(String id) sync* {
    final undone = {
      for (final event in events)
        if (event['event_type'] == 'UNDO_OUT' && event['event_data'] is Map)
          '${event['event_data']['reverts_version']}',
    };
    for (final (index, team) in teams.indexed) {
      final opponent = teams[1 - index];
      if (hasDefensiveAppearance(team, id) ||
          box.batting[team]?.containsKey(id) == true ||
          events.any((row) {
            if (undone.contains('${row['version']}') || row['event_data'] is! Map) return false;
            final data = row['event_data'] as Map;
            return (row['batting_team_id'] == team &&
                (const ['runner_id','out_runner_id','incoming_player_id','outgoing_player_id']
                    .any((key) => data[key] == id) ||
                 (data['scoring_player_ids'] is List && data['scoring_player_ids'].contains(id)) ||
                 (data['out_runner_ids'] is List && data['out_runner_ids'].contains(id)))) ||
                (row['batting_team_id'] == opponent && data['pitcher_id'] == id);
          })) {
        yield team;
      }
    }
  }
}

class SwlAccumulatedStats {
  SwlAccumulatedStats(
    Iterable<SwlOfficialStatsGame> source, {
    String? playerId,
    String? teamId,
    required SwlStatsFilter filter,
  }) {
    final seen = <(String, String)>{};
    for (final row in source) {
      final date = row.date;
      if (row.game['status'] != 'OFFICIAL' ||
          (filter.from != null && (date == null || date.isBefore(filter.from!))) ||
          (filter.until != null && (date == null || !date.isBefore(filter.until!)))) continue;
      final represented = playerId != null ? row.playerTeams(playerId) : row.teams;
      final matched = represented.where((team) =>
          (teamId == null || team == teamId) &&
          (filter.teamId == null || team == filter.teamId)).toSet();
      // A conflicting historical identity is never counted for two teams.
      if (playerId != null && represented.toSet().length > 1) {
        if (matched.isNotEmpty) ambiguousParticipation = true;
        continue;
      }
      for (final team in matched) {
        if (!seen.add((row.id, team))) continue;
        history.add((row, team));
        _add(row, team, playerId);
      }
    }
    history.sort((a, b) => swlCompareRecentGames(a.$1.game, b.$1.game));
  }

  final history = <(SwlOfficialStatsGame, String)>[];
  final batting = List<int>.filled(11, 0);
  final fieldingByPosition = <String, SwlFieldingLine>{};
  SwlFieldingLine get fielding => fieldingByPosition.values.fold(
    const SwlFieldingLine(), (total, line) => total + line,
  );
  /// Rates require independently verified coverage for every included team/game.
  /// Matching outs alone does not prove that all assists were captured.
  double? fieldingPercentage() {
    if (ambiguousParticipation || history.isEmpty || history.any((entry) =>
        !entry.$1.box.hasVerifiedFieldingCoverage(entry.$1.game, entry.$2))) {
      return null;
    }
    final line = fielding;
    final completed = line.putouts + line.assists;
    final chances = completed + line.errors;
    return chances == 0 ? null : completed / chances;
  }

  String get fieldingPercentageLabel {
    final ratio = fieldingPercentage();
    return ratio == null ? '—' : '${(ratio * 100).toStringAsFixed(2)} %';
  }

  int wins = 0, losses = 0, ties = 0, fieldingAppearances = 0;
  int get gamesWithUnreconciledFielding => history.where(
    (entry) => entry.$1.box.fieldingCoverageMessage(entry.$1.game, entry.$2) != null,
  ).length;
  int fieldingGamesWithCredits = 0;
  String get fieldingCreditLabel => [
    'PO ${SwlFieldingLine.minimumLabel(fielding.putouts)}',
    'A ${SwlFieldingLine.minimumLabel(fielding.assists)}',
    'E ${SwlFieldingLine.minimumLabel(fielding.errors)}',
    'DP ${SwlFieldingLine.minimumLabel(fielding.doublePlays)}',
  ].join(' · ');
  int battingCycles = 0, multiHomeRunGames = 0, fourHitGames = 0;
  int fiveStrikeoutGames = 0, tenStrikeoutGames = 0;
  int _pitchOuts = 0;
  bool _hasPitchingAppearance = false;
  int _hits = 0, _walks = 0;
  final _pitchColumns = <int, int>{};
  final _minimumPitchColumns = <int>{};
  int _teamErrors = 0;
  bool _knownTeamErrors = true;
  int _officialTeamHits = 0, _officialTeamRuns = 0;
  bool _teamRunsKnown = true;
  bool _teamHitsKnown = true, _collective = false, _battingConflict = false;
  bool _battingIncomplete = false, _runsIncomplete = false, _rbiIncomplete = false;
  bool _whipIncomplete = false, _outsIncomplete = false, _decisionIncomplete = false;
  bool ambiguousParticipation = false;

  void _add(SwlOfficialStatsGame row, String team, String? player) {
    final box = row.box;
    final side = team == row.teams.first ? 'away' : 'home';
    final opposite = side == 'away' ? 'home' : 'away';
    final runs = row.game['${side}_runs'];
    final allowed = row.game['${opposite}_runs'];
    if (player == null) {
      _collective = true;
      if (row.game['${side}_hits'] case final int hits) {
        _officialTeamHits += hits;
      } else {
        _teamHitsKnown = false;
      }
      if (runs is int) {
        _officialTeamRuns += runs;
      } else {
        _teamRunsKnown = false;
      }
      if (runs is int && allowed is int) {
        if (runs > allowed) { wins++; }
        else if (runs < allowed) { losses++; }
        else { ties++; }
      } else {
        _decisionIncomplete = true;
      }
      if (row.game['${side}_errors'] case final int errors) {
        _teamErrors += errors;
      } else {
        _knownTeamErrors = false;
      }
    }
    final credits = box.fielding[team]?.entries
        .where((entry) => player == null || entry.key.$1 == player);
    if (credits != null && credits.isNotEmpty) {
      fieldingGamesWithCredits++;
      for (final entry in credits) {
        final (_, position) = entry.key;
        fieldingByPosition.update(position, (line) => line + entry.value,
            ifAbsent: () => entry.value);
      }
    }
    if (player != null && row.hasDefensiveAppearance(team, player)) {
      fieldingAppearances++;
    }
    final allBatting = box.batting[team] ?? {};
    final collective = SwlGameBoxData.total(allBatting.values, 11);
    final values = player == null ? collective : allBatting[player];
    if (player != null && values != null) {
      final singles = values[3] - values[4] - values[5] - values[6];
      if (singles > 0 && values[4] > 0 && values[5] > 0 && values[6] > 0) battingCycles++;
      if (values[6] >= 2) multiHomeRunGames++;
      if (values[3] >= 4) fourHitGames++;
    }
    for (var i = 0; i < batting.length; i++) {
      batting[i] += values?[i] ?? 0;
    }
    _battingIncomplete |= !box.hasSupportedBattingLine(row.game, team);
    _battingConflict |= box.hasConflictingBattingHits(row.game, team);
    _runsIncomplete |= box.incompleteRuns.contains(team);
    _rbiIncomplete |= box.incompleteRbi.contains(team);
    final data = box.pitching[team];
    if (player != null &&
        data?.containsKey(player) != true &&
        (box.runCredit.charged[team]?.containsKey(player) != true) &&
        !row.lineups.any((lineup) => lineup['team_id'] == team &&
            (lineup['pitcher_id'] == player ||
             (lineup['defensive_positions'] is Map &&
              lineup['defensive_positions'][player] == 'P'))) &&
        !row.changes.any((change) => change['team_id'] == team &&
            (change['old_pitcher_id'] == player ||
             change['new_pitcher_id'] == player)) &&
        box.knownBattersFaced(team, player) == 0) return;
    _hasPitchingAppearance = true;
    final raw = player == null
        ? SwlGameBoxData.total(data?.values ?? const <List<int>>[], 10)
        : data?[player];
    _pitchOuts += raw?[0] ?? 0;
    _hits += raw?[1] ?? 0;
    _walks += raw?[4] ?? 0;
    final line = box.pitchingLine(team, pitcher: player, runsAllowed: allowed is int ? allowed : 0);
    final missingRows = !box.hasCompletePitchRows(team, player);
    if (player != null) {
      final strikeoutCell = line[5];
      final strikeouts = int.tryParse(strikeoutCell.replaceFirst('≥', ''));
      if (strikeouts != null) {
        if (strikeouts >= 5) fiveStrikeoutGames++;
        if (strikeouts >= 10) tenStrikeoutGames++;
      }
    }
    const creditedColumns = {1, 4, 5, 6, 7, 8, 9};
    _outsIncomplete |= !box.hasCompletePitchingOuts(team, player);
    _whipIncomplete |= !box.hasCompleteWhipInputs(team, player);
    for (final i in const [1, 2, 3, 4, 5, 6, 7, 8, 9, 12]) {
      final cell = line[i];
      final minimum = cell.startsWith('≥');
      final value = i == 12
          ? box.knownBattersFaced(team, player)
          : int.tryParse(minimum ? cell.substring(1) : cell);
      if (value != null) {
        _pitchColumns.update(i, (n) => n + value, ifAbsent: () => value);
      }
      if (value == null || minimum ||
          (i == 2 && player == null && allowed is! int) ||
          (i == 12 && !box.hasCompleteBattersFaced(team, player)) ||
          (missingRows && creditedColumns.contains(i))) {
        _minimumPitchColumns.add(i);
      }
    }
  }

  String _pitch(int i) {
    final value = _pitchColumns[i] ?? 0;
    if (_minimumPitchColumns.contains(i)) return value > 0 ? '≥$value' : '—';
    return '$value';
  }

  String get battingLabel {
    if (history.isEmpty || ambiguousParticipation) return '—';
    String value(int i) => switch (i) {
      3 when _collective && _teamHitsKnown => '$_officialTeamHits',
      2 when _collective && _teamRunsKnown => '$_officialTeamRuns',
      2 when _runsIncomplete => SwlFieldingLine.minimumLabel(batting[i]),
      7 when _rbiIncomplete => SwlFieldingLine.minimumLabel(batting[i]),
      _ when _battingConflict => '—',
      _ when _battingIncomplete => SwlFieldingLine.minimumLabel(batting[i]),
      _ => '${batting[i]}',
    };
    return [
      for (final (i, label) in SwlGameBoxData.battingLabels.take(11).indexed)
        '$label ${value(i)}',
      'AVE ${_battingIncomplete ? '—' : SwlGameBoxData.average(batting)}',
    ].join(' · ');
  }

  String get pitchingLabel {
    if (!_hasPitchingAppearance || ambiguousParticipation) return '—';
    final cl = int.tryParse(_pitch(3));
    final outsKnown = !_outsIncomplete;
    final hasOuts = outsKnown && _pitchOuts > 0;
    return [
      'IP ${outsKnown ? SwlGameBoxData.ip(_pitchOuts) :
          _pitchOuts > 0 ? '≥${SwlGameBoxData.ip(_pitchOuts)}' : '—'}',
      for (final i in const [1,2,3,4,5,6,7,8,9])
        '${SwlGameBoxData.pitchingLabels[i]} ${_pitch(i)}',
      'ERA ${hasOuts && cl != null ? (18 * cl / _pitchOuts).toStringAsFixed(2) : '—'}',
      'WHIP ${hasOuts && !_whipIncomplete ? (3 * (_hits + _walks) / _pitchOuts).toStringAsFixed(2) : '—'}',
      'BF ${_pitch(12)}',
    ].join(' · ');
  }

  String get winRate => wins + losses == 0 || _decisionIncomplete
      ? '—' : '${(100 * wins / (wins + losses)).toStringAsFixed(1)}%';
  String get teamErrors => history.isEmpty || !_knownTeamErrors ? '—' : '$_teamErrors';
}
