import 'swl_fielding_stats.dart';
import 'swl_history_events.dart';
import 'swl_lineup_identity.dart';
import 'swl_pitch_run_credit.dart';

typedef SwlRow = Map<String, dynamic>;

typedef SwlAwardPitchingCredit = ({
  String gameId,
  String playerId,
  String teamId,
  String status,
  int? outs,
  int? hits,
  int? walks,
  int? strikeouts,
  int? earnedRuns,
});

int swlStat(Object? value) => value is num ? value.toInt() : 0;

/// Recovers RBI only from a recorded home run with its scoring total.
int? swlRecordedBattingRbi(
  Object? kind,
  Map data, {
  required bool allowHomeRunRecovery,
}) {
  for (final key in ['rbi', 'rbis']) {
    final value = data[key];
    if (value is int && value >= 0 && value <= 4) return value;
  }
  final runs = switch (data['runs']) {
    final int count => count,
    final String count when count.length == 1 => int.tryParse(count),
    _ => null,
  };
  if (kind == 'HIT' && data['batter_base'].toString() == '4') {
    return allowHomeRunRecovery && runs != null && runs >= 1 && runs <= 4
        ? runs
        : null;
  }
  return runs == 0 ? 0 : null;
}

/// Substitution events arrive in game-version order. For each slot the first
/// outgoing player is the starter, even when the saved lineup is now edited.
List<({int? order, String playerId})> swlBoxBattingOrder(
  Object? lineup,
  Iterable<SwlRow> substitutions,
  Iterable<String> battingIds,
) {
  final groups = <int, Set<String>>{};
  final unknown = <String>{};
  for (final substitution in substitutions) {
    final order = int.tryParse('${substitution['batting_order']}');
    final players = [
      substitution['outgoing_player_id'],
      substitution['incoming_player_id'],
    ].whereType<String>().where((id) => id.isNotEmpty);
    if (order == null || order < 1) {
      unknown.addAll(players);
    } else {
      groups.putIfAbsent(order, () => <String>{}).addAll(players);
    }
  }
  for (final slot in swlConfirmedBattingSlots(lineup)) {
    final order = (slot['order'] ?? slot['batting_order']) as int;
    groups.putIfAbsent(order, () => <String>{}).add(slot['player_id'].toString());
  }
  final orders = groups.keys.toList()..sort();
  final seen = <String>{};
  return [
    for (final order in orders)
      for (final id in groups[order]!)
        if (seen.add(id)) (order: order, playerId: id),
    for (final id in [...unknown, ...battingIds])
      if (seen.add(id)) (order: null, playerId: id),
  ];
}

/// Orders appearances for the screen and exports using recorded changes.
List<({String id, String? role})> swlBoxPitcherOrder(
  Iterable<SwlRow> changes,
  Iterable<String> creditedPitchers,
  String? currentPitcher,
  Map<String, int> firstPitchVersion,
) {
  final orderedChanges = changes.where((row) => row['version'] is int).toList()
    ..sort((a, b) => (a['version'] as int).compareTo(b['version'] as int));
  final pitchers = <String>{
    ...creditedPitchers,
    if (currentPitcher != null) currentPitcher,
  };
  final entrants = <String>{};
  final versions = <String, int>{...firstPitchVersion};
  for (final change in orderedChanges) {
    final version = change['version'] as int;
    if (change['old_pitcher_id'] case final String id) {
      pitchers.add(id);
      versions.putIfAbsent(id, () => version - 1);
    }
    if (change['new_pitcher_id'] case final String id) {
      pitchers.add(id);
      entrants.add(id);
      versions.update(id, (old) => old < version ? old : version, ifAbsent: () => version);
    }
  }
  final starter = orderedChanges.isEmpty
      ? (changes.isEmpty && pitchers.length == 1 ? currentPitcher : null)
      : orderedChanges.first['old_pitcher_id'];
  final ids = pitchers.toList()
    ..sort((a, b) {
      if (a == starter && b != starter) return -1;
      if (b == starter && a != starter) return 1;
      final byVersion = (versions[a] ?? 0x7fffffff).compareTo(versions[b] ?? 0x7fffffff);
      return byVersion != 0 ? byVersion : a.compareTo(b);
    });
  return [
    for (final id in ids)
      (id: id, role: id == starter ? 'Abridor' : entrants.contains(id) ? 'Relevista' : null),
  ];
}

