import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/swl_compound_form.dart';
import '../lib/swl_play_rules.dart';

void main() {
  testWidgets('FC convencional requiere elegir retiro y conserva bateador en 1B', (tester) async {
    Map<String,dynamic>? result;
    const state=SwlPlayState(balls:0,strikes:0,outs:0,inning:1,homeRuns:0,
      awayRuns:0,isTop:true,first:true,second:false,third:false);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>
      TextButton(onPressed:() async {result=await showSwlCompoundPlayForm(context,state);},
        child:const Text('Abrir'))))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('compound-source-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Out forzado en 2B').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('CONTINUAR A DEFENSA'));
    await tester.tap(find.text('CONTINUAR A DEFENSA'));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!['safe_destinations'], {'0':1});
    expect(result!['retirements'], [{'source':1,'at_base':2,'kind':'FORCE'}]);
    expect(result!['rbi'],0);
  });
}
