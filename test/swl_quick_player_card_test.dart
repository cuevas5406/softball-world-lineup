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

  testWidgets('Ficha pública oculta identidad y estadísticas al revocar y al volver a la app', (tester) async {
    var allowed = true;
    var historyReads = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => swlShowQuickPlayerCard(context,
          name: 'Ficha pública', matchStats: 'AB 2 · H 1', revalidatePublic: true,
          loadIdentity: () async => allowed ? {'name': 'Identidad autorizada', 'code': 'SWL-0099'} : null,
          load: () async {
            historyReads++;
            return const SwlStatsProfile([], {}, playerId: 'player');
          }),
        child: const Text('Abrir')),
    ))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Identidad autorizada'), findsOneWidget);
    expect(historyReads, 1);
    allowed = false;
    await tester.tap(find.byTooltip('Compartir ficha como imagen'));
    await tester.pumpAndSettle();
    expect(find.text('Ficha pública no disponible'), findsOneWidget);
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(find.text('Identidad autorizada'), findsNothing);
    expect(find.text('AB 2 · H 1'), findsNothing);
    expect(find.text('Ficha pública no disponible'), findsOneWidget);
    allowed = true;
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(find.text('Identidad autorizada'), findsOneWidget);
    expect(historyReads, 2);
    // Android first loses focus; frames are still enabled in inactive.
    // A paused app does not render frames until it returns to the foreground.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.text('Identidad autorizada'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    allowed = false;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Ficha pública no disponible'), findsOneWidget);
    await tester.tap(find.byTooltip('Cerrar ficha'));
    await tester.pumpAndSettle();
  });
}
