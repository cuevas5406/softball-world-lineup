import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_award_standings.dart';

void main() {
  testWidgets('Clasificación acumulada consulta el período y conserva los puestos',
    (tester) async {
      final calls = <(SwlAwardPeriod, String, int)>[];
      await tester.pumpWidget(MaterialApp(home: SwlLiveBattingRankingPage(
        day: DateTime(2026,12,29),
        loadMunicipalities: (_) async => [],
        load: (period, start, {province, municipality, required limit}) async {
          calls.add((period,start,limit));
          return SwlPublishedAward.fromJson({
            'state':'LIVE','revision':0,'positions':[
              {'place':1,'name':'Primero','score':90,'stats':{'hits':8}},
              {'place':10,'name':'Décimo','score':50,'stats':{'hits':5}},
            ],
          });
        },
      )));
      await tester.pumpAndSettle();
      expect(calls.last,(SwlAwardPeriod.year,'2026-01-01',100));
      expect(find.text('1. Primero'),findsOneWidget);
      expect(find.text('10. Décimo'),findsOneWidget);
      await tester.tap(find.byKey(const Key('live-ranking-limit')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Top 5 jugadores').last);
      await tester.pumpAndSettle();
      expect(calls.last,(SwlAwardPeriod.year,'2026-01-01',5));
      expect(find.text('1. Primero'),findsOneWidget);
      expect(find.text('10. Décimo'),findsNothing);
      await tester.tap(find.byTooltip('Actualizar ranking'));
      await tester.pumpAndSettle();
      expect(calls.length,3);
    });
}
