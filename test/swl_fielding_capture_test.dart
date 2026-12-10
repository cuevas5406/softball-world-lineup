import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_fielding_capture.dart';

void main() {
  testWidgets('La asistencia por error sin out corresponde a otro defensor', (tester) async {
    List<Map<String, dynamic>>? result;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () async => result = await swlChooseFieldingCredits(
          context, outs: 0, canChargeError: false, errorFielderId: 'first',
          fielders: const [
            (id: 'first', name: 'Primera', position: '1B', jersey: '3'),
            (id: 'sf', name: 'Jardinero corto', position: 'SF', jersey: '7'),
          ],
        ),
        child: const Text('Asistencia por error'),
      ),
    ))));
    await tester.tap(find.text('Asistencia por error'));
    await tester.pumpAndSettle();
    expect(find.text('Registrar solo el error'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('diamond-first')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Registrar créditos')).onPressed, isNull);
    await tester.tap(find.byTooltip('Deshacer última selección'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('diamond-sf')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar créditos'));
    await tester.pumpAndSettle();
    expect(result, [
      {'player_id': 'sf', 'position': 'SF', 'putouts': 0, 'assist': true, 'errors': 0},
    ]);
  });

  testWidgets('El doble play conserva dos PO y la asistencia del SF', (tester) async {
    List<Map<String, dynamic>>? result;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () async => result = await swlChooseFieldingCredits(
          context,
          fielders: const [
            (id: 'sf', name: 'Jardinero corto', position: 'SF', jersey: '7'),
            (id: 'first', name: 'Primera', position: '1B', jersey: '3'),
            (id: 'second', name: 'Segunda', position: '2B', jersey: '4'),
          ],
          outs: 2,
          canChargeError: false,
        ),
        child: const Text('Doble play'),
      ),
    ))));
    await tester.tap(find.text('Doble play'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('diamond-second')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar con créditos parciales'));
    await tester.pumpAndSettle();
    expect(result, isNull);
    await tester.tap(find.text('Completar créditos'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('diamond-first')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Asistencia'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('diamond-sf')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar créditos'));
    await tester.pumpAndSettle();
    expect(result, [
      {'player_id': 'sf', 'position': 'SF', 'putouts': 0, 'assist': true, 'errors': 0},
      {'player_id': 'first', 'position': '1B', 'putouts': 1, 'assist': false, 'errors': 0},
      {'player_id': 'second', 'position': '2B', 'putouts': 1, 'assist': false, 'errors': 0},
    ]);
  });

  testWidgets('Confirma el defensor elegido o permite anotar solo la jugada', (tester) async {
    List<Map<String, dynamic>>? result;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () async => result = await swlChooseFieldingCredits(
          context,
          fielders: const [(id: 'fielder', name: 'Defensor', position: 'SS', jersey: '24')],
          outs: 0,
          canChargeError: true,
        ),
        child: const Text('Error defensivo'),
      ),
    ))));
    await tester.tap(find.text('Error defensivo'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('diamond-fielder')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar créditos'));
    await tester.pumpAndSettle();
    expect(result, [
      {'player_id': 'fielder', 'position': 'SS', 'putouts': 0, 'assist': false, 'errors': 1},
    ]);

    await tester.tap(find.text('Error defensivo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Solo jugada'));
    await tester.pumpAndSettle();
    expect(result, isEmpty);
  });
}
