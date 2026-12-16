import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_accumulated_stats.dart';
import 'package:softball_world_lineup/swl_stats_performance.dart';

SwlOfficialStatsGame fixture(String id, int hits, int outs, {
  String team = 'home', String status = 'OFFICIAL', int month = 11,
  bool inconsistent = false,
}) => SwlOfficialStatsGame.fromJson({
  'game': {
    'id': id, 'game_pin': 'SWL-$id', 'status': status,
    'created_at': DateTime.utc(2026, month, 27).toIso8601String(),
    'home_team_id': team, 'away_team_id': 'away', 'inning': 1,
    'home_runs': 1, 'away_runs': 0, 'home_hits': inconsistent ? hits + 1 : hits,
    'away_hits': 0, 'home_errors': 1,
  },
  'lineups': [
    {'team_id': team, 'defensive_positions': {'p': 'P'}},
  ],
  'events': [
    for (var i = 0; i < hits; i++)
      {'version': i + 1, 'inning': 1, 'event_type': 'HIT', 'batting_team_id': team,
        'event_data': {'batter_id': 'p', 'batter_base': i == 0 ? 4 : 1,
          'runs': i == 0 ? 1 : 0, if (i == 0) 'scoring_player_ids': ['p'], 'rbi': i == 0 ? 1 : 0}},
    for (var i = 0; i <= outs; i++)
      {'version': i + 11, 'inning': 1, 'event_type': 'OUT', 'batting_team_id': 'away',
        'event_data': {'batter_id': 'opponent-$i'}},
    {'version': 20, 'inning': 1, 'event_type': 'UNDO_OUT', 'batting_team_id': 'away',
      'event_data': {'reverts_version': 11 + outs}},
    {'version': 21, 'inning': 1, 'event_type': 'OUT', 'batting_team_id': team,
      'event_data': {'batter_id': 'p'}},
  ],
  'pitches': [
    for (var i = 0; i < hits; i++)
      {'version': i + 1, 'pitcher_id': 'op', 'outs': 0, 'hits': 1, 'walks': 0},
    for (var i = 0; i <= outs; i++)
      {'version': i + 11, 'pitcher_id': 'p', 'outs': 1, 'hits': 0, 'walks': 0},
    {'version': 21, 'pitcher_id': 'op', 'outs': 1, 'hits': 0, 'walks': 0},
  ],
});

const all = (from: null, until: null, teamId: null);

