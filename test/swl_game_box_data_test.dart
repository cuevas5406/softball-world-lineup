import 'package:flutter_test/flutter_test.dart';

import '../lib/swl_game_box_data.dart';
import '../lib/swl_cl_evidence.dart';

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
  test('Recupera CI en jonrones históricos sin duplicar ni adivinar', () {
    expect(swlRecordedBattingRbi('HIT', {'batter_base': 4, 'runs': 4},
        allowHomeRunRecovery: true), 4);
    expect(swlRecordedBattingRbi('HIT', {'batter_base': 4, 'runs': 1},
        allowHomeRunRecovery: true), 1);
    expect(swlRecordedBattingRbi('HIT', {'batter_base': 4, 'runs': 3, 'rbi': 3},
        allowHomeRunRecovery: true), 3);
    expect(swlRecordedBattingRbi('HIT', {'batter_base': 4, 'runs': 4},
        allowHomeRunRecovery: false), isNull);
    expect(swlRecordedBattingRbi('HIT', {'batter_base': 1, 'runs': 2},
        allowHomeRunRecovery: true), isNull);
    expect(swlRecordedBattingRbi('HIT', {'batter_base': 3, 'runs': 0},
        allowHomeRunRecovery: true), 0);
    expect(swlRecordedBattingRbi('BALL', {'plate_appearance_completed': true},
        allowHomeRunRecovery: true), isNull);
  });
  test('Créditos del premio de pitcheo usan solo jugadas oficiales vigentes', () {
    final match = {...game(), 'id': 'oficial', 'status': 'OFFICIAL'};
    final events = [
      play(1, 'STRIKE', {'batter_id': 'b', 'plate_appearance_completed': true}),
      play(2, 'HIT', {'batter_id': 'c', 'batter_base': 1}),
      play(3, 'UNDO_OUT', {'reverts_version': 2}),
    ];
    final credits = [pitch(1, 'p', outs: 1, k: 1), pitch(2, 'p', hits: 1)];
    final box = SwlGameBoxData(match, events, credits);
    expect(box.awardPitchingCredits.single, (
      gameId: 'oficial', playerId: 'p', teamId: 'home', status: 'OFFICIAL',
      outs: 1, hits: 0, walks: 0, strikeouts: 1, earnedRuns: 0,
    ));
    expect(SwlGameBoxData({...match, 'status': 'IN_PROGRESS'}, events, credits)
        .awardPitchingCredits, isEmpty);
  });

  test('Créditos del premio conservan ponches sin verificar como nulos', () {
    final match = {...game(), 'id': 'oficial', 'status': 'OFFICIAL'};
    final events = [
      play(1, 'STRIKE', {'batter_id': 'b', 'plate_appearance_completed': true}),
    ];
    final credit = pitch(1, 'p', outs: 1)..remove('strikes_out');
    final line = SwlGameBoxData(match, events, [credit]).awardPitchingCredits.single;
    expect(line.outs, 1);
    expect(line.strikeouts, isNull);

  });

  test('La conciliación cuenta PO faltantes por jugada y descarta las revertidas', () {
    final game = <String, dynamic>{
      'home_team_id': 'home', 'away_team_id': 'away', 'status': 'OFFICIAL',
      'home_errors': 0,
    };
    final box = SwlGameBoxData(game, [
      {'version': 1, 'event_type': 'DOUBLE_PLAY', 'batting_team_id': 'away',
        'event_data': {'fielding_credits': [
          {'player_id': 'sf', 'position': 'SF', 'putouts': 1, 'assist': false, 'errors': 0},
        ]}},
      {'version': 2, 'event_type': 'OUT', 'batting_team_id': 'away', 'event_data': {}},
      {'version': 3, 'event_type': 'UNDO_OUT', 'batting_team_id': 'away',
        'event_data': {'reverts_version': 2}},
    ], []);
    expect(box.fieldingCoverageMessage(game, 'home'), 'Outs sin atribución individual: 1.');
  });

  test('Conciliación defensiva distingue cobertura parcial, contradicción y dato ausente', () {
    final game = <String, dynamic>{
      'home_team_id': 'home', 'away_team_id': 'away', 'status': 'OFFICIAL',
      'home_errors': 2,
    };
    final box = SwlGameBoxData(game, [
      {'version': 1, 'event_type': 'ERROR', 'batting_team_id': 'away',
        'event_data': {'fielding_credits': [
          {'player_id': 'sf', 'position': 'SF', 'putouts': 0, 'assist': false, 'errors': 1},
        ]}},
    ], []);
    expect(box.fieldingCoverageMessage(game, 'home'), 'Errores atribuidos: 1 de 2 oficiales.');
    expect(box.fieldingCoverageMessage({...game, 'home_errors': 0}, 'home'),
      'Los errores individuales registrados exceden el total oficial.');
    expect(box.fieldingCoverageMessage({...game, 'home_errors': 1}, 'home'), isNull);
    expect(box.fieldingCoverageMessage(game, 'away'), 'Errores del equipo sin total oficial verificable.');
  });

  test('Un resultado oficial sin hits ni historial conserva el marcador sin inventar turnos', () {
    final game = <String, dynamic>{
      'home_team_id': 'home', 'away_team_id': 'away', 'status': 'OFFICIAL',
      'away_hits': 0, 'away_runs': 0,
    };
    final data = SwlGameBoxData(game, [], []);
    expect(data.hasCompleteBattingHits(game, 'away'), isTrue);
    expect(data.hasSupportedBattingLine(game, 'away'), isFalse);
    final report = data.battingReportLine(game, 'away');
    expect(report.take(4), ['—', '—', '0', '0']);
    expect(report.last, '—');
  });

  test('El Box Score distingue cambios confirmados de roles históricos desconocidos', () {
    final order = swlBoxPitcherOrder([
      {'version': 8, 'old_pitcher_id': 'relief', 'new_pitcher_id': 'closer'},
      {'version': 4, 'old_pitcher_id': 'starter', 'new_pitcher_id': 'relief'},
    ], ['historic'], 'closer', {'historic': 9});
    expect(order, [
      (id: 'starter', role: 'Abridor'),
      (id: 'relief', role: 'Relevista'),
      (id: 'closer', role: 'Relevista'),
      (id: 'historic', role: null),
    ]);
    expect(swlBoxPitcherOrder([], ['historic'], 'current', {'historic': 1})
        .map((row) => row.role), everyElement(isNull));
  });

  test('Box Score conserva totales oficiales y distingue la atribución parcial', () {
    final match = game(awayRuns: 3)..['away_hits'] = 4;
    final events = [play(1, 'HIT', {'batter_id': 'p', 'batter_base': 1})];
    final stats = SwlGameBoxData(match, events, []);
    expect(stats.battingReportLine(match, 'away')[2], '3');
    expect(stats.battingReportLine(match, 'away')[3], '4');
    expect(stats.battingReportLine(match, 'away', player: 'p')[3], '≥1');
    expect(stats.battingReportLine(match, 'away', player: 'p').last, '—');
    expect(stats.battingReportLine(match, 'away', player: 'unrecorded')[3], '—');

    final conflicting = {...match, 'away_hits': 0};
    expect(stats.battingReportLine(conflicting, 'away', player: 'p')[3], '—');
    expect(stats.battingReportLine({...match, 'away_hits': 1}, 'away', player: 'p')[3], '1');
  });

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

  List<SwlRow> passedBallHalf({bool includeHomer = true}) => [
    play(11, 'HIT', {'batter_id': 'r1', 'batter_base': 1, 'runs': 0}),
    play(12, 'RUNNER_MOVE', {
      'runner_id': 'r1', 'source': 1, 'destination': 2,
      'advance_cause': 'PASSED_BALL', 'runs': 0,
      'cl_evidence': {
        'passed_ball': true,
        'sources': {'1': 'r1'},
        'facts': {'1': 'FIRST'},
      },
    }),
    play(13, 'HIT', {
      'batter_id': 'r2', 'batter_base': 1, 'second_to': 0,
      'runs': 1, 'scoring_player_ids': ['r1'],
    }),
    if (includeHomer) play(14, 'HIT', {
      'batter_id': 'r3', 'batter_base': 4, 'first_to': 0,
      'runs': 2, 'scoring_player_ids': ['r3', 'r2'],
    }),
    for (final version in [15, 16, 17])
      play(version, 'OUT', {'batter_id': 'b$version'}),
  ];

  List<SwlRow> passedBallCredits({bool relief = false, bool includeHomer = true}) => [
    pitch(11, 'p', hits: 1),
    pitch(12, 'p'),
    pitch(13, relief ? 'relief' : 'p', hits: 1),
    if (includeHomer) pitch(14, relief ? 'relief' : 'p', hits: 1),
    for (final version in [15, 16, 17]) pitch(version, relief ? 'relief' : 'p', outs: 1),
  ];

  test('SWL-978354: el jonrón confirma las tres limpias sin repetir carreras', () {
    final stats = SwlGameBoxData(game(awayRuns: 3), passedBallHalf(), passedBallCredits());
    final line = stats.pitchingLine('home', pitcher: 'p', runsAllowed: 3);
    expect(line.take(7), ['1.0', '3', '3', '3', '0', '0', '1']);
    expect(line.sublist(10), ['18.00', '3.00', '6']);
    expect(stats.runCredit.cleanTotal('home'), 3);
  });

  test('el relevista no hereda el cargo del corredor de la bola pasada', () {
    final stats = SwlGameBoxData(game(awayRuns: 3), passedBallHalf(), passedBallCredits(relief: true));
    expect(stats.runCredit.runs('home', 'p'), 1);
    expect(stats.runCredit.cleanRuns('home', 'p'), 1);
    expect(stats.runCredit.runs('home', 'relief'), 2);
    expect(stats.runCredit.cleanRuns('home', 'relief'), 2);
    expect(stats.runCredit.cleanTotal('home'), 3);
  });

  test('sin jugada que pruebe el resultado alternativo, CL sigue indeterminada', () {
    final stats = SwlGameBoxData(
      {...game(awayRuns: 1), 'id': 'oficial', 'status': 'OFFICIAL'},
      passedBallHalf(includeHomer: false),
      passedBallCredits(includeHomer: false),
    );
    expect(stats.runCredit.runs('home', 'p'), 1);
    expect(stats.runCredit.cleanRuns('home', 'p'), isNull);
    expect(stats.awardPitchingCredits.single.earnedRuns, isNull);
  });

  test('un tercer out teórico anterior impide que el jonrón certifique carreras', () {
    final stats = SwlGameBoxData(
      game(awayRuns: 4),
      [
        play(7, 'OUT', {'batter_id': 'out1'}),
        play(8, 'OUT', {'batter_id': 'out2'}),
        play(9, 'ERROR', {
          'batter_id': 'error-batter', 'batter_base': 1, 'outs_added': 0,
          'cl_evidence': {
            'sources': {'0': 'error-batter'},
            'facts': {'0': 'OUT'},
          },
        }),
        play(11, 'HIT', {'batter_id': 'r1', 'batter_base': 1, 'first_to': 0,
          'runs': 1, 'scoring_player_ids': ['error-batter']}),
        ...passedBallHalf().skip(1).take(3),
        play(15, 'OUT', {'batter_id': 'out3'}),
      ],
      [
        pitch(7, 'p', outs: 1), pitch(8, 'p', outs: 1), pitch(9, 'p'),
        ...passedBallCredits().take(5),
      ],
    );
    expect(stats.runCredit.runs('home', 'p'), 4);
    expect(stats.runCredit.cleanRuns('home', 'p'), 0);
    expect(stats.runCredit.cleanTotal('home'), 0);
  });

  List<SwlRow> ghostHalf({bool substitute = false}) => [
    {...play(51, 'GHOST_RUNNER', {
      'player_id': 'LAST_OUT', 'runner_id': 'ghost',
      'runs': 0, 'plate_appearance_completed': false,
    }), 'inning': 7},
    if (substitute)
      {...play(52, 'RUNNER_REPLACE', {
        'outgoing_player_id': 'ghost', 'incoming_player_id': 'sub',
      }), 'inning': 7},
    {...play(53, 'HIT', {
      'batter_id': 'hitter', 'batter_base': 4, 'second_to': 0,
      'runs': 2, 'scoring_player_ids': ['hitter', substitute ? 'sub' : 'ghost'],
    }), 'inning': 7},
    for (final version in [54, 55, 56])
      {...play(version, 'OUT', {'batter_id': 'out$version'}), 'inning': 7},
  ];

  test('el corredor fantasma anota una sucia y el jonrón una limpia', () {
    final rows = [
      pitch(51, 'p'), pitch(53, 'p', hits: 1),
      for (final version in [54, 55, 56]) pitch(version, 'p', outs: 1),
    ];
    final stats = SwlGameBoxData(game(awayRuns: 2), ghostHalf(), rows);
    for (final pitcher in ['p', null]) {
      final line = stats.pitchingLine('home', pitcher: pitcher, runsAllowed: 2);
      expect(line.take(7), ['1.0', '1', '2', '1', '0', '0', '1']);
      expect(line.sublist(10), ['6.00', '1.00', '4']);
    }
    final placed = SwlGameBoxData(game(), ghostHalf().take(1).toList(), rows.take(1).toList());
    final line = placed.pitchingLine('home', pitcher: 'p', runsAllowed: 0);
    expect(line.take(7), ['0.0', '0', '0', '0', '0', '0', '0']);
    expect(line.sublist(10), ['—', '—', '0']);
  });

  test('el relevo y la sustitución del corredor conservan el cargo original', () {
    final stats = SwlGameBoxData(game(awayRuns: 2), ghostHalf(substitute: true), [
      pitch(51, 'p'),
      pitch(53, 'relief', hits: 1),
      for (final version in [54, 55, 56]) pitch(version, 'relief', outs: 1),
    ]);
    expect(stats.runCredit.runs('home', 'p'), 1);
    expect(stats.runCredit.cleanRuns('home', 'p'), 0);
    expect(stats.runCredit.runs('home', 'relief'), 1);
    expect(stats.runCredit.cleanRuns('home', 'relief'), 1);
    expect(stats.runCredit.cleanTotal('home'), 1);
    expect(stats.pitchingLine('home', pitcher: 'p', runsAllowed: 2).last, '0');
    expect(stats.pitchingLine('home', pitcher: 'relief', runsAllowed: 2).sublist(10), ['6.00', '1.00', '4']);
  });

  test('sin crédito de colocación, la sucia no se inventa para el relevista', () {
    final stats = SwlGameBoxData(game(awayRuns: 2), ghostHalf(), [
      pitch(53, 'relief', hits: 1),
      for (final version in [54, 55, 56]) pitch(version, 'relief', outs: 1),
    ]);
    expect(stats.runCredit.runs('home', 'relief'), isNull);
    expect(stats.runCredit.runsLabel('home', 'relief'), '≥1');
    expect(stats.runCredit.cleanRuns('home', 'relief'), 1);
    expect(stats.runCredit.cleanTotal('home'), 1);
  });

  test('un error no confirmado conserva la incertidumbre y el jonrón confirma al bateador', () {
    for (final facts in [null, <String, String>{}, {'0': 'OUT'}, {'0': 'FIRST'}]) {
      final stats = SwlGameBoxData(
        {...game(awayRuns: 2), 'swl_cl_capture_enabled': true},
        [
          play(1, 'ERROR', {
            'batter_id': 'r1', 'batter_base': 1, 'outs_added': 0,
            if (facts != null) 'cl_evidence': {
              'sources': {'0': 'r1'}, 'facts': facts,
            },
          }),
          play(2, 'HIT', {'batter_id': 'r2', 'batter_base': 4,
            'first_to': 0, 'runs': 2, 'scoring_player_ids': ['r1', 'r2']}),
        ],
        [pitch(1, 'p'), pitch(2, 'p', hits: 1)],
      );
      expect(stats.runCredit.runs('home', 'p'), 2);
      expect(stats.runCredit.cleanLabel('home', 'p'), switch (facts?['0']) {
        'OUT' => '1',
        'FIRST' => '2',
        _ => '≥1',
      });
    }
  });


  test('SWL-201244: evidencia original calcula cinco CL y ERA 30', () {
    final facts = swlRoutineErrorEvidence(1, [2, null, null]);
    final stats = SwlGameBoxData(
      {...game(awayRuns: 6), 'swl_cl_capture_enabled': true},
      [
        play(1, 'HIT', {'batter_id': 'b1', 'batter_base': 1, 'runs': 0}),
        play(2, 'HIT', {'batter_id': 'b2', 'batter_base': 1, 'first_to': 2, 'runs': 0}),
        play(3, 'HIT', {'batter_id': 'b3', 'batter_base': 4,
          'first_to': 0, 'second_to': 0, 'runs': 3,
          'scoring_player_ids': ['b1', 'b2', 'b3']}),
        play(4, 'STRIKE', {'batter_id': 'b4', 'plate_appearance_completed': true}),
        play(5, 'HIT', {'batter_id': 'b5', 'batter_base': 1, 'runs': 0}),
        play(6, 'ERROR', {'batter_id': 'b6', 'batter_base': 1,
          'first_to': 2, 'outs_added': 0, 'runs': 0,
          'cl_evidence': {'sources': {'0': 'b6', '1': 'b5'}, 'facts': facts}}),
        play(7, 'HIT', {'batter_id': 'b7', 'batter_base': 4,
          'first_to': 0, 'second_to': 0, 'runs': 3,
          'scoring_player_ids': ['b5', 'b6', 'b7']}),
        for (final v in [8, 9])
          play(v, 'STRIKE', {'batter_id': 'b$v', 'plate_appearance_completed': true}),
      ],
      [
        for (final v in [1, 2, 3, 5, 7]) pitch(v, 'p', hits: 1),
        pitch(6, 'p'),
        for (final v in [4, 8, 9]) pitch(v, 'p', outs: 1, k: 1),
      ]..sort((a,b) => (a['version'] as int).compareTo(b['version'] as int)),
    );
    final line = stats.pitchingLine('home', pitcher: 'p', runsAllowed: 6);
    expect(line.take(6), ['1.0', '5', '6', '5', '0', '3']);
    expect(line.sublist(10), ['30.00', '5.00', '9']);
  });

}
