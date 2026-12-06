import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_fielding_capture.dart';

void main() {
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