class SwlGameBoxData {
  static const pitchingEraInnings = 6;
  final String? _officialGameId;
  late final SwlPitchRunCredit runCredit;
  final Map<String, Map<String, List<int>>> batting = {};
  final Map<String, Map<String, List<int>>> pitching = {};
  final Map<String, List<int?>> innings = {};
  final fielding = <String, Map<(String, String), SwlFieldingLine>>{};
  final Set<String> incompletePitching = {};
  final _battersFaced = <String, Map<String, int>>{};
  final _teamBattersFaced = <String, int>{};
  final _unassignedBatters = <String>{};
  final _unknownBattersFaced = <String>{};
  final _unknownPitchRows = <String, Set<String?>>{};
  final _unknownOuts = <String, Set<String?>>{};
  final _unknownBaserunners = <String, Set<String?>>{};
  final _unknownAwardStrikeouts = <String, Set<String?>>{};
  final _ambiguousAwardPitching = <String>{};
  final Set<String> incompleteRuns = {};
  final Set<String> incompleteRbi = {};

  final unassignedDefensiveOuts = <String, int>{};
  final contradictoryDefensiveOuts = <String>{};

  // Only these event fields establish how many outs this play added.
  // A half-inning's cumulative count cannot establish individual opportunities.
  static int? _recordedDefensiveOuts(Object? action, Map data) {
    if (data['outs_added'] case final int count when count >= 0 && count <= 3) {
      return count;
    }
    return switch (action) {
      'OUT' || 'RUNNER_OUT' || 'SACRIFICE_FLY' => 1,
      'DOUBLE_PLAY' => 2,
      'STRIKE' when data['plate_appearance_completed'] == true => 1,
      _ => null,
    };
  }

  final _unreviewedDefense = <String>{};
  final _expectedDefensiveOuts = <String, Set<int>>{};

  bool hasVerifiedFieldingCoverage(SwlRow game, String team) {
    final expected = _expectedDefensiveOuts[team];
    final recorded = fielding[team]?.values.fold<int>(0, (sum, line) => sum + line.putouts);
    return game['status'] == 'OFFICIAL' && !_unreviewedDefense.contains(team) &&
        fieldingCoverageMessage(game, team) == null &&
        expected != null && expected.length == 1 && expected.single == recorded;
  }

  String? fieldingCoverageMessage(SwlRow game, String team) {
    if (game['status'] != 'OFFICIAL') return null;
    final missingOuts = unassignedDefensiveOuts[team] ?? 0;
    final outMessage = contradictoryDefensiveOuts.contains(team)
        ? 'Hay jugadas con más PO registrados que outs.'
        : missingOuts > 0 ? 'Outs sin atribución individual: $missingOuts.' : null;
    final errorMessage = _fieldingErrorCoverageMessage(game, team);
    final messages = [outMessage, errorMessage].whereType<String>();
    return messages.isEmpty ? null : messages.join(' ');
  }

  String? _fieldingErrorCoverageMessage(SwlRow game, String team) {
    final side = team == game['home_team_id'] ? 'home' : 'away';
    final official = game['${side}_errors'];
    if (official is! int || official < 0) {
      return 'Errores del equipo sin total oficial verificable.';
    }
    final credited = fielding[team]?.values.fold<int>(0, (sum, line) => sum + line.errors) ?? 0;
    if (credited > official) return 'Los errores individuales registrados exceden el total oficial.';
    if (credited < official) return 'Errores atribuidos: $credited de $official oficiales.';
    return null;
  }

  static const battingLabels = [
    'PA',
    'VB',
    'CA',
    'H',
    '2B',
    '3B',
    'HR',
    'CE',
    'BB',
    'K',
    'SF',
    'AVE',
  ];
  bool hasCompleteBattingHits(SwlRow game, String team) {
    final side = team == game['home_team_id'] ? 'home' : 'away';
    final official = game['${side}_hits'];
    return official is int &&
        official == total(batting[team]?.values ?? const [], 11)[3];
  }

  bool hasSupportedBattingLine(SwlRow game, String team) =>
      hasCompleteBattingHits(game, team) &&
      (batting[team]?.values.any((row) => row.first > 0) ?? false);

