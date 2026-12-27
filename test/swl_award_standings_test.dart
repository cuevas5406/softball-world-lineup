import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/swl_award_standings.dart';

void main() {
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
            expect(province, 'Santiago');
            return ['Tamboril'];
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
    await tester.tap(find.text('Santiago').last);
    await tester.pumpAndSettle();
    expect(calls.last, (SwlAwardKind.pitching, SwlAwardPeriod.year, 'Santiago', null));
    await tester.tap(find.byKey(const Key('award-municipality')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tamboril').last);
    await tester.pumpAndSettle();
    expect(calls.last, (SwlAwardKind.pitching, SwlAwardPeriod.year, 'Santiago', 'Tamboril'));
  });
}
