import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/swl_appeal_form.dart';
import '../lib/swl_live_scoreboard_snapshot.dart';

Map<String,dynamic> scoring()=> {
  'safe_destinations':{'2':4,'3':4},
  'retirements':[{'source':0,'kind':'CATCH'},{'source':1,'kind':'TAG'}],
  'runs_before_final_out':[2,3],'scoring_player_ids':['r2','r3'],
  'runs':2,'rbi':2,'sf':1,
};
Map<String,dynamic> latest()=> {
  'version':4,'event_type':'COMPOUND_OUT','batting_team_id':'away',
  'is_top':true,'inning':1,'actor_id':'away-manager','event_data':scoring(),
};
SwlLiveScoreboardSnapshot snapshot([Map<String,dynamic> overrides=const {}]) =>
    SwlLiveScoreboardSnapshot.fromGame({
      'id':'game','home_team_id':'home','away_team_id':'away',
      'home_manager_id':'home-manager','away_manager_id':'away-manager',
      'version':4,'inning':1,'is_top':false,'outs':0,'balls':0,'strikes':0,
      'status':'IN_PROGRESS','swl_cl_capture_enabled':false,...overrides,
    });

void main(){
  test('106-C: exposed options match restricted non-force fourth-out and SF',(){
    final choices=swlAppealChoices(scoring());
    expect(choices.length,3);
    expect(choices.every((c)=>c.source==2 && c.removedRuns==1 && c.removedRbi==1),true);
    expect(choices.first.kind,'EARLY_RETOUCH');
    expect(choices.first.base,2);
    expect(choices.first.rpcParams('game',4),{
      'p_game_id':'game','p_expected_version':4,'p_source':2,'p_base':2,
      'p_kind':'EARLY_RETOUCH','p_window_confirmed':true,'p_review_unchanged':true,
    });
  });
  test('106-C: unknown RBI and conflicting identities fail closed',(){
    expect(swlAppealChoices({...scoring(),'rbi':1}),isEmpty);
    expect(swlAppealChoices({...scoring(),'scoring_player_ids':['r2','r2']}),isEmpty);
    final known=swlAppealChoices({...scoring(),'rbi_sources':[3],'rbi':1,'sf':0});
    expect(known.first.removedRbi,1);
    expect(known.last.removedRbi,0);
  });
  test('106-C: original manager only after half changed; stale or CL active forbidden',(){
    final game=snapshot();
    expect(game.canScore('away-manager'),false);
    expect(swlCanReviewAppeal(game,'away-manager',latest(),undo:false),true);
    expect(swlCanReviewAppeal(game,'home-manager',latest(),undo:false),false);
    expect(swlCanReviewAppeal(snapshot({'version':5}),'away-manager',latest(),undo:false),false);
    expect(swlCanReviewAppeal(snapshot({'swl_cl_capture_enabled':true}),'away-manager',latest(),undo:false),false);
    expect(swlCanReviewAppeal(snapshot({'swl_home_signed':true}),'away-manager',latest(),undo:false),false);
    expect(swlAppealEnabled,false);
  });
  test('106-C: undo only current appeal by same management actor',(){
    final marker={...latest(),'version':5,'event_type':'BASE_APPEAL'};
    expect(swlCanReviewAppeal(snapshot({'version':5}),'away-manager',marker,undo:true),true);
    expect(swlCanReviewAppeal(snapshot({'version':5}),'home-manager',marker,undo:true),false);
    expect(swlCanReviewAppeal(snapshot({'version':6}),'away-manager',marker,undo:true),false);
  });
  testWidgets('106-C: select one ruling and confirm before registration',(tester) async{
    SwlAppealChoice? selected;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>
      TextButton(onPressed:() async {
        selected=await showSwlAppealForm(context,swlAppealChoices(scoring()));
      },child:const Text('Abrir'))))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    final submit=find.widgetWithText(FilledButton,'REGISTRAR APELACIÓN');
    expect(tester.widget<FilledButton>(submit).onPressed,isNull);
    await tester.tap(find.text('Salió antes del fly · corredor de 2B'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(submit).onPressed,isNull);
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(submit).onPressed,isNotNull);
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(selected?.kind,'EARLY_RETOUCH');
    expect(selected?.removedRuns,1);
  });
}
