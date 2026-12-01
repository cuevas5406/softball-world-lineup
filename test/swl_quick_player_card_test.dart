import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/swl_quick_player_card.dart';
import '../lib/swl_stats_profiles.dart';

void main() {
  testWidgets('Ficha conserva datos del encuentro si falla el historial', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => swlShowQuickPlayerCard(context,
          name: 'Pelotero de prueba', matchStats: 'AB 2 · H 1',
          loadIdentity: () async => {'universal_id': 'SWL-0019', 'jersey_number': 19},
          load: () async => throw StateError('Sin conexión')),
        child: const Text('Abrir')),
    ))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Pelotero de prueba'), findsOneWidget);
    expect(find.text('#19 · SWL-0019'), findsOneWidget);
    expect(find.text('AB 2 · H 1'), findsOneWidget);
    expect(find.text('Estadísticas acumuladas no disponibles.'), findsOneWidget);
    await tester.tap(find.byTooltip('Cerrar ficha'));
    await tester.pumpAndSettle();
    expect(find.text('Pelotero de prueba'), findsNothing);
  });

  testWidgets('Ficha permite cambiar disciplinas sin inventar estadísticas', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => swlShowQuickPlayerCard(context,
          name: 'Pelotero de prueba', matchStats: 'Sin jugadas',
          load: () async => const SwlStatsProfile([], {}, playerId: 'player')),
        child: const Text('Abrir')),
    ))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Defensa'));
    await tester.pumpAndSettle();
    expect(find.text('PO — · A — · E —'), findsOneWidget);
    await tester.tap(find.text('Pitcheo'));
    await tester.pumpAndSettle();
    expect(find.text('Sin estadísticas verificadas para este período.'), findsOneWidget);
  });
}