  bool hasConflictingBattingHits(SwlRow game, String team) {
    final side = team == game['home_team_id'] ? 'home' : 'away';
    final official = game['${side}_hits'];
    return official is int &&
        total(batting[team]?.values ?? const [], 11)[3] > official;
  }

  List<String> battingReportLine(SwlRow game, String team, {String? player}) {
    final side = team == game['home_team_id'] ? 'home' : 'away';
    final rows = batting[team] ?? const <String, List<int>>{};
    final values = player == null ? total(rows.values, 11)
        : rows[player] ?? List<int>.filled(11, 0);
    final complete = hasSupportedBattingLine(game, team);
    final conflicting = hasConflictingBattingHits(game, team);
    return [
      for (final (index, value) in values.indexed)
        switch (index) {
          2 when player == null => game['${side}_runs']?.toString() ?? '—',
          3 when player == null => game['${side}_hits']?.toString() ??
              SwlFieldingLine.minimumLabel(value),
          2 when incompleteRuns.contains(team) => '—',
          7 when incompleteRbi.contains(team) => '—',
          _ when conflicting => '—',
          _ when !complete => SwlFieldingLine.minimumLabel(value),
          _ => '$value',
        },
      complete ? average(values) : '—',
    ];
  }

  static const pitchingLabels = [
    'IP',
    'H',
    'C',
    'CL',
    'BB',
    'K',
    'HR',
    'B',
    'S',
    'P',
    'ERA',
    'WHIP',
    'BF',
  ];
  static const contact = {
    'HIT',
    'OUT',
    'SACRIFICE_FLY',
    'DOUBLE_PLAY',
    'COMPOUND_OUT',
    'ERROR',
  };

