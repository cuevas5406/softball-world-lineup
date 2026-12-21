import 'package:flutter_test/flutter_test.dart';
import '../lib/swl_game_box_data.dart';
import '../lib/swl_history_events.dart';
import '../lib/swl_pitch_run_credit.dart';

SwlRow event(int v,String type,Map<String,dynamic> data) => {
  'version':v,'event_type':type,'batting_team_id':'away',
  'inning':1,'is_top':true,'event_data':data,
};
SwlRow hit(int v,String id) => event(v,'HIT',{
  'batter_id':id,'pitcher_id':'p','batter_base':1,'runs':0,
  'rbi':0,'scoring_player_ids':[],'plate_appearance_completed':true,
});
SwlRow original()=>event(3,'COMPOUND_OUT',{
  'batter_id':'b','pitcher_id':'p','play_kind':'DOUBLE_PLAY','outs_added':2,
  'ab':0,'sf':1,'plate_appearance_completed':true,'runs':2,'rbi':2,
  'scoring_player_ids':['r2','r3'],'runs_before_final_out':[2,3],
  'safe_destinations':{'2':4,'3':4},'compound_undo_available':true,
  'fielding_credits':[
    {'player_id':'f','position':'CF','putouts':1,'assist':false,'errors':0},
    {'player_id':'g','position':'1B','putouts':1,'assist':false,'errors':0},
  ],
});
Map<String,dynamic> overlay()=>{'runs':1,'rbi':1,'scoring_player_ids':['r3'],
  'runs_before_final_out':[3]};
SwlRow marker({bool projected=false,Map<String,dynamic>? revised})=>event(4,'BASE_APPEAL',{
  'appeal_original_version':3,'appeal_kind':'EARLY_RETOUCH','appeal_removed_runs':1,
  if(!projected) 'score_overlay':revised??overlay(),
});
SwlRow undo()=>event(5,'UNDO_APPEAL',{
  'appeal_original_version':3,'appeal_applied_version':4,
  'appeal_kind':'EARLY_RETOUCH','appeal_removed_runs':1,
});
SwlRow game(int runs,int version)=> {
  'version':version,'home_team_id':'home','away_team_id':'away',
  'home_runs':0,'away_runs':runs,'home_hits':0,'away_hits':2,'home_errors':0,'away_errors':0,
  'inning':1,'is_top':false,'status':'IN_PROGRESS','swl_cl_capture_enabled':false,
};
List<SwlRow> pitches()=>[
  for(final v in [1,2,3]) {'version':v,'pitcher_id':'p','outs':v==3?2:0,
    'hits':v==3?0:1,'walks':0,'strikes_out':0,'pitch_count':1,
    'pitch_balls':0,'pitch_strikes':0,'pitch_in_play':1},
];
List<SwlRow> stream()=>[hit(1,'r2'),hit(2,'r3'),original(),marker()];

