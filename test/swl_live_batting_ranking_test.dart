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
        load: (period, start, {province, municipality, sector, required limit}) async {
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
  testWidgets('Pitcheo usa el mismo filtro y muestra datos certificados', (tester) async {
    await tester.pumpWidget(MaterialApp(home: SwlLiveBattingRankingPage(
      kind: SwlAwardKind.pitching, day: DateTime(2026,12,29),
      loadMunicipalities: (_) async => [],
      load: (period, start, {province, municipality, sector, required limit}) async =>
        SwlPublishedAward.fromJson({
          'state':'LIVE','revision':0,'pendingPlayers':1,'positions':[
            {'place':1,'name':'Lanzador','score':100,'stats':{
              'era':2.0,'whip':1.2,'earnedRuns':3,'strikeouts':10,'outs':27,
            }},
          ],
        }),
    )));
    await tester.pumpAndSettle();
    expect(find.text('Top 100 · Pitcheo'), findsOneWidget);
    expect(find.text('1. Lanzador'), findsOneWidget);
    expect(find.textContaining('2.00 EFE'), findsOneWidget);
    expect(find.textContaining('3 CL'), findsOneWidget);
    expect(find.textContaining('pendientes de confirmar'), findsOneWidget);
  });
  testWidgets('Sector se aplica antes del Top y se reinicia al cambiar provincia', (tester) async {
    final calls = <(String?,String?,String?)>[];
    await tester.pumpWidget(MaterialApp(home: SwlLiveBattingRankingPage(
      day:DateTime(2026,12,29),
      loadMunicipalities: (_) async => ['Municipio de prueba'],
      loadSectors: (province,municipality) async => [(key:'sector a',label:'Sector A')],
      load: (period,start,{province,municipality,sector,required limit}) async {
        calls.add((province,municipality,sector));
        return SwlPublishedAward.fromJson({'state':'LIVE','revision':0,'positions':[]});
      },
    )));
    await tester.pumpAndSettle();
    void select(String key,String value) =>
      tester.widget<DropdownButton<String>>(find.byKey(Key(key))).onChanged!(value);
    select('live-ranking-province','Azua');
    await tester.pumpAndSettle();
    select('live-ranking-municipality','Municipio de prueba');
    await tester.pumpAndSettle();
    select('live-ranking-sector','sector a');
    await tester.pumpAndSettle();
    expect(calls.last,('Azua','Municipio de prueba','sector a'));
    select('live-ranking-province','Santo Domingo');
    await tester.pumpAndSettle();
    expect(calls.last,('Santo Domingo',null,null));
    expect(find.byKey(const Key('live-ranking-sector')),findsNothing);
  });
}
