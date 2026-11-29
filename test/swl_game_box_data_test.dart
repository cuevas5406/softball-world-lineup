import 'package:flutter_test/flutter_test.dart';

import '../lib/swl_game_box_data.dart';

SwlRow game({int awayRuns = 0}) => {
  'home_team_id': 'home',
  'away_team_id': 'away',
  'inning': 1,
  'is_top': false,
  'status': 'IN_PROGRESS',
  'home_runs': 0,
  'away_runs': awayRuns,
  'home_innings': [],
  'away_innings': [],
};

SwlRow play(int version, String type, SwlRow data) => {
  'version': version,
  'event_type': type,
  'batting_team_id': 'away',
  'inning': 1,
  'event_data': data,
};

SwlRow pitch(int version, String id, {int outs = 0, int hits = 0, int k = 0, int walks = 0}) =>
    {
      'version': version,
      'pitcher_id': id,
      'outs': outs,
      'hits': hits,
      'walks': walks,
      'strikes_out': k,
    };

void main() {
  test('error con dos outs acredita el contacto a un pitcher y una PA', () {
    final stats = SwlGameBoxData(
      game(),
      [
        play(1, 'HIT', {'batter_id': 'runner', 'batter_base': 1}),
        play(2, 'HIT', {'batter_id': 'runner2', 'batter_base': 1}),
        play(3, 'ERROR', {
          'batter_id': 'batter',
          'batter_base': 1,
          'plate_appearance_completed': true,
          'runs': 0,
          'outs_added': 2,
          'out_runner_ids': ['runner', 'runner2'],
        }),
      ],
      [
        pitch(1, 'starter', hits: 1),
        pitch(2, 'active', hits: 1),
        pitch(3, 'active', outs: 2),
      ],
    );
    expect(stats.batting['away']!['batter']!.take(4), [1, 1, 0, 0]);
    expect(stats.pitching['home']!['active']!.first, 2);
    expect(stats.pitching['home']!['active']!.last, 2);
    expect(stats.incompletePitching, isEmpty);
  });

  test('atribuye el hit del suplente y el relevo por versión de LAB', () {
    final stats = SwlGameBoxData(
      game(),
      [
        play(2, 'SUBSTITUTION', {
          'outgoing_player_id': 'starter',
          'incoming_player_id': 'sub',
        }),
        play(3, 'HIT', {'batter_id': 'sub', 'batter_base': 1, 'runs': 0}),
        play(6, 'BALL', {'batter_id': 'second'}),
        play(7, 'STRIKE', {'batter_id': 'second'}),
        play(8, 'STRIKE', {'batter_id': 'second'}),
        play(9, 'STRIKE', {
          'batter_id': 'second',
          'plate_appearance_completed': true,
        }),
        play(10, 'DOUBLE_PLAY', {'batter_id': 'third', 'runner_id': 'sub'}),
      ],
      [
        pitch(3, 'starter-p', hits: 1),
        for (final version in [6, 7, 8]) pitch(version, 'relief'),
        pitch(9, 'relief', outs: 1, k: 1),
        pitch(10, 'relief', outs: 2),
      ],
    );
    final bats = stats.batting['away']!;
    expect(bats['starter'], isNull);
    expect(bats['sub']![3], 1);
    expect(bats['second']![9], 1);
    expect(bats['third']!.take(2), [1, 1]);
    expect(stats.pitching['home']!['starter-p']!.last, 1);
    expect(stats.pitching['home']!['relief'], [3, 0, 0, 0, 0, 1, 0, 1, 3, 5]);
    expect(stats.pitching['away'], isNull);
    expect(stats.innings['away'], [0]);
  });

  test('concilia CA y CE sin contar movimientos ni repetir el boleto', () {
    final stats = SwlGameBoxData(
      game(awayRuns: 1),
      [
        play(1, 'BALL', {
          'batter_id': 'batter',
          'plate_appearance_completed': true,
          'scoring_player_ids': ['scorer'],
          'rbi': 1,
        }),
        play(2, 'RUNNER_OUT', {'runner_id': 'batter'}),
        play(3, 'OUT', {'batter_id': 'next'}),
        play(4, 'UNDO_OUT', {'reverts_version': 3}),
      ],
      [pitch(1, 'p'), pitch(2, 'p', outs: 1), pitch(3, 'p', outs: 1)],
    );
    expect(stats.innings['away'], [1]);
    expect(stats.batting['away']!['scorer']![2], 1);
    expect(stats.batting['away']!['batter'], [1, 0, 0, 0, 0, 0, 0, 1, 1, 0, 0]);
    expect(stats.batting['away']!['next'], isNull);
    expect(stats.pitching['home']!['p']!.first, 1);
    expect(stats.pitching['home']!['p']!.last, 1);
  });

  test('deja pendiente la mitad que no concilia y señala crédito de pitcher faltante', () {
    final stats = SwlGameBoxData(game(awayRuns: 2), [
      play(1, 'HIT', {'batter_id': 'batter', 'batter_base': 2}),
    ], []);
    expect(stats.innings['away'], [null]);
    expect(stats.incompleteRuns, {'away'});
    expect(stats.incompletePitching, {'home'});
  });
  List<String> advanced(SwlGameBoxData stats, {String? pitcher = 'p'}) =>
      stats.pitchingLine('home', pitcher: pitcher, runsAllowed: 1).sublist(10);

  test('ERA y WHIP usan outs reales, BF existe sin outs', () {
    for (final (outs, era, whip) in [
      (0, '—', '—'),
      (1, '18.00', '3.00'),
      (2, '9.00', '1.50'),
      (14, '1.29', '0.21'),
    ]) {
      final stats = SwlGameBoxData(
        game(awayRuns: 1),
        [
          play(1, 'HIT', {
            'batter_id': 'scorer',
            'batter_base': 4,
            'runs': 1,
            'scoring_player_ids': ['scorer'],
          }),
          for (var i = 0; i < outs; i++)
            play(i + 2, 'OUT', {'batter_id': 'b$i'}),
        ],
        [
          pitch(1, 'p', hits: 1),
          for (var i = 0; i < outs; i++) pitch(i + 2, 'p', outs: 1),
        ],
      );
      expect(advanced(stats), [era, whip, '${outs + 1}']);
      expect(advanced(stats, pitcher: null), [era, whip, '${outs + 1}']);
    }
  });

  test('BF usa el crédito del desenlace tras un relevo y una sustitución', () {
    final stats = SwlGameBoxData(
      game(),
      [
        play(1, 'BALL', {'batter_id': 'original'}),
        play(2, 'SUBSTITUTION', {'incoming_player_id': 'pinch'}),
        play(3, 'FOUL', {'batter_id': 'pinch'}),
        play(4, 'BALL', {
          'batter_id': 'pinch', 'plate_appearance_completed': true,
        }),
        play(5, 'SACRIFICE_FLY', {'batter_id': 'next'}),
        play(6, 'DOUBLE_PLAY', {'batter_id': 'third'}),
        play(7, 'UNDO_OUT', {'reverts_version': 6}),
        play(8, 'ERROR', {'batter_id': 'third'}),
      ],
      [
        pitch(1, 'p'),
        pitch(3, 'relief'),
        pitch(4, 'relief', walks: 1),
        pitch(5, 'relief', outs: 1),
        pitch(6, 'relief', outs: 2),
        pitch(8, 'relief'),
      ],
    );
    expect(advanced(stats), ['—', '—', '0']);
    expect(advanced(stats, pitcher: 'relief'), ['0.00', '3.00', '3']);
    expect(advanced(stats, pitcher: null), ['0.00', '3.00', '3']);
  });

  test('los totales usan outs y carreras, con revisión de un corredor heredado', () {
    for (final decision in [null, 'EARNED', 'UNEARNED']) {
      final stats = SwlGameBoxData(
        game(awayRuns: 1),
        [
          play(1, 'OUT', {'batter_id': 'first'}),
          play(2, 'HIT', {'batter_id': 'runner', 'batter_base': 1}),
          play(3, 'RUNNER_MOVE', {
            'runner_id': 'runner',
            'advance_cause': 'PASSED_BALL',
            'runs': 1,
            'scoring_player_ids': ['runner'],
            if (decision != null) 'cl_reconstruction': {
              'schema': 1,
              'runs': {
                'runner': {
                  'pitcher_id': 'p', 'pitcher': decision, 'team': decision,
                },
              },
            },
          }),
          play(4, 'OUT', {'batter_id': 'second'}),
          play(5, 'OUT', {'batter_id': 'third'}),
        ],
        [
          pitch(1, 'p', outs: 1), pitch(2, 'p', hits: 1),
          pitch(3, 'relief'), pitch(4, 'relief', outs: 1),
          pitch(5, 'relief', outs: 1),
        ],
      );
      expect(advanced(stats), [
        decision == null ? '—' : decision == 'EARNED' ? '18.00' : '0.00',
        '3.00', '2',
      ]);
      expect(advanced(stats, pitcher: 'relief'), ['0.00', '0.00', '2']);
      expect(advanced(stats, pitcher: null), [
        decision == null ? '—' : decision == 'EARNED' ? '6.00' : '0.00',
        '1.00', '4',
      ]);
    }
  });

  test('no inventa WHIP ni BF individuales cuando falta crédito histórico', () {
    final stats = SwlGameBoxData(
      game(),
      [
        play(1, 'OUT', {'batter_id': 'first'}),
        play(2, 'HIT', {'batter_id': 'runner', 'batter_base': 1}),
      ],
      [pitch(1, 'p', outs: 1)],
    );
    expect(advanced(stats), ['—', '—', '—']);
    expect(advanced(stats, pitcher: null), ['—', '—', '2']);
  });

}
