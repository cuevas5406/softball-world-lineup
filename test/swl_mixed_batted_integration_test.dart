import 'package:flutter_test/flutter_test.dart';
import '../lib/swl_game_box_data.dart';
import '../lib/swl_history_events.dart';
import '../lib/swl_mixed_batted_play.dart';
import '../lib/swl_play_rules.dart';

const state = SwlPlayState(balls:1,strikes:1,outs:0,inning:1,homeRuns:0,
  awayRuns:0,isTop:true,first:true,second:false,third:false);
const credits = [
  {'player_id':'rf','position':'RF','putouts':0,'assist':false,'errors':1},
];
Map<String,dynamic> request() => {
  'safe_destinations':{'0':2,'1':4},'retirements':[],
  'hit_bases':1,'rbi':0,'rbi_sources':[],'error_only_run_sources':[1],
  'would_force_out_without_error':false,'sacrifice_fly':false,
};
Map<String,dynamic> mixed({int hit=1,int errors=1}) => {
  'play_kind':'MIXED_BATTED','batter_id':'b','batter_base':hit,
  'safe_destinations':{'0':2},'retirements':[],
  'errors_added':errors,'outs_added':0,'ab':1,'sf':0,
  'plate_appearance_completed':true,'runs':0,'rbi':0,
  'scoring_player_ids':[],'out_runner_ids':[],
  'compound_undo_available':true,'fielding_credits':credits,
};
Map<String,dynamic> event(int v,String type, Map<String,dynamic> data) => {
  'version':v,'event_type':type,'batting_team_id':'away','inning':1,'event_data':data,
};
Map<String,dynamic> pitch(int v,int hits) => {
  'version':v,'pitcher_id':'p','hits':hits,'outs':0,'walks':0,'strikes_out':0,
};
Map<String,dynamic> game(int runs) => {
  'home_team_id':'home','away_team_id':'away','home_runs':0,'away_runs':runs,
  'inning':1,'is_top':true,'status':'IN_PROGRESS','home_errors':1,
};

void main() {
  test('104: sencillo con error no se transforma en doble ni CE', () {
    final p=swlPreviewMixedPayload(state,request(),expectedError:true,credits:credits);
    expect([p.hits,p.doubles,p.state.second,p.state.awayRuns,p.rbi],[1,0,true,1,0]);
    expect(p.errors,{'rf':1});
  });
  test('104: rechaza error no acreditado, asistencias sin out y marcadores internos', () {
    expect(()=>swlPreviewMixedPayload(state,request(),expectedError:true,credits:[]),throwsStateError);
    expect(()=>swlPreviewMixedPayload(state,request(),expectedError:true,
      credits:[{...credits.single,'assist':true}]),throwsStateError);
    expect(()=>swlPreviewMixedPayload(state,{...request(),'errors_added':1},
      expectedError:true,credits:credits),throwsStateError);
  });
  test('104: Box Score conserva H, VB y base acreditada independientemente del destino', () {
    for (final base in [0,1,2,3]) {
      final data=mixed(hit:base);
      final box=SwlGameBoxData(game(0),[event(1,'COMPOUND_OUT',data)],
        [pitch(1,base==0?0:1)]);
      final row=box.batting['away']!['b']!;
      expect(row.take(7),[1,1,0,base==0?0:1,base==2?1:0,base==3?1:0,0]);
      expect(box.fielding['home']![('rf','RF')]!.errors,1);
    }
  });
  test('104: historial y reversión eliminan jugada completa', () {
    final data=mixed();
    final e=event(1,'COMPOUND_OUT',data);
    final undo=event(2,'UNDO_OUT',{'reverts_version':1});
    expect(swlHistoryLabel('COMPOUND_OUT',data),('H1+E','Sencillo + error defensivo'));
    expect(swlLastUndoEvent([e],1),e);
    expect(swlLastUndoEvent([e],2),isNull);
    expect(swlVisibleHistory([e,undo],2),isEmpty);
    final box=SwlGameBoxData(game(0),[e,undo],[pitch(1,1)]);
    expect(box.batting['away']?['b'],isNull);
  });
  test('104: error mixto no certifica CL sin reconstrucción incluso con HR posterior', () {
    final box=SwlGameBoxData(game(2),[
      event(1,'COMPOUND_OUT',mixed()),
      event(2,'HIT',{'batter_id':'h','batter_base':4,'runs':2,
        'scoring_player_ids':['b','h']}),
    ],[pitch(1,1),pitch(2,1)]);
    expect(box.runCredit.runs('home','p'),2);
    expect(box.runCredit.cleanRuns('home','p'),isNull);
    expect(box.runCredit.cleanTotal('home'),isNull);
  });
}
