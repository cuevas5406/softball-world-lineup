import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/swl_player_ranking.dart';
import '../lib/swl_award_standings.dart';

void main() {
  test('Formats batting averages with three decimal places', () {
    expect(formatSwlBattingAverage(2 / 3), '.667');
    expect(formatSwlBattingAverage(1), '1.000');
    expect(formatSwlBattingAverage(0), '.000');
    expect(formatSwlBattingAverage(null), '—');
  });

  testWidgets('Loads official leaders only when expanded', (tester) async {
    var requests = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SwlPlayerRanking(load: () async {
          requests++;
          return [(place: 1, name: 'Pelotero de prueba', hits: 12, homeRuns: 3, rbi: null, average: null, playerId: null, photoUrl: null)];
        }),
      ),
    ));

    expect(requests, 0);
    expect(find.text('Pelotero de prueba'), findsNothing);

    await tester.tap(find.text('Ranking de peloteros'));
    await tester.pumpAndSettle();

    expect(requests, 1);
    expect(find.text('Pelotero de prueba'), findsOneWidget);
    expect(find.text('12 H'), findsOneWidget);
    expect(find.text('3 HR'), findsOneWidget);

    await tester.tap(find.text('Ver ranking nacional'));
    await tester.pumpAndSettle();
    expect(find.text('Ranking nacional'), findsOneWidget);
    expect(find.text('🥇'), findsOneWidget);
    expect(find.text('Pelotero de prueba'), findsOneWidget);
    expect(requests, 1);
    expect(find.text('Promedio (AVE)'), const bool.fromEnvironment('SWL_RANKING_AVE_ENABLED') ? findsOneWidget : findsNothing);
    expect(find.text('Impulsadas'), const bool.fromEnvironment('SWL_RANKING_CI_ENABLED') ? findsOneWidget : findsNothing);
  });

  testWidgets('Top 100 abre ambas disciplinas y conserva la revisión publicada', (tester) async {
    final calls = <SwlAwardKind>[];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ListView(children: [
      SwlPlayerRanking(loadNationalTop: (kind, day) async {
        calls.add(kind);
        if (kind == SwlAwardKind.pitching) return null;
        return SwlPublishedAward.fromJson({
          'state': 'OFFICIAL', 'revision': 3,
          'positions': [
            {'place': 1, 'name': 'Primero', 'score': 90, 'stats': {'hits': 15}},
            {'place': 100, 'name': 'Último elegible', 'score': 40, 'stats': {}},
            {'place': 101, 'name': 'Fuera de clasificación', 'score': 39, 'stats': {}},
          ],
        });
      }),
    ]))));
    expect(calls, isEmpty);
    await tester.tap(find.text('Top 100 nacional'));
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    await tester.tap(find.text('Top 100 nacional · Bateo'));
    await tester.pumpAndSettle();
    expect(calls, [SwlAwardKind.batting]);
    expect(find.text('Oficial · Revisión 3'), findsOneWidget);
    expect(find.text('1. Primero'), findsOneWidget);
    expect(find.text('100. Último elegible'), findsOneWidget);
    expect(find.text('101. Fuera de clasificación'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Top 100 nacional · Pitcheo'));
    await tester.pumpAndSettle();
    expect(calls, [SwlAwardKind.batting, SwlAwardKind.pitching]);
    expect(find.textContaining('Sin clasificación nacional publicada'), findsOneWidget);
  });

  testWidgets('Top 100 distingue error de consulta de ausencia de publicación', (tester) async {
    var requests = 0;
    await tester.pumpWidget(MaterialApp(home: SwlNationalTopPage(
      kind: SwlAwardKind.pitching,
      load: (kind, day) async {
        requests++;
        if (requests == 1) throw StateError('Sin conexión');
        return SwlPublishedAward.fromJson({
          'state': 'PROVISIONAL', 'revision': 2,
          'positions': [
            {'place': 1, 'name': 'Lanzador', 'score': 80, 'stats': {'era': 0, 'outs': 27}},
          ],
        });
      },
    )));
    await tester.pumpAndSettle();
    expect(find.text('Reintentar consulta'), findsOneWidget);
    expect(find.textContaining('Sin clasificación nacional publicada'), findsNothing);
    await tester.tap(find.text('Reintentar consulta'));
    await tester.pumpAndSettle();
    expect(find.text('Provisional · Revisión 2'), findsOneWidget);
    expect(find.textContaining('9.0 IP'), findsOneWidget);
    expect(requests, 2);
  });
}
