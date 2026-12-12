import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_accumulated_stats.dart';
import 'package:softball_world_lineup/swl_play_rules.dart';

Map<String, dynamic> credit(String id, String pos, {int po = 0, bool assist = false, int e = 0}) =>
    {'player_id': id, 'position': pos, 'putouts': po, 'assist': assist, 'errors': e};

void main() {
  test('Seis entradas: defensa, cambios, Deshacer y tasa con cobertura acreditada', () {
    var board = const SwlPlayState(balls: 0, strikes: 0, outs: 0, inning: 1,
      homeRuns: 0, awayRuns: 0, isTop: true, first: false, second: false, third: false);
    final events = <Map<String, dynamic>>[];
    final pitches = <Map<String, dynamic>>[];
    final changes = <Map<String, dynamic>>[];
    var homePitcher = 'starter';
    var homeReceiver = 'receiver';
    final homeOuts = <int>[];
    final awayOuts = <int>[];

    void record(String type, SwlPlayState next, Map<String, dynamic> data, {int outs = 0}) {
      final batting = board.isTop ? 'away' : 'home';
      final pitcher = board.isTop ? homePitcher : 'away-pitcher';
      final version = events.length + 1;
      final runDelta = next.homeRuns + next.awayRuns - board.homeRuns - board.awayRuns;
      events.add({'version': version, 'event_type': type, 'batting_team_id': batting,
        'inning': board.inning, 'is_top': board.isTop,
        'event_data': {'runs': runDelta, 'pitcher_id': pitcher, ...data}});
      if (outs > 0) {
        pitches.add({'version': version, 'pitcher_id': pitcher, 'outs': outs,
          'hits': 0, 'walks': 0, 'strikes_out': type == 'STRIKE' ? 1 : 0});
      }
      board = next;
    }

    void strikeout(String receiver) {
      record('STRIKE', board.copy(strikes: 2).strikeout(), {
        'batter_id': 'batter-${events.length}', 'plate_appearance_completed': true,
        'fielding_credits': [credit(receiver, 'C', po: 1)],
      }, outs: 1);
    }

    for (var inning = 1; inning <= 6; inning++) {
      expect((board.inning, board.isTop), (inning, true));
      if (inning == 1) {
        record('HIT', board.hit(batterBase: 4), {
          'batter_id': 'away-hitter', 'batter_base': 4, 'scoring_player_ids': ['away-hitter'],
        });
        record('ERROR', board.copy(first: true), {
          'batter_id': 'away-runner', 'outs_added': 0,
          'fielding_credits': [credit('short', 'SF', assist: true), credit('first', '1B', e: 1)],
        });
        final old = board;
        record('DOUBLE_PLAY', board.batterRunnerDoublePlay(runnerBase: 1), {
          'batter_id': 'away-next', 'outs_added': 2,
          'fielding_credits': [credit('first', '1B', po: 1), credit('second', '2B', po: 1),
            credit('short', 'SF', assist: true)],
        }, outs: 2);
        final reverted = events.last['version'];
        record('UNDO_OUT', old, {'reverts_version': reverted});
        expect((board.outs, board.first), (0, true));
        record('DOUBLE_PLAY', board.batterRunnerDoublePlay(runnerBase: 1), {
          'batter_id': 'away-next', 'outs_added': 2,
          'fielding_credits': [credit('first', '1B', po: 1), credit('second', '2B', po: 1),
            credit('short', 'SF', assist: true)],
        }, outs: 2);
      }
      if (inning == 4) {
        changes.add({'team_id': 'home', 'version': events.length + 1,
          'old_pitcher_id': homePitcher, 'new_pitcher_id': 'relief'});
        record('PITCHER_CHANGE', board, {'incoming_player_id': 'relief'});
        homePitcher = 'relief';
        record('SUBSTITUTION', board, {'outgoing_player_id': homeReceiver,
          'incoming_player_id': 'reserve', 'batting_order': 2});
        homeReceiver = 'reserve';
      }
      if (inning == 2) {
        strikeout(homeReceiver);
        strikeout(homeReceiver);
        final beforeThirdOut = board.copy(first: true);
        board = beforeThirdOut;
        record('OUT', board.batterOut(), {
          'batter_id': 'reverted-third-out',
          'scope': 'basic_counters',
          'fielding_credits': [credit('reverted-defender', '1B', po: 1)],
        }, outs: 1);
        expect((board.inning, board.isTop, board.outs), (2, false, 0));
        final reverted = events.last['version'];
        record('UNDO_OUT', beforeThirdOut, {'reverts_version': reverted});
        pitches.removeWhere((pitch) => pitch['version'] == reverted);
        expect((board.inning, board.isTop, board.outs, board.first), (2, true, 2, true));
      }
      while (board.isTop) {
        strikeout(homeReceiver);
      }
      homeOuts.add(board.outs);
      while (!board.isTop) {
        strikeout('away-receiver');
      }
      awayOuts.add(board.outs);
    }
    expect((board.inning, board.isTop, board.awayRuns, board.homeRuns), (7, true, 1, 0));
    expect(homeOuts, List.filled(6, 0));
    expect(awayOuts, List.filled(6, 0));
    // Simulate the authorized server projection for fully reviewed plays.
    for (final event in events) {
      final data = event['event_data'] as Map<String, dynamic>;
      if (data['fielding_credits'] case final List<Map<String, dynamic>> credits) {
        data['fielding_credits'] = [
          for (final row in credits)
            {...row, 'reviewed_credit_count': credits.length, 'official_team_outs': 18},
        ];
      }
    }
    final source = <String, dynamic>{
      'game': {'id': 'complete', 'game_pin': 'SWL-SIX', 'status': 'OFFICIAL',
        'home_team_id': 'home', 'away_team_id': 'away', 'inning': 6, 'is_top': false,
        'home_runs': 0, 'away_runs': 1, 'home_hits': 0, 'away_hits': 1,
        'home_errors': 1, 'away_errors': 0},
      'events': events, 'pitches': pitches, 'changes': changes,
    };
    const filter = (from: null, until: null, teamId: null);
    final game = SwlOfficialStatsGame.fromJson(source);
    final home = SwlAccumulatedStats([game], teamId: 'home', filter: filter);
    final short = SwlAccumulatedStats([game], playerId: 'short', filter: filter);
    expect(game.box.innings['away'], [1, 0, 0, 0, 0, 0]);
    expect(game.box.fieldingCoverageMessage(game.game, 'home'), isNull);
    expect((home.fielding.putouts, home.fielding.assists, home.fielding.errors), (18, 2, 1));
    expect(game.box.fielding['away']![('away-receiver', 'C')]?.putouts, 18);
    expect(game.box.fielding['home']![('reserve', 'C')]?.putouts, 9);
    expect(game.box.fielding['home']!.keys.any((key) => key.$1 == 'reverted-defender'), isFalse);
    expect((short.fielding.assists, short.fielding.doublePlays), (2, 1));
    expect(game.box.pitching['home']!.keys, containsAll(['starter', 'relief']));
    expect(home.fieldingPercentage(), closeTo(20 / 21, 1e-9));
    expect(short.fieldingPercentage(), 1);
    final historic = SwlOfficialStatsGame.fromJson({...source,
      'events': [for (final event in events)
        {...event, 'event_data': {
          ...(event['event_data'] as Map<String, dynamic>),
          if ((event['event_data'] as Map)['fielding_credits'] case final List credits)
            'fielding_credits': [for (final row in credits)
              {...row as Map}..remove('reviewed_credit_count')..remove('official_team_outs')],
        }},
      ],
    });
    expect(SwlAccumulatedStats([historic], teamId: 'home', filter: filter)
      .fieldingPercentage(), isNull);
    final partial = SwlOfficialStatsGame.fromJson({...source,
      'events': [for (final row in events)
        if (row == events.last) {...row, 'event_data': {'plate_appearance_completed': true}} else row],
    });
    expect(partial.box.fieldingCoverageMessage(partial.game, 'away'), contains('sin atribución'));
    final incomplete = SwlAccumulatedStats([partial], teamId: 'away', filter: filter);
    expect(incomplete.fieldingPercentage(), isNull);
  });
}
