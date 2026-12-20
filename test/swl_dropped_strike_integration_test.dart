import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/swl_compound_form.dart';
import '../lib/swl_dropped_strike_play.dart';
import '../lib/swl_game_box_data.dart';
import '../lib/swl_history_events.dart';
import '../lib/swl_pitching_stats.dart';
import '../lib/swl_play_rules.dart';

const state=SwlPlayState(balls:1,strikes:2,outs:0,inning:1,homeRuns:0,awayRuns:0,
  isTop:true,first:false,second:false,third:false);
Map<String,dynamic> request()=>{'safe_destinations':{'0':1},'retirements':[],
  'advance_cause':'WILD_PITCH'};
Map<String,dynamic> drop({String cause='WILD_PITCH', int outs=0})=> {
  'play_kind':'DROPPED_THIRD_STRIKE','advance_cause':cause,'batter_id':'b','pitcher_id':'p',
  'batter_base':0,'safe_destinations':outs==0?{'0':1}:{},
  'retirements':[if(outs>0) {'source':0,'at_base':1,'kind':'BEFORE_FIRST'}],
  'errors_added':0,'outs_added':outs,'ab':1,'sf':0,'plate_appearance_completed':true,
  'runs':0,'rbi':0,'scoring_player_ids':[],'out_runner_ids':[if(outs>0)'b'],
  'compound_undo_available':true,
};
Map<String,dynamic> event(int v,String type,Map<String,dynamic> d)=> {
  'version':v,'event_type':type,'batting_team_id':'away','inning':1,'event_data':d,
};
Map<String,dynamic> pitch(int v,{int outs=0,int hits=0,int k=1})=> {
  'version':v,'pitcher_id':'p','outs':outs,'hits':hits,'walks':0,'strikes_out':k,
};
Map<String,dynamic> game(int runs)=> {
  'home_team_id':'home','away_team_id':'away','home_runs':0,'away_runs':runs,
  'inning':1,'is_top':true,'status':'IN_PROGRESS','home_errors':0,
};

void main(){
  test('105: K sin out conserva base, contador y una PA/VB',(){
    final p=swlPreviewDroppedStrikePayload(state,request());
    expect([p.plateAppearances,p.atBats,p.strikeouts,p.hits,p.state.outs],[1,1,1,0,0]);
    expect(p.state.first,true);
    expect(p.state.strikes,0);
  });
  test('105: primera ocupada solo permite opción con dos outs',(){
    expect(swlCanDroppedStrike(state.copy(first:true)),false);
    expect(swlCanDroppedStrike(state.copy(first:true,outs:2)),true);
    expect(()=>swlPreviewDroppedStrikePayload(state.copy(strikes:1),request()),throwsStateError);
    expect(()=>swlPreviewDroppedStrikePayload(state.copy(first:true),request()),throwsStateError);
  });
  test('105: rechaza clasificación interna, créditos y retiros incompatibles',(){
    expect(()=>swlPreviewDroppedStrikePayload(state,{...request(),'rbi':1}),throwsStateError);
    expect(()=>swlPreviewDroppedStrikePayload(state,{...request(),'advance_cause':'STEAL'}),throwsStateError);
    expect(()=>swlPreviewDroppedStrikePayload(state,request(),credits:[
      {'player_id':'c','putouts':1,'assist':false,'errors':0}]),throwsStateError);
    expect(()=>swlPreviewDroppedStrikePayload(state,request(),credits:[
      {'player_id':'c','putouts':0,'assist':false,'errors':1}]),throwsStateError);
  });
  test('105: Box Score distingue K de out y de contacto incluso con columnas legacy',(){
    for(final outs in [0,1]){
      final e=event(1,'COMPOUND_OUT',drop(outs:outs));
      final box=SwlGameBoxData(game(0),[e],[{...pitch(1,outs:outs),
        'pitch_count':1,'pitch_balls':0,'pitch_strikes':0,'pitch_in_play':1}]);
      expect(box.batting['away']!['b'],[1,1,0,0,0,0,0,0,0,1,0]);
      final line=box.pitchingLine('home',pitcher:'p',runsAllowed:0);
      expect(line[0],outs==0?'0.0':'0.1');
      expect(line[5],'1');
      expect(line.sublist(7,10),['0','1','1']);
      expect(line.last,'1');
    }
  });
  test('105: historial diferencia WP/PB y deshacer no exige out',(){
    final d=drop(cause:'PASSED_BALL');
    final e=event(1,'COMPOUND_OUT',d);
    final undo=event(2,'UNDO_OUT',{'reverts_version':1});
    expect(swlHistoryLabel('COMPOUND_OUT',d),('K+PB','Tercer strike no retenido · PB'));
    expect(swlLastUndoEvent([e],1),e);
    expect(swlDroppedStrikeVersions([e]),{1});
    expect(swlDroppedStrikeVersions([e,undo]),isEmpty);
    expect(swlVisibleHistory([e,undo],2),isEmpty);
    final box=SwlGameBoxData(game(0),[e,undo],[pitch(1)]);
    expect(box.batting['away']?['b'],isNull);
    expect(box.pitchingLine('home',pitcher:'p',runsAllowed:0)[5],'0');
  });
  test('105: tarjeta de lanzador cuenta un strike y cero contacto',(){
    final p=SwlPitchingTotals();
    p.add({...pitch(1),'pitch_count':1,'pitch_balls':0,'pitch_strikes':0,'pitch_in_play':1},
      droppedStrike:true);
    expect([p.pitches,p.strikes,p.inPlay,p.strikeouts,p.outs],[1,1,0,1,0]);
  });
  test('105: PB o causa desconocida conserva C pero no certifica CL tras HR',(){
    for(final cause in ['PASSED_BALL','UNCATCHED']){
      final box=SwlGameBoxData(game(2),[
        event(1,'COMPOUND_OUT',drop(cause:cause)),
        event(2,'HIT',{'batter_id':'h','batter_base':4,'runs':2,'scoring_player_ids':['b','h']}),
      ],[pitch(1),pitch(2,hits:1,k:0)]);
      expect(box.runCredit.runs('home','p'),2);
      expect(box.runCredit.cleanRuns('home','p'),isNull);
      expect(box.runCredit.cleanTotal('home'),isNull);
    }
  });
  testWidgets('105: formulario ponche sin out sin H ni CE, no pide defensa', (tester) async {
    Map<String,dynamic>? result;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>
      TextButton(onPressed:() async {result=await showSwlCompoundPlayForm(context,state,droppedStrike:true);},
        child:const Text('Abrir'))))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Tercer strike no retenido'),findsOneWidget);
    expect(find.text('Carreras impulsadas'),findsNothing);
    expect(find.text('Hit acreditado (no destino final)'),findsNothing);
    await tester.ensureVisible(find.text('REGISTRAR PONCHE'));
    await tester.tap(find.text('REGISTRAR PONCHE'));
    await tester.pumpAndSettle();
    expect(result,{'safe_destinations':{'0':1},'retirements':[],'advance_cause':'UNCATCHED'});
  });
}