void main() {
  test('la cobertura parcial conserva CA y CE acreditadas sin duplicar el partido', () {
    final base = fixture('partial-runs', 1, 0);
    final game = SwlOfficialStatsGame.fromJson({
      'game': {...base.game, 'home_runs': 2, 'home_hits': 2},
      'lineups': base.lineups,
      'events': [
        ...base.events,
        {'version': 22, 'inning': 1, 'event_type': 'HIT', 'batting_team_id': 'home',
          'event_data': {'batter_id': 'p', 'batter_base': 1, 'runs': 1}},
      ],
    });
    final player = SwlAccumulatedStats([game, game], playerId: 'p', filter: all);
    final team = SwlAccumulatedStats([game, game], teamId: 'home', filter: all);
    expect(player.battingLabel, contains('CA ≥1'));
    expect(player.battingLabel, contains('CE ≥1'));
    expect(team.battingLabel, contains('CA 2'));
    expect(team.history, hasLength(1));
  });

  test('Un relevista reemplazado cuenta en defensa sin atribuirle créditos', () {
    final original = fixture('relevo', 0, 0);
    final game = SwlOfficialStatsGame.fromJson({
      'game': original.game,
      'lineups': original.lineups,
      'changes': [
        {'version': 1, 'team_id': 'home', 'old_pitcher_id': 'starter', 'new_pitcher_id': 'relief'},
        {'version': 2, 'team_id': 'home', 'old_pitcher_id': 'relief', 'new_pitcher_id': 'p'},
      ],
    });
    final stats = SwlAccumulatedStats([game], playerId: 'relief', filter: all);
    expect(stats.fieldingAppearances, 1);
    expect(stats.fieldingGamesWithCredits, 0);
    expect(stats.fieldingCreditLabel, 'PO — · A — · E — · DP —');
  });

  test('los créditos de un sustituto cuentan solo si la jugada sigue vigente', () {
    SwlOfficialStatsGame game({required bool undone}) {
      final base = fixture('defense', 0, 0);
      return SwlOfficialStatsGame.fromJson({
        'game': base.game,
        'lineups': base.lineups,
        'events': [
          {'version': 1, 'event_type': 'OUT', 'batting_team_id': 'away',
            'event_data': {'batter_id': 'opponent', 'fielding_credits': [
              {'player_id': 'sub', 'position': 'C', 'putouts': 1,
                'assist': false, 'errors': 0},
            ]}},
          if (undone)
            {'version': 2, 'event_type': 'UNDO_OUT', 'batting_team_id': 'away',
              'event_data': {'reverts_version': 1}},
        ],
      });
    }
    final player = SwlAccumulatedStats([game(undone: false)], playerId: 'sub', filter: all);
    final team = SwlAccumulatedStats([game(undone: false)], teamId: 'home', filter: all);
    final reverted = SwlAccumulatedStats([game(undone: true)], teamId: 'home', filter: all);
    expect(player.fieldingAppearances, 1);
    expect(player.fieldingGamesWithCredits, 1);
    expect(team.fieldingCreditLabel, 'PO ≥1 · A — · E — · DP —');
    expect(reverted.fieldingGamesWithCredits, 0);
    expect(reverted.fielding.putouts, 0);
  });

  test('gráfico compartido excluye oficiales incompletos y partidos abiertos', () {
    final games = [
      fixture('partial', 2, 3, inconsistent: true),
      fixture('live', 2, 3, status: 'IN_PROGRESS'),
      fixture('official', 2, 3),
    ];
    final team = SwlAccumulatedStats(games, teamId: 'home', filter: all);
    final player = SwlAccumulatedStats(games, playerId: 'p', filter: all);
    for (final (stats, id) in [(team, null), (player, 'p')]) {
      expect(swlPerformancePoints(stats, playerId: id, pitching: false),
        [('SWL-official', 0.667)]);
    }
  });

  test('perfil y Box Score coinciden en un oficial con defensa acreditada', () {
    final game = fixture('000101', 2, 3);
    final player = SwlAccumulatedStats([game], playerId: 'p', filter: all);
    final team = SwlAccumulatedStats([game], teamId: 'home', filter: all);
    expect(player.batting, game.box.batting['home']!['p']);
    expect(player.battingLabel, contains('AVE 0.667'));
    final line = game.box.pitchingLine('home', pitcher: 'p', runsAllowed: 0);
    expect(line[0], '1.0');
    expect(player.pitchingLabel, contains('IP ${line[0]}'));
    expect(player.pitchingLabel, contains('ERA ${line[10]}'));
    expect(player.pitchingLabel, contains('WHIP ${line[11]}'));
    expect(player.pitchingLabel, contains('BF ${line[12]}'));
    expect(player.fieldingAppearances, 1);
    expect(team.teamErrors, '${game.game['home_errors']}');

    final other = SwlAccumulatedStats([game], playerId: 'sin-participación', filter: all);
    expect(other.history, isEmpty);
    expect(other.battingLabel, '—');
    expect(other.pitchingLabel, '—');
    expect(other.fieldingAppearances, 0);
  });

  test('acumula solo oficiales, deduplica y calcula AVE desde H/VB', () {
    final a = fixture('000001', 1, 1);
    final b = fixture('000002', 2, 2, team: 'refuerzo');
    final stats = SwlAccumulatedStats(
      [a, a, b, fixture('000003', 3, 3, status: 'CANCELLED'),
       fixture('000004', 1, 1, status: 'FINAL')],
      playerId: 'p', filter: all,
    );
    expect(stats.history, hasLength(2));
    expect(stats.fieldingAppearances, 2);
    expect(stats.battingLabel, contains('VB 5'));
    expect(stats.battingLabel, contains('AVE 0.600'));
    expect(stats.pitchingLabel, contains('IP 1.0'));
    expect(stats.pitchingLabel, contains('BF 3'));
    expect(stats.pitchingLabel, contains('ERA 0.00'));
    expect(stats.pitchingLabel, contains('WHIP 0.00'));
  });

  test('filtra fechas y equipo representado y conserva resultados oficiales', () {
    final games = [
      fixture('000001', 1, 1),
      fixture('000002', 1, 2, month: 10),
      fixture('000003', 2, 1, team: 'refuerzo'),
    ];
    final stats = SwlAccumulatedStats(games, playerId: 'p',
      filter: (from: DateTime.utc(2026,11), until: DateTime.utc(2026,12), teamId: 'refuerzo'));
    expect(stats.history.single.$1.id, '000003');
    final team = SwlAccumulatedStats(games, teamId: 'home', filter: all);
    expect(team.wins, 2);
    expect(team.losses, 0);
    expect(team.winRate, '100.0%');
    expect(team.teamErrors, '2');
  });

  test('ERA y WHIP usan las carreras, corredores y outs acumulados', () {
    final scored = fixture('000001', 1, 1);
    scored.game['away_runs'] = 1;
    scored.game['away_hits'] = 1;
    scored.events.add({
      'version': 7, 'inning': 1, 'event_type': 'HIT', 'batting_team_id': 'away',
      'event_data': {
        'batter_id': 'opponent-home-run', 'batter_base': 4,
        'runs': 1, 'scoring_player_ids': ['opponent-home-run'],
      },
    });
    scored.pitches.add({'version': 7, 'pitcher_id': 'p', 'outs': 0, 'hits': 1, 'walks': 0});
    final games = [scored, fixture('000002', 1, 2)];
    for (final stats in [
      SwlAccumulatedStats(games, playerId: 'p', filter: all),
      SwlAccumulatedStats(games, teamId: 'home', filter: all),
    ]) {
      expect(stats.pitchingLabel, contains('IP 1.0'));
      expect(stats.pitchingLabel, contains('ERA 6.00'));
      expect(stats.pitchingLabel, contains('WHIP 1.00'));
    }
  });

  test('un total de hits que no concilia conserva incertidumbre', () {
    final stats = SwlAccumulatedStats([fixture('000001', 1, 1, inconsistent: true)],
      playerId: 'p', filter: all);
    expect(stats.battingLabel, contains('H ≥1'));
    expect(stats.battingLabel, contains('AVE —'));
    final team = SwlAccumulatedStats([fixture('000001', 1, 1, inconsistent: true)],
      teamId: 'home', filter: all);
    expect(team.battingLabel, contains('H 2'));
    expect(team.battingLabel, contains('AVE —'));
  });
  test('conserva mínimos confirmados cuando el abridor no tiene planilla histórica', () {
    final modern = fixture('000010', 1, 3);
    final legacy = fixture('000011', 1, 2, month: 10);
    legacy.pitches.clear();
    final stats = SwlAccumulatedStats([modern, legacy], playerId: 'p', filter: all);
    expect(stats.pitchingLabel, contains('IP ≥1.0'));
    expect(stats.pitchingLabel, contains('BF ≥3'));
    expect(stats.pitchingLabel, contains('H —'));
    expect(stats.pitchingLabel, contains('ERA —'));
    expect(stats.pitchingLabel, contains('WHIP —'));

    final filtered = SwlAccumulatedStats([modern, legacy], playerId: 'p',
      filter: (from: DateTime.utc(2026, 11), until: DateTime.utc(2026, 12), teamId: 'home'));
    expect(filtered.pitchingLabel, contains('IP 1.0'));
    expect(filtered.pitchingLabel, contains('BF 3'));
    expect(filtered.pitchingLabel, contains('WHIP 0.00'));
    final rival = SwlAccumulatedStats([modern, legacy], playerId: 'p',
      filter: (from: null, until: null, teamId: 'away'));
    expect(rival.history, isEmpty);
  });

  test('una participación sin lanzar no contamina el acumulado de pitcheo', () {
    final pitching = fixture('000012', 1, 3);
    final battingOnly = fixture('000013', 1, 2);
    battingOnly.lineups.single['defensive_positions'] = {'p': '3B'};
    for (final row in battingOnly.pitches.where((row) => row['pitcher_id'] == 'p')) {
      row['pitcher_id'] = 'another-pitcher';
    }
    battingOnly.pitches.removeWhere((row) => row['version'] == 11);
    final stats = SwlAccumulatedStats([pitching, battingOnly], playerId: 'p', filter: all);
    expect(stats.history, hasLength(2));
    expect(stats.pitchingLabel, contains('IP 1.0'));
    expect(stats.pitchingLabel, contains('WHIP 0.00'));
    expect(SwlAccumulatedStats([battingOnly], playerId: 'p', filter: all).pitchingLabel, '—');
  });

  test('la carrera heredada sigue a su pitcher y las tasas suman outs y conteos', () {
    final game = fixture('000014', 1, 3);
    game.game['away_runs'] = 2;
    game.events.addAll([
      {'version': 7, 'inning': 1, 'event_type': 'BALL', 'batting_team_id': 'away',
        'event_data': {'batter_id': 'runner', 'plate_appearance_completed': true}},
      {'version': 9, 'inning': 1, 'event_type': 'HIT', 'batting_team_id': 'away',
        'event_data': {'batter_id': 'homer', 'batter_base': 4,
          'first_to': 0, 'runs': 2, 'scoring_player_ids': ['runner', 'homer']}},
    ]);
    game.events.sort((a, b) => (a['version'] as int).compareTo(b['version'] as int));
    game.pitches.addAll([
      {'version': 7, 'pitcher_id': 'starter', 'outs': 0,
        'hits': 0, 'walks': 1, 'strikes_out': 0},
      {'version': 9, 'pitcher_id': 'p', 'outs': 0,
        'hits': 1, 'walks': 0, 'strikes_out': 0},
    ]);
    game.changes.add({'version': 8, 'team_id': 'home',
      'old_pitcher_id': 'starter', 'new_pitcher_id': 'p'});
    final stats = SwlAccumulatedStats([game], playerId: 'p', filter: all);
    expect(stats.pitchingLabel, contains('IP 1.0 · H 1 · C 1 · CL 1 · BB 0 · K 0 · HR 1'));
    expect(stats.pitchingLabel, contains('ERA 6.00 · WHIP 1.00 · BF 4'));
    final starter = SwlAccumulatedStats([game], playerId: 'starter', filter: all);
    expect(starter.pitchingLabel, contains('IP 0.0 · H 0 · C 1 · CL 1 · BB 1'));
    expect(starter.pitchingLabel, contains('ERA — · WHIP — · BF 1'));
  });
  test('logros de bateo respetan oficialización, filtros y duplicados', () {
    final cycle = fixture('000020', 4, 1);
    final hits = cycle.events.where((e) => e['event_type'] == 'HIT').toList();
    hits[1]['event_data']['batter_base'] = 1;
    hits[2]['event_data']['batter_base'] = 2;
    hits[3]['event_data']['batter_base'] = 3;
    final power = fixture('000021', 2, 1, month: 10);
    power.events[1]['event_data']['batter_base'] = 4;
    final cancelled = fixture('000022', 4, 1, status: 'CANCELLED');
    final stats = SwlAccumulatedStats([cycle, cycle, power, cancelled],
      playerId: 'p', filter: all);
    expect(stats.battingCycles, 1);
    expect(stats.multiHomeRunGames, 1);
    expect(stats.fourHitGames, 1);
    final filtered = SwlAccumulatedStats([cycle, power], playerId: 'p',
      filter: (from: DateTime.utc(2026, 11), until: null, teamId: 'home'));
    expect(filtered.battingCycles, 1);
    expect(filtered.multiHomeRunGames, 0);
  });

  test('logros de ponches cuentan partidos oficiales sin duplicarlos', () {
    SwlOfficialStatsGame strikeoutGame(String id, int count, {String status = 'OFFICIAL'}) {
      final game = fixture(id, 0, 0, status: status);
      game.events.clear();
      game.pitches.clear();
      for (var i = 0; i < count; i++) {
        game.events.add({'version': i + 1, 'inning': i ~/ 3 + 1,
          'event_type': 'STRIKE', 'batting_team_id': 'away',
          'event_data': {'batter_id': 'opponent-$i', 'plate_appearance_completed': true}});
        game.pitches.add({'version': i + 1, 'pitcher_id': 'p',
          'outs': 1, 'hits': 0, 'walks': 0, 'strikes_out': 1});
      }
      game.game['inning'] = (count + 2) ~/ 3;
      return game;
    }
    final five = strikeoutGame('000030', 5);
    final ten = strikeoutGame('000031', 10);
    final stats = SwlAccumulatedStats([five, five, ten,
      strikeoutGame('000032', 10, status: 'CANCELLED')],
      playerId: 'p', filter: all);
    expect(stats.fiveStrikeoutGames, 2);
    expect(stats.tenStrikeoutGames, 1);
  });

}
