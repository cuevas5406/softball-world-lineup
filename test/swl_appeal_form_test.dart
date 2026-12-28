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

// This suite runs both with the default-off flags and with the LAB release flags.
const releaseFlags = bool.fromEnvironment('SWL_EXPECT_RELEASE_FLAGS', defaultValue:false);

void main(){
  test('106-K: exact reviewed RPC payload, invalid totals and unknown participants',(){
    final old=[
      {'player_id':'f','position':'1B','putouts':1,'assist':false,'errors':0},
      {'player_id':'s','position':'2B','putouts':0,'assist':true,'errors':0},
    ];
    final data={'outs_added':1,'play_kind':'FIELDER_CHOICE','fielding_credits':old};
    final revised=[{...old[0],'putouts':0,'assist':true},{...old[1],'putouts':1,'assist':false}];
    expect(swlAppealDefenseEnabled,releaseFlags);
    expect(swlCanEditAppealDefense(data),true);
    expect(swlCanEditAppealDefense({...data,'fielding_credits':[]}),false);
    for(final (choice,mode) in [
      (const SwlAppealChoice(2,2,'EARLY_RETOUCH',1,1),'ORDINARY'),
      (const SwlAppealChoice(3,3,'EARLY_RETOUCH',1,1,reclassifySf:true),'SF_TO_AB'),
      (const SwlAppealChoice(1,2,'MISSED_BASE',1,1,forced:true),'FORCE_FC'),
      (const SwlAppealChoice(1,2,'MISSED_BASE',1,1,forced:true,reclassifyHit:true),'HIT_TO_FC'),
    ]){
      expect(swlReviewedDefenseAppealParams(choice,'game',4,data,revised),isNull);
      final review=choice.withDefenseReview();
      final params=swlReviewedDefenseAppealParams(review,'game',4,data,revised)!;
      expect(params,{'p_game_id':'game','p_expected_version':4,'p_mode':mode,
        'p_source':choice.source,'p_base':choice.base,'p_kind':choice.kind,
        'p_window_confirmed':true,'p_force_confirmed':choice.forced,
        'p_classification_confirmed':choice.reclassifySf||choice.reclassifyHit,
        'p_review_confirmed':true,'p_credits':revised});
      expect(swlReviewedDefenseAppealParams(review,'game',4,data,[...revised.take(1),{...revised[1],'player_id':'unknown'}]),isNull);
      expect(swlReviewedDefenseAppealParams(review,'game',4,data,[...revised.take(1),{...revised[1],'putouts':2}]),isNull);
    }
  });
  testWidgets('106-K: defender editor requires reconciled totals and explicit confirmation',(tester) async{
    final data={'outs_added':1,'play_kind':'FIELDER_CHOICE','fielding_credits':[
      {'player_id':'f','position':'1B','putouts':1,'assist':false,'errors':0},
      {'player_id':'s','position':'2B','putouts':0,'assist':true,'errors':0},
    ]};
    List<Map<String,dynamic>>? result;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>
      TextButton(onPressed:() async {result=await showSwlAppealDefenseEditor(context,data);},
        child:const Text('Abrir'))))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    final submit=find.widgetWithText(FilledButton,'REGISTRAR APELACIÓN Y CRÉDITOS');
    expect(tester.widget<FilledButton>(submit).onPressed,isNull);
    await tester.tap(find.byTooltip('Restar out').first);
    await tester.pumpAndSettle();
    expect(find.text('Outs acreditados: 0/1 · Errores: 0/0'),findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Añadir out').last);
    await tester.tap(find.byTooltip('Añadir out').last);
    await tester.pumpAndSettle();
    final confirm=find.widgetWithText(CheckboxListTile,'Confirmo todos los créditos defensivos revisados.');
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(result!.single['player_id'],'s');
    expect(result!.single['putouts'],1);
  });


  test('106-J: CL gate permits only fully annulled reconciled half',(){
    final row={...latest(),'event_data':{...scoring(),'sf':0}};
    final active=snapshot({'swl_cl_capture_enabled':true,'away_runs':2,'away_innings':[2]});
    expect(swlAppealClEnabled,releaseFlags);
    expect(swlAppealChoicesForGame(active,row,includeCl:false,includeRetainedCl:false),isEmpty);
    final options=swlAppealChoicesForGame(active,row,includeCl:true,includeRetainedCl:false);
    expect(options,isNotEmpty);
    expect(options.every((c)=>c.removedRuns==2),true);
    final priorRun=snapshot({'swl_cl_capture_enabled':true,'away_runs':3,'away_innings':[3]});
    expect(swlAppealChoicesForGame(priorRun,row,includeCl:true,includeRetainedCl:false),isEmpty);
    final mismatch=snapshot({'swl_cl_capture_enabled':true,'away_runs':3,'away_innings':[2]});
    expect(swlAppealChoicesForGame(mismatch,row,includeCl:true,includeRetainedCl:false),isEmpty);
    expect(swlCanReviewAppeal(active,'away-manager',row,undo:false),releaseFlags);
  });

  test('106-M: retained candidates are independently gated and exclude uncertain defense',(){
    final row={...latest(),'event_data':{...scoring(),'play_kind':'DOUBLE_PLAY'}};
    final active=snapshot({'swl_cl_capture_enabled':true,'away_runs':3,'away_innings':[3]});
    expect(swlAppealRetainedClEnabled,releaseFlags);
    expect(swlAppealChoicesForGame(active,row,includeCl:true,includeRetainedCl:false),isEmpty);
    final allowed=swlAppealChoicesForGame(active,row,includeCl:true,includeRetainedCl:true);
    expect(allowed,isNotEmpty);
    expect(allowed.every((c)=>!c.forced&&!c.reclassifySf&&!c.reclassifyHit),true);
    final errors=snapshot({'swl_cl_capture_enabled':true,'away_runs':3,'away_innings':[3],'home_errors':1});
    expect(swlAppealChoicesForGame(errors,row,includeCl:true,includeRetainedCl:true),isEmpty);
  });

  test('106-H: hit correction requires own flag and clean third tag',(){
    for(final hit in [1,2,3]){
      final data=<String,dynamic>{
        'play_kind':'MIXED_BATTED','batter_base':hit,'ab':1,'sf':0,'errors_added':0,
        'outs_added':1,'plate_appearance_completed':true,
        'safe_destinations':{'0':hit,'1':hit+1,'3':4},
        'retirements':[{'source':2,'kind':'TAG'}],
        'runs_before_final_out':[3],'scoring_player_ids':['r3'],'runs':1,'rbi':1,
      };
      expect(swlAppealHitEnabled,releaseFlags);
      expect(swlAppealChoices(data,includeForce:true,includeHitReclassification:false).where((c)=>c.reclassifyHit),isEmpty);
      final choice=swlAppealChoices(data,includeHitReclassification:true).where((c)=>c.reclassifyHit).single;
      expect(choice.rpcParams('game',4),{
        'p_game_id':'game','p_expected_version':4,'p_source':1,'p_base':2,
        'p_window_confirmed':true,'p_base_force_confirmed':true,
        'p_review_hit_to_fc':true,'p_review_other_unchanged':true,
      });
      for(final bad in [
        {...data,'errors_added':1},
        {...data,'retirements':[{'source':2,'kind':'FORCE'}]},
        {...data,'safe_destinations':{'1':hit+1,'3':4}},
      ]){
        expect(swlAppealChoices(bad,includeHitReclassification:true).where((c)=>c.reclassifyHit),isEmpty);
      }
    }
  });
  testWidgets('106-H: third confirmation required for hit classification',(tester) async{
    SwlAppealChoice? selected;
    const choice=SwlAppealChoice(1,2,'MISSED_BASE',1,1,forced:true,reclassifyHit:true);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>
      TextButton(onPressed:() async {
        selected=await showSwlAppealForm(context,[choice]);
      },child:const Text('Abrir'))))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Omitió 2B (forzada) · corredor de 1B'));
    await tester.pumpAndSettle();
    final submit=find.widgetWithText(FilledButton,'REGISTRAR APELACIÓN');
    final checks=find.byType(CheckboxListTile);
    expect(checks,findsNWidgets(3));
    for(final index in [0,1,2]){
      await tester.ensureVisible(checks.at(index));
      await tester.tap(checks.at(index));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(submit).onPressed,index==2?isNotNull:isNull);
    }
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(selected?.reclassifyHit,true);
  });

  test('106-F: force from 1B removes preceding runner score only when enabled and qualified',(){
    final data=<String,dynamic>{
      'play_kind':'FIELDER_CHOICE','ab':1,'sf':0,'plate_appearance_completed':true,
      'safe_destinations':{'0':1,'1':2,'3':4},
      'retirements':[{'source':2,'kind':'TAG'}],
      'runs_before_final_out':[3],'scoring_player_ids':['r3'],'runs':1,'rbi':1,
    };
    expect(swlAppealForceEnabled,releaseFlags);
    expect(swlAppealChoices(data,includeForce:false,includeHitReclassification:false).where((c)=>c.forced),isEmpty);
    final force=swlAppealChoices(data,includeForce:true).where((c)=>c.forced).single;
    expect(force.source,1);
    expect(force.base,2);
    expect(force.removedRuns,1);
    expect(force.removedRbi,1);
    expect(force.rpcParams('game',4),{
      'p_game_id':'game','p_expected_version':4,'p_source':1,'p_base':2,
      'p_window_confirmed':true,'p_base_force_confirmed':true,'p_review_other_unchanged':true,
    });
    for(final bad in [
      {...data,'play_kind':'MIXED_BATTED','batter_base':1},
      {...data,'errors_added':1},
      {...data,'safe_destinations':{'1':2,'3':4}},
    ]){
      expect(swlAppealChoices(bad,includeForce:true).where((c)=>c.forced),isEmpty);
    }
  });
  testWidgets('106-F: force requires distinct explicit umpire confirmation',(tester) async{
    SwlAppealChoice? selected;
    const choice=SwlAppealChoice(1,2,'MISSED_BASE',1,1,forced:true);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>
      TextButton(onPressed:() async {
        selected=await showSwlAppealForm(context,[choice]);
      },child:const Text('Abrir'))))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Omitió 2B (forzada) · corredor de 1B'));
    await tester.pumpAndSettle();
    final submit=find.widgetWithText(FilledButton,'REGISTRAR APELACIÓN');
    final checks=find.byType(CheckboxListTile);
    expect(checks,findsNWidgets(2));
    await tester.ensureVisible(checks.at(0));
    await tester.tap(checks.at(0));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(submit).onPressed,isNull);
    await tester.ensureVisible(checks.at(1));
    await tester.tap(checks.at(1));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(submit).onPressed,isNotNull);
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(selected?.forced,true);
  });

  test('106-D: SF removal only after separate flag and exact caught fly evidence',(){
    final data={...scoring(),'ab':0,'plate_appearance_completed':true};
    expect(swlAppealSfEnabled,releaseFlags);
    expect(swlAppealChoices(data,includeSfReclassification:false).where((c)=>c.reclassifySf),isEmpty);
    final choices=swlAppealChoices(data,includeSfReclassification:true);
    final sf=choices.where((c)=>c.reclassifySf).toList();
    expect(sf.length,2);
    expect(sf.every((c)=>c.source==3 && c.removedRuns==2 && c.removedRbi==2),true);
    expect(sf.first.rpcParams('game',4),{
      'p_game_id':'game','p_expected_version':4,'p_source':3,'p_base':3,
      'p_kind':'EARLY_RETOUCH','p_window_confirmed':true,
      'p_review_sf_to_ab':true,'p_review_other_unchanged':true,
    });
    final wrong={...data,'retirements':[{'source':0,'kind':'BEFORE_FIRST'}]};
    expect(swlAppealChoices(wrong,includeSfReclassification:true).where((c)=>c.reclassifySf),isEmpty);
  });
  testWidgets('106-D: both confirmations required before SF correction',(tester) async{
    SwlAppealChoice? selected;
    const choice=SwlAppealChoice(3,3,'EARLY_RETOUCH',2,2,reclassifySf:true);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>
      TextButton(onPressed:() async {
        selected=await showSwlAppealForm(context,[choice]);
      },child:const Text('Abrir'))))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salió antes del fly · corredor de 3B'));
    await tester.pumpAndSettle();
    final submit=find.widgetWithText(FilledButton,'REGISTRAR APELACIÓN');
    final checks=find.byType(CheckboxListTile);
    expect(checks,findsNWidgets(2));
    await tester.ensureVisible(checks.at(0));
    await tester.tap(checks.at(0));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(submit).onPressed,isNull);
    await tester.ensureVisible(checks.at(1));
    await tester.tap(checks.at(1));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(submit).onPressed,isNotNull);
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(selected?.reclassifySf,true);
  });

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
    expect(swlAppealEnabled,releaseFlags);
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
