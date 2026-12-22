import 'package:flutter_test/flutter_test.dart';
import '../lib/swl_game_box_data.dart';

void main(){
  const scope='RETAINED_CLEAN_HALF';
  Map<String,dynamic> event(int v,String type,Map<String,dynamic> data)=> {
    'version':v,'inning':1,'is_top':true,'batting_team_id':'away',
    'event_type':type,'event_data':data,
  };
  Map<String,dynamic> hit(int v,String id,{bool hr=false})=>event(v,'HIT',{
    'batter_id':id,'pitcher_id':'p','plate_appearance_completed':true,
    'batter_base':hr?4:1,'runs':hr?1:0,'rbi':hr?1:0,
    'scoring_player_ids':hr?[id]:<String>[],
  });
  Map<String,dynamic> pitch(int v,int outs,int hits)=> {
    'version':v,'pitcher_id':'p','outs':outs,'hits':hits,'walks':0,'strikes_out':0,
  };
  Map<String,dynamic> game(int v,int runs)=> {
    'version':v,'inning':1,'is_top':false,'home_team_id':'home','away_team_id':'away',
    'home_runs':0,'away_runs':runs,'home_innings':<int>[],'away_innings':[runs],
    'home_errors':0,'away_errors':0,'swl_cl_capture_enabled':true,
  };
  for(final priorHr in [false,true]){
    final offset=priorHr?1:0;
    final v=5+offset;
    final initial=<Map<String,dynamic>>[
      if(priorHr) hit(1,'hr',hr:true),
      hit(1+offset,'r3'),
      event(2+offset,'HIT',{...(hit(2+offset,'r2')['event_data'] as Map<String,dynamic>),'first_to':2}),
      event(3+offset,'HIT',{...(hit(3+offset,'r1')['event_data'] as Map<String,dynamic>),'first_to':2,'second_to':3}),
      event(4+offset,'OUT',{'batter_id':'out','pitcher_id':'p','plate_appearance_completed':true,
        'runs':0,'rbi':0,'scoring_player_ids':<String>[]}),
    ];
    final finalData=<String,dynamic>{
      'batter_id':'b','pitcher_id':'p','plate_appearance_completed':true,
      'play_kind':'DOUBLE_PLAY','outs_added':2,'sf':1,'ab':0,
      'runs':2,'rbi':2,'scoring_player_ids':['r2','r3'],'runs_before_final_out':[2,3],
      'safe_destinations':{'2':4,'3':4},'retirements':[{'source':0,'kind':'CATCH'},{'source':1,'kind':'TAG'}],
      'rbi_sources':[2,3],'error_only_run_sources':<int>[],
    };
    final overlay=<String,dynamic>{'runs':1,'rbi':1,'scoring_player_ids':['r3'],'runs_before_final_out':[3],
      'rbi_sources':[3],'error_only_run_sources':<int>[]};
    Map<String,dynamic> ledgerRow(int version)=>{'pitcher_id':'p','pitcher':'EARNED','team':'EARNED','version':version};
    final runs=1+offset;
    final proof=<String,dynamic>{'schema':1,'scope':scope,'original_version':v,'inning':1,
      'is_top':true,'pitcher_id':'p','retained_runs':runs,
      'runs':{'r3':ledgerRow(v),if(priorHr)'hr':ledgerRow(1)}};
    final markerData=<String,dynamic>{'appeal_original_version':v,'appeal_removed_runs':1,
      'appeal_kind':'EARLY_RETOUCH','appeal_cl_scope':scope,'appeal_cl_review':proof};
    final pitches=[if(priorHr)pitch(1,0,1),pitch(1+offset,0,1),pitch(2+offset,0,1),pitch(3+offset,0,1),
      pitch(4+offset,1,0),pitch(v,2,0)];
    SwlGameBoxData box({bool projected=false,Map<String,dynamic>? review,bool undo=false,
      List<Map<String,dynamic>>? pitchRows,int? officialRuns}) {
      final p=review??proof;
      return SwlGameBoxData(game(v+(undo?2:1),officialRuns??(undo?runs+1:runs)),[
        ...initial,
        event(v,'COMPOUND_OUT',projected&&!undo?{...finalData,...overlay,'appeal_applied_version':v+1}:finalData),
        event(v+1,'BASE_APPEAL',{...markerData,'appeal_cl_review':p,if(!projected)'score_overlay':overlay}),
        if(undo)event(v+2,'UNDO_APPEAL',{'appeal_original_version':v,'appeal_applied_version':v+1,
          'appeal_removed_runs':1,'appeal_kind':'EARLY_RETOUCH'}),
      ],pitchRows??pitches);
    }
    test('106-M: manager and fan agree on retained CL, prior HR=$priorHr',(){
      for(final projected in [false,true]){
        final result=box(projected:projected);
        expect(result.runCredit.runs('home','p'),runs);
        expect(result.runCredit.cleanRuns('home','p'),runs);
        expect(result.runCredit.cleanTotal('home'),runs);
        expect(result.pitching['home']!['p']![0],3);
        final restored=box(projected:projected,undo:true);
        expect(restored.runCredit.runs('home','p'),runs+1);
        expect(restored.runCredit.cleanRuns('home','p'),runs+1);
        expect(restored.runCredit.cleanTotal('home'),runs+1);
      }
    });
    test('106-M: incomplete, stale or contradictory proof cannot certify CL, prior HR=$priorHr',(){
      for(final bad in [
        {...proof,'original_version':v-1},
        {...proof,'retained_runs':runs+1},
        {...proof,'runs':{'r3':{...ledgerRow(v),'pitcher_id':'wrong'}}},
        {...proof,'runs':{'r3':ledgerRow(v-1),if(priorHr)'hr':ledgerRow(1)}},
        <String,dynamic>{},
      ]){
        final result=box(review:bad);
        expect(result.runCredit.runs('home','p'),runs);
        expect(result.runCredit.cleanRuns('home','p'),isNull);
        expect(result.runCredit.cleanTotal('home'),isNull);
      }
      final duplicate=box(pitchRows:[...pitches,pitches.first]);
      expect(duplicate.runCredit.cleanTotal('home'),isNull);
      expect(box(officialRuns:runs+1).runCredit.cleanTotal('home'),isNull);
    });
  }
}
