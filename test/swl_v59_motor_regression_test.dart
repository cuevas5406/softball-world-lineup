import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_advanced_scoreboard.dart';
import 'package:softball_world_lineup/swl_fielding_capture.dart';
import 'package:softball_world_lineup/swl_game_box_data.dart';
import 'package:softball_world_lineup/swl_history_events.dart';
import 'package:softball_world_lineup/swl_live_scoreboard_snapshot.dart';

const defense = <SwlActiveFielder>[
  (id: 'ss', position: 'SS', name: 'Gabriel Rosario', jersey: '24'),
  (id: 'first', position: '1B', name: 'Luis Pérez', jersey: '96'),
];

void main() {
  test('solicitar y rechazar cancelación no convierte el DP en OUT', () {
    final dp = {'version': 8, 'event_type': 'DOUBLE_PLAY'};
    final events = <SwlRow>[
      dp,
      {'version': 9, 'event_type': 'CANCEL_REQUEST'},
      {'version': 10, 'event_type': 'CANCEL_REJECT'},
      {'version': 11, 'event_type': 'BALL'},
    ];
    expect(swlLastUndoEvent(events, 8), dp);
    expect(swlLastUndoEvent(events, 9), dp);
    expect(swlLastUndoEvent(events, 10), dp);
    expect(swlHistoryVersion(swlLastUndoEvent(events, 10)?['version']), 8);
    expect(swlLastUndoEvent(events, 11), isNull);
    expect(
      swlLastUndoEvent([
        ...events.take(1),
        {
          'version': 9,
          'event_type': 'UNDO_OUT',
          'event_data': {'reverts_version': 8},
        },
      ], 9),
      isNull,
    );
  });

  test('el Box Score conserva titular y relevos de un mismo turno', () {
    final substitutions = <SwlRow>[
      {
        'batting_order': 3,
        'outgoing_player_id': '88',
        'incoming_player_id': '96',
      },
      {
        'batting_order': 3,
        'outgoing_player_id': '96',
        'incoming_player_id': 'last-reserve',
      },
    ];
    final stats = SwlGameBoxData(
      {'home_team_id': 'home', 'away_team_id': 'away'},
      [
        for (final (version, id) in [(1, '88'), (3, '96')])
          {
            'version': version,
            'event_type': 'HIT',
            'batting_team_id': 'away',
            'event_data': {'batter_id': id, 'batter_base': 1, 'runs': 0},
          },
      ],
      [],
    );
    final bats = stats.batting['away']!;
    expect([bats['88']![3], bats['96']![3]], [1, 1]);
    expect(SwlGameBoxData.total(bats.values, 11)[3], 2);
    final order = swlBoxBattingOrder(
      [
        {'player_id': 'second', 'order': 2},
        {'player_id': 'first', 'order': 1},
        {'player_id': 'last-reserve', 'order': 3},
      ],
      substitutions,
      [...bats.keys, 'legacy'],
    );
    expect(order, [
      (order: 1, playerId: 'first'),
      (order: 2, playerId: 'second'),
      (order: 3, playerId: '88'),
      (order: 3, playerId: '96'),
      (order: 3, playerId: 'last-reserve'),
      (order: null, playerId: 'legacy'),
    ]);
  });

  testWidgets('el error exige una elección explícita en su formulario', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(600, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Map<String, dynamic>? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => saved = await showSwlBattedBallForm(
                context,
                live: SwlLiveScoreboardSnapshot.fromGame({'outs': 0}),
                order: 3,
                batterId: '88',
                batterName: 'Bateador',
                batterJersey: '88',
                batterCode: 'SWL-0088',
                defensiveError: true,
                clEnabled: true,
                fielders: defense,
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Usar out sugerido'), findsNothing);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'REGISTRAR ERROR'),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('Responsable del error'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('diamond-ss')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar créditos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('REGISTRAR ERROR'));
    await tester.pumpAndSettle();
    expect(saved?[swlFieldingPayloadKey], [
      {
        'player_id': 'ss',
        'position': 'SS',
        'putouts': 0,
        'assist': false,
        'errors': 1,
      },
    ]);
    expect(saved?['cl_evidence'], isEmpty);
  });

  testWidgets('un DP captura dos PO y una asistencia', (tester) async {
    List<Map<String, dynamic>>? credits;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => credits = await swlChooseFieldingCredits(
                context,
                fielders: defense,
                outs: 2,
                canChargeError: false,
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Out (PO)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('diamond-first')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('diamond-first')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Asistencia'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('diamond-ss')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar créditos'));
    await tester.pumpAndSettle();
    expect(credits, [
      {
        'player_id': 'ss',
        'position': 'SS',
        'putouts': 0,
        'assist': true,
        'errors': 0,
      },
      {
        'player_id': 'first',
        'position': '1B',
        'putouts': 2,
        'assist': false,
        'errors': 0,
      },
    ]);
  });
}
