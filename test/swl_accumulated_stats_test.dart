import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_accumulated_stats.dart';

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
    expect(stats.battingLabel, '—');
  });
}