void main(){
  test('106-L plan: retained earned runs require a complete error-free half',(){
    final a=event(1,'OUT',{'batter_id':'a','pitcher_id':'p','plate_appearance_completed':true,
      'runs':0,'scoring_player_ids':[]});
    final b=hit(2,'r2'), c=hit(3,'r3');
    final corrected=event(4,'COMPOUND_OUT',{...original()['event_data'] as Map,
      ...overlay(),'appeal_applied_version':5});
    final half=[a,b,c,corrected];
    final ps=[for(final v in [1,2,3,4]) {'version':v,'pitcher_id':'p','outs':v==1?1:v==4?2:0}];
    Map<String,dynamic>? plan(List<SwlRow> rows,List<SwlRow> pitches,{int errors=0,bool complete=true,int runs=1})=>
      swlPlanRetainedCleanAppeal(half:rows,pitches:pitches,officialRuns:runs,officialErrors:errors,completeHalf:complete);
    expect(plan(half,ps),{'schema':1,'runs':{'r3':{'pitcher_id':'p','pitcher':'EARNED','team':'EARNED'}}});
    expect(plan(half,ps,errors:1),isNull);
    expect(plan(half,ps,complete:false),isNull);
    expect(plan(half,ps,runs:2),isNull);
    expect(plan(half,[...ps.take(3),{...ps.last,'pitcher_id':'reliever'}]),isNull);
    expect(plan(half,[...ps.take(3),{...ps.last,'outs':1}]),isNull);
    expect(plan([...half.take(3),{...corrected,'event_data':{...corrected['event_data'] as Map,
      'scoring_player_ids':['other']}}],ps),isNull);
    expect(plan([a,{...b,'event_type':'ERROR'},c,corrected],ps),isNull);
  });

  test('106-K: review replaces credited defender without increasing outs or stale route',(){
    final before=[
      {'player_id':'f','position':'1B','putouts':1,'assist':false,'errors':0},
      {'player_id':'g','position':'2B','putouts':0,'assist':true,'errors':0},
    ];
    final after=[
      {'player_id':'f','position':'1B','putouts':0,'assist':true,'errors':0,'reviewed':true},
      {'player_id':'g','position':'2B','putouts':1,'assist':false,'errors':0,'reviewed':true},
    ];
    final play=event(3,'COMPOUND_OUT',{
      'batter_id':'b','pitcher_id':'p','play_kind':'FIELDER_CHOICE','outs_added':1,
      'ab':1,'sf':0,'plate_appearance_completed':true,'runs':1,'rbi':1,
      'scoring_player_ids':['r3'],'runs_before_final_out':[3],
      'safe_destinations':{'0':1,'1':2,'3':4},'retirements':[{'source':2,'kind':'TAG'}],
      'swl_fielding_route':['2B','1B'],'fielding_credits':after,
    });
    final correction=event(4,'BASE_APPEAL',{
      'appeal_original_version':3,'appeal_kind':'MISSED_BASE','appeal_removed_runs':1,
      'appeal_force_confirmed':true,'appeal_force_scope':'FC_UNCHANGED',
      'appeal_review_other_unchanged':true,
      'appeal_defense_review':{'confirmed':true,'before':before,'after':after},
      'score_overlay':{'runs':0,'rbi':0,'scoring_player_ids':[],
        'runs_before_final_out':[],'swl_fielding_route':null},
    });
    final rows=[hit(1,'r2'),hit(2,'r3'),play,correction];
    final ps=pitches();ps.last['outs']=1;
    final box=SwlGameBoxData(game(0,4),rows,ps);
    expect(box.fielding['home']![('g','2B')]!.putouts,1);
    expect(box.fielding['home']![('f','1B')]!.assists,1);
    expect(box.fielding['home']!.values.fold<int>(0,(n,v)=>n+v.putouts),1);
    final effective=swlEffectiveAppealEvents(rows,4);
    expect(effective.unresolvedTeams,isEmpty);
    expect(effective.events.last['event_data']['swl_fielding_route'],isNull);
    final invalid=event(4,'BASE_APPEAL',{...correction['event_data'] as Map,
      'appeal_defense_review':{'confirmed':true,'before':before,'after':[
        {...after[0],'player_id':'unproven'},after[1]]}});
    final bad=swlEffectiveAppealEvents([...rows.take(3),invalid],4);
    expect(bad.unresolvedTeams,{'away'});
    expect(bad.events.last['event_data']['fielding_credits'],isEmpty);
    final restored={...play,'event_data':{...play['event_data'] as Map,'fielding_credits':before}};
    final undone=event(5,'UNDO_APPEAL',{'appeal_original_version':3,'appeal_applied_version':4,
      'appeal_kind':'MISSED_BASE','appeal_removed_runs':1});
    final undoBox=SwlGameBoxData(game(1,5),[...rows.take(2),restored,correction,undone],ps);
    expect(undoBox.fielding['home']![('f','1B')]!.putouts,1);
    expect(undoBox.fielding['home']![('g','2B')]!.assists,1);
  });

  test('CL: complete annulment certifies zero, other halves retain their own CL',(){
    final play=original();
    final d=play['event_data'] as Map;
    d['retirements']=[{'source':0,'kind':'CATCH'},{'source':1,'kind':'TAG'}];
    final correction=event(4,'BASE_APPEAL',{
      'appeal_original_version':3,'appeal_kind':'EARLY_RETOUCH','appeal_removed_runs':2,
      'appeal_classification':'SF_TO_AB','appeal_review_other_unchanged':true,
      'score_overlay':{'runs':0,'rbi':0,'scoring_player_ids':[],'runs_before_final_out':[],
        'ab':1,'sf':0},
    });
    final rows=[hit(1,'r2'),hit(2,'r3'),play,correction];
    final zero=SwlGameBoxData({...game(0,4),'swl_cl_capture_enabled':true},rows,pitches());
    expect(zero.runCredit.runs('home','p'),0);
    expect(zero.runCredit.cleanRuns('home','p'),0);
    expect(zero.runCredit.cleanTotal('home'),0);
    final homer={...event(5,'HIT',{
      'batter_id':'h','pitcher_id':'q','batter_base':4,'runs':1,'rbi':1,
      'scoring_player_ids':['h'],'plate_appearance_completed':true,
    }),'inning':2};
    final ps=[...pitches(),{...pitches().last,'version':5,'pitcher_id':'q','outs':0,'hits':1}];
    final next=SwlGameBoxData({...game(1,5),'inning':2,'away_hits':3,
      'swl_cl_capture_enabled':true},[...rows,homer],ps);
    expect(next.runCredit.cleanRuns('home','p'),0);
    expect(next.runCredit.cleanRuns('home','q'),1);
    expect(next.runCredit.cleanTotal('home'),1);
  });
  test('CL: partial appeal does not certify a stale earned-run minimum',(){
    final homer={...event(5,'HIT',{
      'batter_id':'h','pitcher_id':'q','batter_base':4,'runs':1,'rbi':1,
      'scoring_player_ids':['h'],'plate_appearance_completed':true,
    }),'inning':2};
    final ps=[...pitches(),{...pitches().last,'version':5,'pitcher_id':'q','outs':0,'hits':1}];
    final data=SwlGameBoxData({...game(2,5),'inning':2,'away_hits':3,
      'swl_cl_capture_enabled':true},[...stream(),homer],ps);
    expect(data.runCredit.runs('home','p'),1);
    expect(data.runCredit.cleanRuns('home','p'),isNull);
    expect(data.runCredit.cleanLabel('home','p'),'—');
    expect(data.runCredit.cleanRuns('home','q'),1);
    expect(data.runCredit.cleanTotal('home'),isNull);
    expect(data.runCredit.cleanTotalLabel('home'),'≥1');
  });

  test('106-H: clean hit to FC projection and undo preserve PA, IP and defense',(){
    for(final bases in [1,2,3]){
      final play=event(3,'COMPOUND_OUT',{
        'batter_id':'b','pitcher_id':'p','play_kind':'MIXED_BATTED','outs_added':1,
        'batter_base':bases,'errors_added':0,'ab':1,'sf':0,'plate_appearance_completed':true,
        'runs':1,'rbi':1,'scoring_player_ids':['r3'],'runs_before_final_out':[3],
        'safe_destinations':{'0':bases,'1':bases+1,'3':4},
        'retirements':[{'source':2,'kind':'TAG'}],
        'fielding_credits':[{'player_id':'f','position':'1B','putouts':1,'assist':false,'errors':0}],
      });
      final revised={'runs':0,'rbi':0,'scoring_player_ids':[],'runs_before_final_out':[],
        'play_kind':'FIELDER_CHOICE','batter_base':0};
      final ps=pitches();ps.last['outs']=1;
      final before=<String,dynamic>{...ps.last,'hits':1};
      final correction=event(4,'BASE_APPEAL',{
        'appeal_original_version':3,'appeal_kind':'MISSED_BASE','appeal_removed_runs':1,
        'appeal_classification':'HIT_TO_FC','appeal_force_confirmed':true,
        'appeal_review_other_unchanged':true,'score_overlay':revised,
        'pitch_before':before,'pitch_after':ps.last,
      });
      final rows=[hit(1,'r2'),hit(2,'r3'),play,correction];
      final box=SwlGameBoxData(game(0,4),rows,ps);
      expect(box.batting['away']!['b'],[1,1,0,0,0,0,0,0,0,0,0]);
      expect(box.runCredit.runs('home','p'),0);
      expect(box.incompleteRuns,isEmpty);
      expect(box.fielding['home']!.values.fold<int>(0,(n,v)=>n+v.putouts),1);
      expect(box.pitchingLine('home',pitcher:'p',runsAllowed:0)[0],'0.1');
      final projected=[...rows.take(2),{...play,'event_data':{
        ...play['event_data'] as Map,...revised,'appeal_applied_version':4}},
        event(4,'BASE_APPEAL',{'appeal_original_version':3,'appeal_kind':'MISSED_BASE','appeal_removed_runs':1})];
      expect(swlEffectiveAppealEvents(projected,4).unresolvedTeams,isEmpty);
      expect(SwlGameBoxData(game(0,4),projected,ps).batting['away']!['b'],box.batting['away']!['b']);
      final undone=event(5,'UNDO_APPEAL',{
        'appeal_original_version':3,'appeal_applied_version':4,'appeal_kind':'MISSED_BASE',
        'appeal_removed_runs':1,'appeal_classification':'HIT_TO_FC',
      });
      final restored=SwlGameBoxData({...game(1,5),'away_hits':3},[...rows,undone],[...ps.take(2),before]);
      expect(restored.batting['away']!['b']![3],1);
      expect(restored.batting['away']!['b']![7],1);
      expect(restored.incompleteRuns,isEmpty);
      final bad=event(4,'BASE_APPEAL',{...correction['event_data'] as Map,
        'pitch_after':{...ps.last,'outs':2}});
      expect(swlEffectiveAppealEvents([...rows.take(3),bad],4).unresolvedTeams,{'away'});
    }
  });

  test('106-F: forced FC correction preserves no-hit PA and defensive out',(){
    final play=event(3,'COMPOUND_OUT',{
      'batter_id':'b','pitcher_id':'p','play_kind':'FIELDER_CHOICE','outs_added':1,
      'ab':1,'sf':0,'plate_appearance_completed':true,'runs':1,'rbi':1,
      'scoring_player_ids':['r3'],'runs_before_final_out':[3],
      'safe_destinations':{'0':1,'1':2,'3':4},
      'retirements':[{'source':2,'kind':'TAG'}],
      'fielding_credits':[{'player_id':'f','position':'1B','putouts':1,'assist':false,'errors':0}],
    });
    final correction=event(4,'BASE_APPEAL',{
      'appeal_original_version':3,'appeal_kind':'MISSED_BASE','appeal_removed_runs':1,
      'appeal_force_confirmed':true,'appeal_force_scope':'FC_UNCHANGED',
      'appeal_review_other_unchanged':true,
      'score_overlay':{'runs':0,'rbi':0,'scoring_player_ids':[],'runs_before_final_out':[]},
    });
    final rows=[hit(1,'r2'),hit(2,'r3'),play,correction];
    final ps=pitches();ps.last['outs']=1;
    final box=SwlGameBoxData(game(0,4),rows,ps);
    expect(box.batting['away']!['b'],[1,1,0,0,0,0,0,0,0,0,0]);
    expect(box.runCredit.runs('home','p'),0);
    expect(box.incompleteRuns,isEmpty);
    expect(box.fielding['home']!.values.fold<int>(0,(n,v)=>n+v.putouts),1);
    expect(box.pitchingLine('home',pitcher:'p',runsAllowed:0)[0],'0.1');
  });

  test('106-D: raw full SF reclassification updates VB/SF, not PA or IP',(){
    final play=original();
    final d=play['event_data'] as Map;
    d['retirements']=[{'source':0,'kind':'CATCH'},{'source':1,'kind':'TAG'}];
    final revised={'runs':0,'rbi':0,'scoring_player_ids':[],
      'runs_before_final_out':[],'ab':1,'sf':0};
    final correction=event(4,'BASE_APPEAL',{
      'appeal_original_version':3,'appeal_kind':'EARLY_RETOUCH','appeal_removed_runs':2,
      'appeal_classification':'SF_TO_AB','appeal_review_other_unchanged':true,
      'score_overlay':revised,
    });
    final rows=[hit(1,'r2'),hit(2,'r3'),play,correction];
    final box=SwlGameBoxData(game(0,4),rows,pitches());
    expect(box.batting['away']!['b'],[1,1,0,0,0,0,0,0,0,0,0]);
    expect(box.batting['away']!['r2']![2],0);
    expect(box.batting['away']!['r3']![2],0);
    expect(box.incompleteRuns,isEmpty);
    expect(box.incompleteRbi,isEmpty);
    expect(box.pitchingLine('home',pitcher:'p',runsAllowed:0)[0],'0.2');
    expect(box.fielding['home']!.values.fold<int>(0,(n,v)=>n+v.putouts),2);
    expect(d['sf'],1);
    expect(d['ab'],0);
    final undone=event(5,'UNDO_APPEAL',{
      'appeal_original_version':3,'appeal_applied_version':4,
      'appeal_kind':'EARLY_RETOUCH','appeal_removed_runs':2,
    });
    final restored=SwlGameBoxData(game(2,5),[...rows,undone],pitches());
    expect(restored.batting['away']!['b'],[1,0,0,0,0,0,0,2,0,0,1]);
    expect(restored.incompleteRuns,isEmpty);
  });
  test('106-D: projected fan stream already has corrected AB and SF',(){
    final play=original();
    final d=play['event_data'] as Map;
    d.addAll(<String,dynamic>{'runs':0,'rbi':0,'scoring_player_ids':[],'runs_before_final_out':[],
      'ab':1,'sf':0,'appeal_applied_version':4,'compound_undo_available':false});
    final correction=event(4,'BASE_APPEAL',{
      'appeal_original_version':3,'appeal_kind':'EARLY_RETOUCH','appeal_removed_runs':2,
    });
    final rows=[hit(1,'r2'),hit(2,'r3'),play,correction];
    expect(swlEffectiveAppealEvents(rows,4).unresolvedTeams,isEmpty);
    expect(SwlGameBoxData(game(0,4),rows,pitches()).batting['away']!['b'],
      [1,1,0,0,0,0,0,0,0,0,0]);
  });
  test('106-D: reject unauthorized AB/SF mutation, surviving run and non-catch',(){
    final play=original();
    final d=play['event_data'] as Map;
    d['retirements']=[{'source':0,'kind':'CATCH'},{'source':1,'kind':'TAG'}];
    final revised={'runs':0,'rbi':0,'scoring_player_ids':[],
      'runs_before_final_out':[],'ab':1,'sf':0};
    final good={'appeal_original_version':3,'appeal_kind':'EARLY_RETOUCH',
      'appeal_removed_runs':2,'appeal_classification':'SF_TO_AB',
      'appeal_review_other_unchanged':true,'score_overlay':revised};
    for(final bad in [
      {...good,'appeal_classification':null},
      {...good,'appeal_review_other_unchanged':false},
      {...good,'appeal_removed_runs':1,'score_overlay':{...overlay(),'ab':1,'sf':0}},
      {...good,'score_overlay':{...revised,'ab':0}},
    ]){
      expect(swlEffectiveAppealEvents([play,event(4,'BASE_APPEAL',bad)],4).unresolvedTeams,{'away'});
    }
    d['retirements']=[{'source':0,'kind':'BEFORE_FIRST'},{'source':1,'kind':'TAG'}];
    expect(swlEffectiveAppealEvents([play,event(4,'BASE_APPEAL',good)],4).unresolvedTeams,{'away'});
  });

  test('106-B: raw event overlay retains one PA, two IP outs and original defense',(){
    final rows=stream();
    final box=SwlGameBoxData(game(1,4),rows,pitches());
    expect(box.batting['away']!['b'],[1,0,0,0,0,0,0,1,0,0,1]);
    expect(box.batting['away']!['r2']![2],0);
    expect(box.batting['away']!['r3']![2],1);
    expect(box.innings['away'],[1]);
    expect(box.incompleteRuns,isEmpty);
    expect(box.incompleteRbi,isEmpty);
    expect(box.pitchingLine('home',pitcher:'p',runsAllowed:1)[0],'0.2');
    expect(box.pitchingLine('home',pitcher:'p',runsAllowed:1).last,'3');
    expect(box.runCredit.runs('home','p'),1);
    expect(box.runCredit.cleanRuns('home','p'),isNull);
    expect(box.runCredit.cleanTotal('home'),isNull);
    expect(box.fielding['home']!.values.fold<int>(0,(n,v)=>n+v.putouts),2);
    expect((rows[2]['event_data'] as Map)['runs'],2);
  });
  test('106-B: spectator payload is not subtracted twice',(){
    final raw=stream();
    final projected=[...raw.take(2),{
      ...original(),'event_data':{...original()['event_data'] as Map,...overlay(),
        'appeal_applied_version':4,'compound_undo_available':false},
    },marker(projected:true)];
    final box=SwlGameBoxData(game(1,4),projected,pitches());
    expect(box.batting['away']!['b']![7],1);
    expect(box.batting['away']!['r3']![2],1);
    expect(box.incompleteRuns,isEmpty);
    expect(box.incompleteRbi,isEmpty);
    expect(box.runCredit.runs('home','p'),1);
    expect(swlEffectiveAppealEvents(projected,4).unresolvedTeams,isEmpty);
  });
  test('106-B: Undo restores original CA and CE, no extra PA or pitch',(){
    for(final projected in [false,true]){
      final rows=[hit(1,'r2'),hit(2,'r3'),original(),marker(projected:projected),undo()];
      final box=SwlGameBoxData(game(2,5),rows,pitches());
      expect(box.batting['away']!['b']![0],1);
      expect(box.batting['away']!['b']![7],2);
      expect(box.innings['away'],[2]);
      expect(box.runCredit.runs('home','p'),2);
      expect(box.pitchingLine('home',pitcher:'p',runsAllowed:2)[0],'0.2');
      expect(swlLastUndoEvent(rows,5),isNull);
      expect(swlVisibleHistory(rows,5).length,5);
    }
  });
  test('106-B: future marker excluded and no false undo',(){
    final rows=stream();
    expect(swlEffectiveAppealEvents(rows,3).events.length,3);
    final box=SwlGameBoxData(game(2,3),rows,pitches());
    expect(box.batting['away']!['b']![7],2);
    expect(swlLastUndoEvent(rows,4),isNull);
  });
  test('106-B: malformed identity or extra batting field does not certify runs',(){
    for(final bad in [
      {...overlay(),'scoring_player_ids':['unknown']},
      {...overlay(),'batter_id':'other'},
    ]){
      final rows=[...stream().take(3),marker(revised:bad)];
      final box=SwlGameBoxData(game(1,4),rows,pitches());
      expect(box.incompleteRuns,contains('away'));
      expect(box.incompleteRbi,contains('away'));
      expect(box.runCredit.runs('home','p'),isNull);
      expect(box.runCredit.cleanTotal('home'),isNull);
      final history=swlVisibleHistory(rows,4);
      expect(swlHistoryLabel('BASE_APPEAL',history.last['event_data']).$2,
        'Apelación pendiente de conciliación');
    }
  });
  test('106-B: missing marker or incorrect Undo reference remains uncertain',(){
    final projected={...original(),'event_data':{...original()['event_data'] as Map,
      ...overlay(),'appeal_applied_version':4}};
    expect(swlEffectiveAppealEvents([projected],4).unresolvedTeams,{'away'});
    final wrong=event(5,'UNDO_APPEAL',{
      ...undo()['event_data'] as Map,'appeal_applied_version':9,
    });
    expect(swlEffectiveAppealEvents([...stream(),wrong],5).unresolvedTeams,{'away'});
  });
  test('106-B: history displays correction and undo separate from PA',(){
    expect(swlHistoryLabel('BASE_APPEAL',marker()['event_data']),
      ('AP','Apelación defensiva · 1 carrera anulada'));
    expect(swlHistoryLabel('UNDO_APPEAL',undo()['event_data']),
      ('AP↶','Apelación deshecha · 1 carrera restituida'));
    final history=swlVisibleHistory(stream(),4);
    expect((history[2]['event_data'] as Map)['runs'],1);
    expect(history.last['event_type'],'BASE_APPEAL');
  });
}
