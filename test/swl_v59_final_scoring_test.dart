import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/swl_advanced_scoreboard.dart';
import '../lib/swl_compound_form.dart';
import '../lib/swl_compound_play.dart';
import '../lib/swl_fielding_capture.dart';
import '../lib/swl_play_rules.dart';
import '../lib/swl_live_scoreboard_snapshot.dart';

void main() {
  for (final scores in [true, false]) {
    testWidgets('SF y tercer out por toque: carrera antes del out = $scores', (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Map<String, dynamic>? result;
      const state = SwlPlayState(balls: 0, strikes: 0, outs: 1, inning: 1,
        homeRuns: 0, awayRuns: 0, isTop: true, first: true, second: false, third: true);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
        TextButton(onPressed: () async {
          result = await showSwlCompoundPlayForm(context, state, sacrificeOnly: true);
        }, child: const Text('Abrir'))))));
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('compound-source-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Out por toque en 2B').last);
      await tester.pumpAndSettle();
      if (scores) {
        await tester.tap(find.widgetWithText(CheckboxListTile, 'Corredor de 3B'));
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.text('CONTINUAR A DEFENSA'));
      await tester.tap(find.text('CONTINUAR A DEFENSA'));
      await tester.pumpAndSettle();
      expect(result, isNotNull);
      expect(result!['retirements'], [
        {'source': 0, 'at_base': 0, 'kind': 'CATCH'},
        {'source': 1, 'at_base': 2, 'kind': 'TAG'},
      ]);
      expect(result!['runs_before_final_out'], scores ? [3] : []);
      expect(result!['rbi'], scores ? 1 : 0);
      expect(result!['sacrifice_fly'], scores);
      final next = swlPreviewCompoundPayload(state, result!);
      expect(next.awayRuns, scores ? 1 : 0);
    });
  }

  testWidgets('SF simple: solo PO al defensor que captura el elevado', (tester) async {
    List<Map<String, dynamic>>? result;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
      TextButton(onPressed: () async {
        result = await swlChooseFieldingCredits(context, outs: 1, canChargeError: false,
          catchOnly: true, fielders: const [
            (id: 'lf', name: 'Left', position: 'LF', jersey: '7'),
            (id: 'first', name: 'Primera', position: '1B', jersey: '3'),
          ]);
      }, child: const Text('Abrir'))))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Asistencia'), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('diamond-lf')));
    await tester.tap(find.byKey(const ValueKey('diamond-lf')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar créditos'));
    await tester.pumpAndSettle();
    expect(result, [{'player_id': 'lf', 'position': 'LF', 'putouts': 1, 'assist': false, 'errors': 0}]);
  });

  testWidgets('Hit permite conservar tercera sin carrera', (tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Map<String, dynamic>? result;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
      TextButton(onPressed: () async {
        result = await showSwlBattedBallForm(context,
          live: SwlLiveScoreboardSnapshot.fromGame({'outs': 0, 'inning': 1, 'is_top': true, 'bases_state': {'third': true}}),
          order: 3, batterId: 'b', batterName: 'Bateador',
          batterJersey: '3', batterCode: 'SWL-0003', defensiveError: false, clEnabled: false);
      }, child: const Text('Abrir'))))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey(('Corredor en tercera', 0))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Se queda en 3B').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('CONFIRMAR BATAZO'));
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'CONFIRMAR BATAZO')).onPressed, isNotNull);
    await tester.tap(find.text('CONFIRMAR BATAZO'));
    await tester.pumpAndSettle();
    expect(result?['p_third_to'], 3);
  });
}
