import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_advanced_scoreboard.dart';

void main() {
  testWidgets('Historial muestra primero la entrada más reciente', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SwlPlayHistoryList(
      awayTeam: 'Visita',
      homeTeam: 'Casa',
      plays: [
        SwlScorePlayRecord(inning: 1, isTopInning: true, description: 'Primera jugada',
            notation: 'O', batterName: 'Primer bateador'),
        SwlScorePlayRecord(inning: 2, isTopInning: false, description: 'Última jugada',
            notation: 'H1', batterName: 'Último bateador'),
        SwlScorePlayRecord(inning: 0, isTopInning: false, description: 'Jugada histórica',
            notation: 'O', batterName: 'Pelotero', hasRecordedHalf: false),
      ],
    ))));
    final newest = find.text('Último bateador: Última jugada');
    final oldest = find.text('Primer bateador: Primera jugada');
    expect(find.text('Entrada sin registrar'), findsOneWidget);
    expect(tester.getTopLeft(newest).dy, lessThan(tester.getTopLeft(oldest).dy));
  });
}