  SwlGameBoxData(
    SwlRow game,
    List<SwlRow> events,
    List<SwlRow> pitches, {
    List<SwlRow> changes = const [],
    List<SwlRow> lineups = const [],
  }) : _officialGameId = game['status'] == 'OFFICIAL' &&
            game['id'] is String && (game['id'] as String).isNotEmpty
        ? game['id'] as String : null {

    final maxVersion = swlHistoryVersion(game['version']) ?? (1 << 62);
    final allowHomeRunRbiRecovery = !events.any((event) =>
        (event['event_type'] == 'BASE_APPEAL' || event['event_type'] == 'UNDO_APPEAL') &&
        (swlHistoryVersion(event['version']) ?? 0) <= maxVersion);
    final appeals = swlEffectiveAppealEvents(events, maxVersion);
    events = appeals.events;
    incompleteRuns.addAll(appeals.unresolvedTeams);
    incompleteRbi.addAll(appeals.unresolvedTeams);
    pitches = _creditDefensiveErrors(game, events, pitches, changes, lineups);
    final home = game['home_team_id'];
    final away = game['away_team_id'];
    final versions = {for (final e in events) e['version']: e};
    final undone = {
      for (final e in events)
        if (e['event_type'] == 'UNDO_OUT' && e['event_data'] is Map)
          int.tryParse('${e['event_data']['reverts_version']}'),
    };
    runCredit = SwlPitchRunCredit(game, events, pitches, undone,
      unresolvedOffense: appeals.unresolvedTeams,
      appealedOffense: {
        for (final e in events)
          if (e['event_data'] is Map && e['event_data']['appeal_applied_version'] != null)
            if (e['batting_team_id'] case final String team) team,
      });
    final credits = <Object?, List<SwlRow>>{};
    for (final pitch in pitches) {
      (credits[pitch['version']] ??= []).add(pitch);
    }
    for (final (team, side) in [(home, 'home'), (away, 'away')]) {
      if (team is! String) continue;
      final inning = swlStat(game['inning']);
      final played = game['status'] == 'SCHEDULED'
          ? 0
          : side == 'home' && game['is_top'] == true
          ? inning - 1
          : inning;
      innings[team] = List<int?>.filled(played < 0 ? 0 : played, 0);
    }
    final creditedVersions = <int>{};
    for (final event in events) {
      if (undone.contains(event['version'])) continue;
      final team = event['batting_team_id'];
      if (team is! String || (team != home && team != away)) continue;
      final defense = (team == home ? away : home) as String;
      final type = event['event_type'];
      final d = event['event_data'];
      _recordAdvancedPitching(defense, type, d, credits[event['version']]);
      if (d is! Map) continue;
      if (event['version'] case final int version when creditedVersions.add(version)) {
        final credits = swlFieldingCredits(
          d['fielding_credits'], doublePlay: swlIsDoublePlayEvent(type, d),
        );
        final earned = credits.values.fold<int>(0, (sum, line) => sum + line.putouts);
        if (_recordedDefensiveOuts(type, d) case final int recorded) {
          if (earned > recorded) {
            contradictoryDefensiveOuts.add(defense);
          } else if (earned < recorded) {
            unassignedDefensiveOuts.update(defense, (total) => total + recorded - earned,
              ifAbsent: () => recorded - earned);
          }
        }

        final recorded = _recordedDefensiveOuts(type, d);
        if ((recorded ?? 0) > 0 || type == 'ERROR' || (type == 'COMPOUND_OUT' && swlIsMixedBatted(d) && d['errors_added'] != 0) || credits.isNotEmpty) {
          final raw = d['fielding_credits'];
          if (raw is List && raw.isNotEmpty && raw.length == credits.length &&
              raw.every((row) => row is Map &&
                row['reviewed_credit_count'] == raw.length &&
                row['official_team_outs'] is int)) {
            final counts = _expectedDefensiveOuts.putIfAbsent(defense, () => {});
            for (final row in raw.cast<Map>()) {
              counts.add(row['official_team_outs'] as int);
            }
          } else {
            _unreviewedDefense.add(defense);
          }
        }
        if (credits.isNotEmpty && (recorded == null || earned <= recorded)) {
          final teamFielding = fielding.putIfAbsent(defense, () => {});
          for (final entry in credits.entries) {
            teamFielding.update(entry.key, (line) => line + entry.value,
                ifAbsent: () => entry.value);
          }
        }
      }
      final complete = d['plate_appearance_completed'] == true;
      final hit = type == 'HIT' || (type == 'COMPOUND_OUT' && swlMixedHitBases(d) > 0);
      final walk = type == 'BALL' && complete;
      final k = (type == 'STRIKE' || swlIsDroppedStrike(type, d)) && complete;
      final compound = type == 'COMPOUND_OUT';
      final sf = type == 'SACRIFICE_FLY' || (compound && swlCompoundSacrifice(d));
      final vb =
          hit || k || const {'OUT', 'DOUBLE_PLAY', 'ERROR'}.contains(type) ||
          (compound && swlCompoundAtBat(d));
      final scorers = d['scoring_player_ids'];
      final identifiedRuns = scorers is List
          ? scorers.whereType<String>().length
          : 0;
      final runs = d['runs'] is num
          ? swlStat(d['runs'])
          : type == 'RUN'
          ? 1
          : identifiedRuns;
      final half = swlStat(event['inning']) - 1;
      final cells = innings[team]!;
      if (half >= 0 && half < cells.length) cells[half] = cells[half]! + runs;
      if (scorers is List) {
        for (final id in scorers.whereType<String>()) {
          _row(batting, team, id, 11)[2]++;
        }
      }
      if (runs != identifiedRuns) {
        incompleteRuns.add(team);
      }
      final rbi = swlRecordedBattingRbi(type, d, allowHomeRunRecovery: allowHomeRunRbiRecovery);
      final homeRun = type == 'HIT' && d['batter_base'].toString() == '4';
      if (rbi == null && (hit || walk || sf || compound) &&
          (homeRun || runs > 0 || (_officialGameId != null && !d.containsKey('runs')))) {
        incompleteRbi.add(team);
      }
      if (d['batter_id'] case final String id when vb || walk || sf) {
        final row = _row(batting, team, id, 11);
        row[0]++;
        if (vb) row[1]++;
        if (hit) {
          row[3]++;
          final bases = swlStat(d['batter_base']);
          if (bases >= 2 && bases <= 4) row[bases + 2]++;
        }
        row[7] += rbi ?? 0;
        if (walk) row[8]++;
        if (k) row[9]++;
        if (sf) row[10]++;
      }
      if ((contact.contains(type) ||
              const {'BALL', 'STRIKE', 'FOUL'}.contains(type)) &&
          !credits.containsKey(event['version'])) {
        incompletePitching.add(defense);
        final owner = d['pitcher_id'];
        (_unknownPitchRows[defense] ??= {}).add(owner is String ? owner : null);
      }
    }
    for (final p in pitches) {
      if (undone.contains(p['version'])) continue;
      final e = versions[p['version']];
      final offense = e?['batting_team_id'];
      final id = p['pitcher_id'];
      if (id is! String || (offense != home && offense != away)) continue;
      final team = (offense == home ? away : home) as String;
      final row = _row(pitching, team, id, 10);
      row[0] += swlStat(p['outs']);
      row[1] += swlStat(p['hits']);
      row[4] += swlStat(p['walks']);
      row[5] += swlStat(p['strikes_out']);
      final type = e?['event_type'];
      final d = e?['event_data'];
      if (type == 'HIT' && d is Map && d['batter_base'] == 4) row[6]++;
      if (d is Map && swlIsDroppedStrike(type, d)) {
        // A 105 event is exactly one pitched strike, not batted contact.
        // Count it once even on legacy rows without per-pitch columns.
        row[8]++;
        row[9]++;
      } else if (p['pitch_count'] is num &&
          p['pitch_balls'] is num &&
          p['pitch_strikes'] is num &&
          p['pitch_in_play'] is num &&
          p['pitch_count'] ==
              swlStat(p['pitch_balls']) +
                  swlStat(p['pitch_strikes']) +
                  swlStat(p['pitch_in_play'])) {
        row[7] += swlStat(p['pitch_balls']);
        row[8] += swlStat(p['pitch_strikes']);
        row[9] += swlStat(p['pitch_count']);
      } else if (type == 'BALL') {
        row[7]++;
        row[9]++;
      } else if (type == 'STRIKE' || type == 'FOUL') {
        row[8]++;
        row[9]++;
      } else if (contact.contains(type)) {
        row[9]++;
      }
    }
    for (final (team, side) in [(home, 'home'), (away, 'away')]) {
      if (team is! String) continue;
      final runs = swlStat(game['${side}_runs']);
      final cells = innings[team]!;
      final stored = game['${side}_innings'];
      final storedValid =
          stored is List &&
          stored.isNotEmpty &&
          stored.every((v) => v is int && v >= 0) &&
          stored.fold<int>(0, (sum, v) => sum + swlStat(v)) == runs;
      if (storedValid) {
        for (var i = 0; i < cells.length && i < stored.length; i++) {
          cells[i] = swlStat(stored[i]);
        }
        for (var i = stored.length; i < cells.length; i++) {
          cells[i] = 0;
        }
      } else if (cells.fold<int>(0, (sum, n) => sum + (n ?? 0)) != runs) {
        innings[team] = List<int?>.filled(cells.length, null);
      }
      final individual = batting[team]?.values ?? const <List<int>>[];
      if (individual.fold<int>(0, (sum, row) => sum + row[2]) != runs) {
        incompleteRuns.add(team);
        if (cells.any((cell) => cell == null)) incompleteRbi.add(team);
      }
    }
  }

