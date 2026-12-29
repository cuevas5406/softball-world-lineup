import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/swl_advanced_scoreboard.dart';
import '../lib/swl_live_scoreboard_snapshot.dart';

void main() {
  for (final enabled in [true,false]) {
    testWidgets('Hit con out del corredor y tercera quieta: contrato activo=$enabled', (tester) async {
      await tester.binding.setSurfaceSize(const Size(600,1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Map<String,dynamic>? result;
      await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>
        TextButton(onPressed:() async {
          result = await showSwlBattedBallForm(context,
            live:SwlLiveScoreboardSnapshot.fromGame({'outs':0,'bases_state':{'first':true,'third':true}}),
            order:3,batterId:'b',batterName:'Bateador',batterJersey:'3',batterCode:'SWL-0003',
            defensiveError:false,clEnabled:false,allowHitOutHoldThird:enabled);
        },child:const Text('Abrir'))))));
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey(('Corredor en primera',2))));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Out en 2B').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey(('Corredor en tercera',0))));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Se queda en 3B').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('CONFIRMAR BATAZO'));
      final button = tester.widget<FilledButton>(find.widgetWithText(FilledButton,'CONFIRMAR BATAZO'));
      if (!enabled) {
        expect(button.onPressed,isNull);
        return;
      }
      expect(button.onPressed,isNotNull);
      await tester.tap(find.text('CONFIRMAR BATAZO'));
      await tester.pumpAndSettle();
      expect(result?['p_first_to'],-2);
      expect(result?['p_third_to'],3);
      expect(result?['p_batter_base'],1);
    });
  }
}
