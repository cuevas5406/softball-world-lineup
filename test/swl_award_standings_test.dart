import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/swl_award_standings.dart';

void main() {
  test('Pitcheo muestra efectividad, WHIP, limpias, ponches e innings por outs', () {
    final result = SwlPublishedAward.fromJson({
      'state': 'PROVISIONAL', 'revision': 1,
      'positions': [
        {'place': 1, 'name': 'Lanzador', 'score': 75,
          'stats': {'era': 0, 'whip': 1.2, 'earnedRuns': 0, 'strikeouts': 8, 'outs': 17}},
        {'place': 2, 'name': 'Pendiente', 'score': 60,
          'stats': {'earnedRuns': null, 'outs': null}},
      ],
    });
    expect(result.official, isFalse);
    expect(result.rows.first.summary(SwlAwardKind.pitching),
        '75.0 pts · 0.00 EFE · 1.20 WHIP · 0 CL · 8 K · 5.2 IP');
    expect(result.rows.last.summary(SwlAwardKind.pitching), '60.0 pts');
  });

  testWidgets('Inicio y el Top 5 leen el mismo premio oficial con filtros opcionales', (tester) async {
    final calls = <(SwlAwardKind, SwlAwardPeriod, String?, String?)>[];
    Future<SwlPublishedAward?> load(
      SwlAwardKind kind, SwlAwardPeriod period, String start, {
      String? province, String? municipality,
    }) async {
      calls.add((kind, period, province, municipality));
      final pitching = kind == SwlAwardKind.pitching;
      return SwlPublishedAward.fromJson({
        'state': 'OFFICIAL',
        'revision': 7,
        'positions': [
          {
            'place': 1, 'name': pitching ? 'Lanzador Uno' : 'Bateador Uno',
            'score': 75, 'stats': pitching ? {'era': 1.5, 'strikeouts': 6} : {'hits': 12},
          },
          if (pitching)
            {'place': 1, 'name': 'Lanzador Dos', 'score': 75, 'stats': {'whip': 1.1}},
        ],
      });
    }

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ListView(
        children: [
          SwlAwardsHome(load: load, loadMunicipalities: (province) async {
            expect(province, 'Azua');
            return ['Las Charcas'];
          }),
        ],
      )),
    ));
    await tester.pumpAndSettle();
    expect(calls, [
      (SwlAwardKind.batting, SwlAwardPeriod.month, null, null),
      (SwlAwardKind.pitching, SwlAwardPeriod.month, null, null),
    ]);
    expect(find.textContaining('Lanzador Uno y Lanzador Dos'), findsOneWidget);
    await tester.tap(find.text('Año'));
    await tester.pumpAndSettle();
    expect(calls.last, (SwlAwardKind.pitching, SwlAwardPeriod.year, null, null));

    await tester.tap(find.text('Pitcher destacado'));
    await tester.pumpAndSettle();
    expect(find.text('Oficial · Revisión 7'), findsOneWidget);
    expect(find.text('1. Lanzador Uno'), findsOneWidget);
    expect(find.text('1. Lanzador Dos'), findsOneWidget);
    expect(find.textContaining('1.50 EFE'), findsOneWidget);

    await tester.tap(find.byKey(const Key('award-province')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Azua').last);
    await tester.pumpAndSettle();
    expect(calls.last, (SwlAwardKind.pitching, SwlAwardPeriod.year, 'Azua', null));
    await tester.tap(find.byKey(const Key('award-municipality')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Las Charcas').last);
    await tester.pumpAndSettle();
    expect(calls.last, (SwlAwardKind.pitching, SwlAwardPeriod.year, 'Azua', 'Las Charcas'));
  });
}