  void _recordAdvancedPitching(
    String defense,
    Object? type,
    Object? data,
    List<SwlRow>? credits,
  ) {
    final pitch = credits?.length == 1 ? credits!.single : null;
    final details = data is Map ? data : const {};
    final rowOwner = pitch?['pitcher_id'];
    final eventOwner = details['pitcher_id'];
    final owner = switch ((rowOwner, eventOwner)) {
      (final String row, final String event) when row != event => null,
      (final String row, _) => row,
      (null, final String event) when credits == null => event,
      _ => null,
    };
    if (credits != null && (credits.length != 1 || owner == null)) {
      _ambiguousAwardPitching.add(defense);
    }
    final complete = details['plate_appearance_completed'];
    final isCountEvent = type == 'BALL' || type == 'STRIKE';
    final terminalCredit = switch (type) {
      'BALL' => pitch?['walks'],
      'STRIKE' => pitch?['strikes_out'],
      _ => null,
    };
    final appearance = contact.contains(type) ||
        (isCountEvent && (complete == true ||
            (complete == null && terminalCredit == 1)));
    final ambiguousCount =
        isCountEvent && complete == null && terminalCredit == null;
    if (appearance) {
      _teamBattersFaced.update(defense, (n) => n + 1, ifAbsent: () => 1);
      if (owner == null) {
        _unassignedBatters.add(defense);
      } else {
        final pitchers = _battersFaced.putIfAbsent(defense, () => {});
        pitchers.update(owner, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    if (ambiguousCount) _unknownBattersFaced.add(defense);
    if (type == 'STRIKE' && (appearance || ambiguousCount) &&
        (pitch?['strikes_out'] is! int || owner == null ||
         swlStat(pitch?['strikes_out']) < 0 || swlStat(pitch?['strikes_out']) > 1)) {
      (_unknownAwardStrikeouts[defense] ??= {}).add(owner);
    }

    final canRecordOut = appearance || ambiguousCount || type == 'RUNNER_OUT';
    if ((canRecordOut || pitch != null) &&
        (pitch?['outs'] is! int || owner == null)) {
      (_unknownOuts[defense] ??= {}).add(owner);
    }
    final canPutOnBase = type == 'HIT' ||
        (type == 'BALL' && (appearance || ambiguousCount));
    if ((canPutOnBase || pitch != null) &&
        (pitch?['hits'] is! int || pitch?['walks'] is! int || owner == null)) {
      (_unknownBaserunners[defense] ??= {}).add(owner);
    }
  }

  /// Señala jugadas que pueden afectar el premio y no se pudieron atribuir
  /// a ningún lanzador con fila verificable en este equipo.
  bool hasUnattributedAwardPitching(String team) {
    final credited = pitching[team];
    return _ambiguousAwardPitching.contains(team) ||
        _unassignedBatters.contains(team) ||
        [
          _unknownPitchRows[team],
          _unknownOuts[team],
          _unknownBaserunners[team],
          _unknownAwardStrikeouts[team],
        ].whereType<Set<String?>>().any((owners) => owners.any(
          (owner) => owner == null || credited?.containsKey(owner) != true,
        ));
  }

  /// Créditos por partido, equipo representado y lanzador para calcular premios.
  /// Una cifra sin cobertura se conserva como null incluso si hay un subtotal.
  Iterable<SwlAwardPitchingCredit> get awardPitchingCredits sync* {
    final gameId = _officialGameId;
    if (gameId == null) return;
    for (final team in pitching.entries) {
      for (final pitcher in team.value.entries) {
        final teamId = team.key;
        final playerId = pitcher.key;
        final row = pitcher.value;
        final hasRows = !_ambiguousAwardPitching.contains(teamId) &&
            hasCompletePitchRows(teamId, playerId);
        final hasBaserunners = hasRows && hasCompleteWhipInputs(teamId, playerId);
        yield (
          gameId: gameId,
          playerId: playerId,
          teamId: teamId,
          status: 'OFFICIAL',
          outs: hasRows && hasCompletePitchingOuts(teamId, playerId) ? row[0] : null,
          hits: hasBaserunners ? row[1] : null,
          walks: hasBaserunners ? row[4] : null,
          strikeouts: hasRows && !_incomplete(_unknownAwardStrikeouts, teamId, playerId)
              ? row[5] : null,
          earnedRuns: hasRows ? runCredit.cleanRuns(teamId, playerId) : null,
        );
      }
    }
  }

  List<String> pitchingLine(String team, {String? pitcher, required int runsAllowed}) {
    const size = 10;
    final pitchers = pitching[team];
    final row = pitcher == null
        ? total(pitchers?.values ?? const <List<int>>[], size)
        : pitchers?[pitcher] ?? List<int>.filled(size, 0);
    final outs = row[0];
    final clean = pitcher == null
        ? runCredit.cleanTotal(team)
        : runCredit.cleanRuns(team, pitcher);
    final hasInnings = outs > 0 && hasCompletePitchingOuts(team, pitcher);
    final bf = hasCompleteBattersFaced(team, pitcher)
        ? '${knownBattersFaced(team, pitcher)}'
        : '—';
    return [
      ip(outs),
      '${row[1]}',
      pitcher == null ? '$runsAllowed' : runCredit.runsLabel(team, pitcher),
      pitcher == null ? runCredit.cleanTotalLabel(team) : runCredit.cleanLabel(team, pitcher),
      for (final n in row.skip(4)) '$n',
      hasInnings && clean != null ? (3 * pitchingEraInnings * clean / outs).toStringAsFixed(2) : '—',
      hasInnings && hasCompleteWhipInputs(team, pitcher)
          ? (3 * (row[1] + row[4]) / outs).toStringAsFixed(2)
          : '—',
      bf,
    ];
  }

  bool hasCompletePitchRows(String team, String? pitcher) =>
      !_incomplete(_unknownPitchRows, team, pitcher);

  int knownBattersFaced(String team, String? pitcher) => pitcher == null
      ? _teamBattersFaced[team] ?? 0
      : _battersFaced[team]?[pitcher] ?? 0;

  bool hasCompleteBattersFaced(String team, String? pitcher) =>
      !_unknownBattersFaced.contains(team) &&
      (pitcher == null || !_unassignedBatters.contains(team));

  bool hasCompletePitchingOuts(String team, String? pitcher) =>
      !_incomplete(_unknownOuts, team, pitcher);

  bool hasCompleteWhipInputs(String team, String? pitcher) =>
      !_incomplete(_unknownBaserunners, team, pitcher);

  static bool _incomplete(Map<String, Set<String?>> values, String team, String? pitcher) {
    final unknown = values[team];
    return unknown != null &&
        (pitcher == null || unknown.contains(null) || unknown.contains(pitcher));
  }

  /// A defensive error was recorded without a pitching row in LAB.
  /// Reconcile its owner from both directions of the official timeline.
  static List<SwlRow> _creditDefensiveErrors(
    SwlRow game,
    List<SwlRow> events,
    List<SwlRow> pitches,
    List<SwlRow> changes,
    List<SwlRow> lineups,
  ) {
    final home = game['home_team_id'];
    final away = game['away_team_id'];
    final result = [...pitches];
    final byVersion = {for (final p in pitches) p['version']: p};
    for (final (defense, offense) in [(home, away), (away, home)]) {
      final current = lineups
          .where((l) => l['team_id'] == defense)
          .firstOrNull?['pitcher_id'];
      final timeline = <(int, String?, String?)>[
        for (final e in events)
          if (e['batting_team_id'] == offense)
            if (byVersion[e['version']]?['pitcher_id']
                case final String pitcher)
              (swlStat(e['version']), pitcher, pitcher),
        if (current is String) (swlStat(game['version']) + 1, current, current),
        for (final c in changes)
          if (c['team_id'] == defense)
            (
              swlStat(c['version']),
              c['old_pitcher_id'] as String?,
              c['new_pitcher_id'] as String?,
            ),
      ]..sort((a, b) => a.$1.compareTo(b.$1));
      for (final e in events) {
        final version = e['version'];
        final data = e['event_data'];
        if (e['batting_team_id'] != offense ||
            version is! int ||
            byVersion.containsKey(version) ||
            e['event_type'] != 'ERROR' ||
            data is! Map ||
            data['scope'] != 'defensive_error' ||
            data['batter_id'] is! String ||
            swlStat(data['batter_base']) < 1 ||
            data['outs_added'] is! int)
          continue;
        final before = timeline
            .lastWhere((a) => a.$1 < version, orElse: () => (0, null, null))
            .$3;
        final after = timeline
            .firstWhere((a) => a.$1 > version, orElse: () => (0, null, null))
            .$2;
        if (before == null || before != after) continue;
        result.add({
          'version': version,
          'pitcher_id': before,
          'outs': data['outs_added'],
          'walks': 0,
          'hits': 0,
        });
      }
    }
    return result
      ..sort((a, b) => swlStat(a['version']).compareTo(swlStat(b['version'])));
  }

  static List<int> _row(
    Map<String, Map<String, List<int>>> data,
    String team,
    String id,
    int size,
  ) => (data[team] ??= {}).putIfAbsent(id, () => List<int>.filled(size, 0));

  static List<int> total(Iterable<List<int>> rows, int size) {
    final sum = List<int>.filled(size, 0);
    for (final row in rows) {
      for (var i = 0; i < size; i++) {
        sum[i] += row[i];
      }
    }
    return sum;
  }

  static String ip(int outs) => '${outs ~/ 3}.${outs % 3}';
  static String average(List<int> row) =>
      row[1] == 0 ? '—' : (row[3] / row[1]).toStringAsFixed(3);
}
